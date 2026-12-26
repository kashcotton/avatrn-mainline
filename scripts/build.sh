#!/bin/bash
# Build build/avatrn-boot.img. Run fetch.sh and firmware.sh first.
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
	echo "file /init $TOP/boot/init 755 0 0"
	echo "dir /lib 755 0 0"
	echo "dir /lib/firmware 755 0 0"
	find firmware -mindepth 1 -type d -printf 'dir /lib/firmware/%P 755 0 0\n' | sort
	find firmware -type f -printf "file /lib/firmware/%P $TOP/%p 644 0 0\n"
	for f in regulatory.db regulatory.db.p7s; do
		echo "file /lib/firmware/$f /lib/firmware/$f-upstream 644 0 0"
	done
} > $BUILD/initramfs.list

cd $BUILD/$KERNEL
scripts/kconfig/merge_config.sh -m -O . $BUILD/sm6450/config-postmarketos-qcom-sm6450.aarch64 \
	$TOP/config/avatrn.config
scripts/config -d RUST -d DEBUG_INFO_BTF -d DEBUG_INFO_DWARF_TOOLCHAIN_DEFAULT -e DEBUG_INFO_NONE \
	--set-str INITRAMFS_SOURCE $BUILD/initramfs.list
make -s olddefconfig
make -j"$(nproc)" CC="ccache clang" Image qcom/sm7435-motorola-avatrn.dtb

python3 $TOP/boot/mkboot.py arch/arm64/boot/Image \
	arch/arm64/boot/dts/qcom/sm7435-motorola-avatrn.dtb $BUILD/avatrn-boot.img
