#!/bin/bash
# Build build/nura.erofs, a Nura (formerly postmarketOS) root filesystem for the phone.
# Set UI to another Nura interface to get that instead, for example UI=phosh.
# Needs a privileged container to run arm64 programs and mount /proc.
set -e
cd "$(dirname "$0")/../.."

UI=${UI:-plasma-mobile}
RELEASE=v26.12
ALPINE=v3.25
SENSOR_PROXY=3.9
PMBOOTSTRAP=1766d7e3661764f159cc9d9dc01f9ea8747582e0

if [ ! -f /.dockerenv ]; then
	mkdir -p build
	exec docker run --rm --privileged -e UI="$UI" -v "$PWD:/w" avatrn-build /w/desktops/nura/build-rootfs.sh
fi

here=$PWD/desktops/nura
out=$PWD/build/nura.erofs
alpine=https://dl-cdn.alpinelinux.org/alpine/$ALPINE
nura=https://mirror.nura.eco/postmarketos

mkdir -p /b/keys
cd /b
curl -fsSL --retry 5 https://gitlab.nura.eco/nura/pmbootstrap/-/archive/$PMBOOTSTRAP/pmbootstrap.tar.gz |
	tar xz --strip-components=4 -C keys --wildcards '*/pmb/data/keys/*.pub'
apk=$(curl -fsSL --retry 5 $alpine/main/x86_64/ | grep -o 'apk-tools-static-[^"]*\.apk' | head -n1)
curl -fsSL --retry 5 "$alpine/main/x86_64/$apk" | tar xz sbin/apk.static 2>/dev/null

# Let the kernel run arm64 programs until this is done
[ -e /proc/sys/fs/binfmt_misc/register ] || mount -t binfmt_misc binfmt_misc /proc/sys/fs/binfmt_misc
if [ ! -e /proc/sys/fs/binfmt_misc/avatrn-arm64 ]; then
	printf '%s' ':avatrn-arm64:M::\x7fELF\x02\x01\x01\x00\x00\x00\x00\x00\x00\x00\x00\x00\x02\x00\xb7\x00:\xff\xff\xff\xff\xff\xff\xff\x00\xff\xff\xff\xff\xff\xff\xff\xff\xfe\xff\xff\xff:/usr/bin/qemu-aarch64:F' \
		> /proc/sys/fs/binfmt_misc/register
	trap 'echo -1 > /proc/sys/fs/binfmt_misc/avatrn-arm64' EXIT
fi

r=/root-fs
mkdir -p $r/etc/apk/keys $r/proc $r/dev $r/sys $r/usr/bin $r/usr/lib
# Nura has everything in /usr, and apk doesn't make these links by itself
ln -s usr/bin usr/lib $r/
ln -s usr/bin $r/sbin
ln -s bin $r/usr/sbin
cp keys/*.pub $r/etc/apk/keys/
cat > $r/etc/apk/repositories <<EOF
$nura/extra-repos/systemd/$RELEASE
$nura/$RELEASE
$alpine/main
$alpine/community
EOF
mount -t proc proc $r/proc
mount --rbind /dev $r/dev
apk() { sbin/apk.static --root $r --arch aarch64 --cache-dir /b "$@"; }

# The apps Nura suggests for the interface
case $UI in
plasma-mobile) apps="dolphin kclock krecorder kweather plasma-camera plasma-dialer plasma-mobile-sounds
	plasma-phonebook qmlkonsole spacebar spectacle ttyescape vvmplayer angelfish" ;;
esac

apk add --initdb postmarketos-baselayout
apk add postmarketos-base postmarketos-base-systemd "postmarketos-ui-$UI" \
	soc-qcom soc-qcom-modem hexagonrpcd iio-sensor-proxy \
	networkmanager wpa_supplicant bluez mesa-dri-gallium mesa-egl mesa-gles mesa-vulkan-freedreno \
	alsa-utils alsa-ucm-conf iw openssh $apps

# Login: user, password 147147, which is also the PIN
chroot $r adduser -D -u 10000 user
echo user:147147 | chroot $r chpasswd
for g in wheel audio video input render plugdev netdev feedbackd dialout; do
	chroot $r addgroup user $g 2>/dev/null || true
done
echo avatrn > $r/etc/hostname
: > $r/etc/machine-id
cp -r $here/files/. $r/
chroot $r systemctl preset-all
# The boot image has already set up USB
chroot $r systemctl mask usb-signaller.service unudhcpd@usb0.service
# support.erofs sets the addresses
chroot $r systemctl mask bootmac@wlan.service bootmac@bluetooth.service
chroot $r chown -R user:user /home/user
chroot $r systemctl enable sshd.service serial-getty@ttyGS0.service
if [ -f /w/build/authorized_keys ]; then
	install -Dm600 /w/build/authorized_keys $r/root/.ssh/authorized_keys
	chmod 700 $r/root/.ssh
fi

# Without the patch the screen rotates several times while you shake the phone for a gesture
d=/build-fs
mkdir -p $d/etc/apk $d/usr/bin $d/usr/lib $d/src $d/tmp
ln -s usr/bin usr/lib $d/
ln -s usr/bin $d/sbin
ln -s bin $d/usr/sbin
cp -r $r/etc/apk/keys $r/etc/apk/repositories $d/etc/apk/
sbin/apk.static --root $d --arch aarch64 --cache-dir /b --initdb add \
	gcc musl-dev meson glib-dev libgudev-dev polkit-dev libssc-dev
curl -fsSL --retry 5 https://gitlab.freedesktop.org/hadess/iio-sensor-proxy/-/archive/$SENSOR_PROXY/iio-sensor-proxy-$SENSOR_PROXY.tar.gz |
	tar xz --strip-components=1 -C $d/src
patch -p1 -d $d/src < $here/iio-sensor-proxy-delay.patch
mount --rbind /dev $d/dev
mount -t proc proc $d/proc
chroot $d sh -c 'cd /src && meson setup --prefix=/usr -Dssc-support=enabled build && ninja -C build src/iio-sensor-proxy'
umount -l $d/proc $d/dev
install -m755 $d/src/build/src/iio-sensor-proxy "$r$(chroot $r apk info -qL iio-sensor-proxy | sed -n 's|^|/|; /lib.*\/iio-sensor-proxy$/p')"

umount -l $r/proc $r/dev
rm -f "$out"
mkfs.erofs -zzstd,level=6 -C131072 -T0 --workers="$(nproc)" \
	--exclude-regex='^var/cache/apk/.+' --exclude-regex='^boot/.+' --exclude-regex='^usr/lib/modules/.+' \
	"$out" $r
chown --reference=/w "$out"
