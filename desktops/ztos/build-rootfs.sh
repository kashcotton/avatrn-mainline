#!/bin/bash
# Turn the ztOS QEMU image into build/ztos.erofs for the phone.
# Needs root in the container because it mounts the image.
set -e
cd "$(dirname "$0")/../.."

RELEASE=https://github.com/Zerone-Laboratories/ztOS/releases/download/v0.2.3-BETA-1.3
SHA256=c9a8adfb6c088f602106101664683f62a069c7edaadd8c6d901aeca15fcf82a6

if [ ! -f /.dockerenv ]; then
	mkdir -p build
	if [ ! -f build/ztos-qemu.img.zst ]; then
		curl -fL --retry 5 -o build/ztos-qemu.img.zst.part $RELEASE/ztos-qemu.img.zst
		mv build/ztos-qemu.img.zst.part build/ztos-qemu.img.zst
	fi
	exec docker run --rm --privileged -v "$PWD:/w" avatrn-build /w/desktops/ztos/build-rootfs.sh
fi

here=desktops/ztos
if [ ! -f build/ztos-qemu.img ]; then
	echo "$SHA256  build/ztos-qemu.img.zst" | sha256sum -c
	zstd -d build/ztos-qemu.img.zst
fi

# Work on an overlay so the downloaded image stays as it is
mkdir -p /image /work /root-fs
mount -t ext4 -o loop,ro,noload,offset=$((526336 * 512)) build/ztos-qemu.img /image
mount -t tmpfs tmpfs /work
mkdir /work/upper /work/work
mount -t overlay -o lowerdir=/image,upperdir=/work/upper,workdir=/work/work overlay /root-fs
cd /root-fs
units=etc/systemd/system

# Settings for QEMU that don't apply here
: > etc/fstab
: > etc/ztos/session.env
: > $units/../system.conf.d/10-zboot-watchdog.conf

echo motorola-avatrn > etc/ztos/target
echo avatrn > etc/hostname
install -Dm644 /w/$here/manifest.toml vendor/ztos/manifest.toml
cp /w/firmware/* usr/lib/firmware/

# Login prompt on the USB serial port
mkdir -p $units/getty.target.wants
ln -sf /usr/lib/systemd/system/serial-getty@.service $units/getty.target.wants/serial-getty@ttyGS0.service

# Not tested yet
for unit in waydroid-container ztos-waydroid-images zrnperfd; do
	ln -sfn /dev/null $units/$unit.service
done

# The release has a few system files owned by whoever built it
find etc usr var opt -xdev -uid 1001 -exec chown -h 0:0 {} +

# ztOS warns about a missing Galaxy S9 sensor hub unless this file exists
echo 'f /run/ztoscsf-sensorhub.stopped 0644 root root' > etc/tmpfiles.d/avatrn.conf

if [ -f /w/build/authorized_keys ]; then
	install -Dm600 /w/build/authorized_keys root/.ssh/authorized_keys
	chmod 700 root/.ssh
fi

patch -p1 -d usr/src/ztmetro < /w/$here/ztmetro-touch.patch
if [ -f /w/build/ztmetro-bin.tar ]; then
	tar xf /w/build/ztmetro-bin.tar -C usr/local/bin --no-same-owner
else
	echo "No build/ztmetro-bin.tar, using the unpatched shell (see $here/README.md)"
fi

# Leave out the QEMU kernel and firmware for other hardware. Ours is a710* and gmu*.
cd /w
rm -f build/ztos.erofs
mkfs.erofs -zzstd,level=6 -C131072 -T0 --workers="$(nproc)" \
	--exclude-regex='^usr/lib/modules/.+' \
	--exclude-regex='^boot/.+' \
	--exclude-regex='^var/cache/pacman/pkg/.+' \
	--exclude-regex='^usr/lib/firmware/([^ag]|a[^7]|g[^m]).*' \
	build/ztos.erofs /root-fs
chown --reference=. build/ztos.erofs
