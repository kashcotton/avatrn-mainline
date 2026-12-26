#!/bin/bash
# Build build/avatrn-boot.img and build/support.erofs. Run fetch.sh and firmware.sh first.
set -eo pipefail
cd "$(dirname "$0")/.."

if [ ! -f /.dockerenv ]; then
	exec docker run --rm -u "$(id -u):$(id -g)" -v "$PWD:/w" avatrn-build /w/scripts/build.sh
fi

KERNEL=linux-6.18.55
TOP=$PWD
BUILD=$TOP/build
export ARCH=arm64 LLVM=1 CCACHE_DIR=$BUILD/ccache

[ -f firmware/a710_zap.mdt ] || { echo "No GPU firmware, run scripts/firmware.sh first" >&2; exit 1; }

# Start from a fresh tree whenever the patches change
stamp=$(cat patches/*.patch | sha256sum | cut -d' ' -f1)
if [ "$(cat $BUILD/$KERNEL/.avatrn 2>/dev/null)" != "$stamp" ]; then
	rm -rf "${BUILD:?}/$KERNEL"
	tar xf $BUILD/$KERNEL.tar.xz -C $BUILD
	for p in $BUILD/sm6450/{backports,sm6450-mainline,pdx246-bringup}.patch patches/*.patch; do
		echo "Applying ${p##*/}"
		patch -s -p1 -d $BUILD/$KERNEL < "$p"
	done
	echo "$stamp" > $BUILD/$KERNEL/.avatrn
fi

# The initramfs is built into the kernel
{
	echo "dir /dev 755 0 0"
	echo "nod /dev/console 600 0 0 c 5 1"
	echo "dir /bin 755 0 0"
	echo "file /bin/busybox $BUILD/busybox 755 0 0"
	echo "file /bin/mount-rootfs $TOP/boot/mount-rootfs 755 0 0"
	echo "file /bin/lock-storage $TOP/boot/lock-storage 755 0 0"
	echo "file /bin/mount-installed $TOP/boot/mount-installed 755 0 0"
	echo "file /bin/map-super $BUILD/map-super 755 0 0"
	echo "file /init $TOP/boot/init 755 0 0"
	echo "dir /lib 755 0 0"
	echo "dir /lib/firmware 755 0 0"
	# Only the GPU's, the rest is too big and goes into support.erofs
	for f in firmware/a710* firmware/gmu*; do
		echo "file /lib/firmware/${f##*/} $TOP/$f 644 0 0"
	done
} > $BUILD/initramfs.list

cd $BUILD/$KERNEL
scripts/kconfig/merge_config.sh -m -O . $BUILD/sm6450/config-postmarketos-qcom-sm6450.aarch64 \
	$TOP/config/avatrn.config
scripts/config -d RUST -d DEBUG_INFO_BTF -d DEBUG_INFO_DWARF_TOOLCHAIN_DEFAULT -e DEBUG_INFO_NONE \
	--set-str INITRAMFS_SOURCE $BUILD/initramfs.list
make -s olddefconfig
make -s headers
clang --target=aarch64-linux-gnu -Os -Wall -static -nostdlib -fuse-ld=lld -fno-stack-protector \
	-nostdinc -Iusr/include -Itools/include/nolibc -include tools/include/nolibc/nolibc.h \
	-isystem "$(clang -print-resource-dir)/include" $TOP/boot/map-super.c -o $BUILD/map-super
make -j"$(nproc)" CC="ccache clang" Image modules qcom/sm7435-motorola-avatrn.dtb

python3 $TOP/boot/mkboot.py arch/arm64/boot/Image \
	arch/arm64/boot/dts/qcom/sm7435-motorola-avatrn.dtb $BUILD/avatrn-boot.img

python3 $TOP/boot/mkboot.py arch/arm64/boot/Image \
	arch/arm64/boot/dts/qcom/sm7435-motorola-avatrn.dtb $BUILD/avatrn-installed.img ufs

# Kernel modules, firmware and settings. mount-rootfs puts this on top of any distro.
# The sensor registry has the dates of its settings files in it, 2009-01-01 for all of them.
support=$BUILD/support
rm -rf "$support"
mkdir -p "$support/usr/lib/firmware/qcom/sm6450"
make -s INSTALL_MOD_PATH="$support/usr" INSTALL_MOD_STRIP=1 modules_install
rm -f "$support"/usr/lib/modules/*/build
cp -r $TOP/firmware/. "$support/usr/lib/firmware/"
for f in regulatory.db regulatory.db.p7s; do
	cp /lib/firmware/$f-upstream "$support/usr/lib/firmware/$f"
done
cp -r $TOP/support/. "$support/"
m4 -I "$BUILD/audioreach-topology" $TOP/audio/Motorola-Edge-2024.m4 > $BUILD/tplg.conf
alsatplg -c $BUILD/tplg.conf -o "$support/usr/lib/firmware/qcom/sm6450/Motorola-Edge-2024-tplg.bin"
rm -f $BUILD/support.erofs
mkfs.erofs -zzstd,level=6 -C131072 -T1230768000 --all-root --workers="$(nproc)" $BUILD/support.erofs "$support"
