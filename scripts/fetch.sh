#!/bin/bash
# Download the kernel, the SM6450 patches it needs, the audio topology macros and a static
# busybox into build/.
set -e
cd "$(dirname "$0")/.."

KERNEL=linux-6.18.55
KERNEL_SHA256=f410638061a165c12f42ab871d2f3fcd525515359b5faeee80969cff84524df9
SM6450=https://raw.githubusercontent.com/bruno-gregorio/nura-xperia-10-vi/fa578abc767e417d43453d2ec9ab57980fa801db/aports/device/testing/linux-postmarketos-qcom-sm6450

mkdir -p build/sm6450
cd build

if [ ! -f $KERNEL.tar.xz ]; then
	curl -fL --retry 5 -o $KERNEL.tar.xz.part https://cdn.kernel.org/pub/linux/kernel/v6.x/$KERNEL.tar.xz
	mv $KERNEL.tar.xz.part $KERNEL.tar.xz
fi
echo "$KERNEL_SHA256  $KERNEL.tar.xz" | shasum -a 256 -c

for f in backports.patch sm6450-mainline.patch pdx246-bringup.patch \
	config-postmarketos-qcom-sm6450.aarch64; do
	[ -f sm6450/$f ] || curl -fL --retry 5 -o sm6450/$f "$SM6450/$f"
done

if [ ! -d audioreach-topology ]; then
	mkdir audioreach-topology.part
	curl -fL --retry 5 https://github.com/linux-msm/audioreach-topology/archive/b4c1510fe6686ab8053715a02c34bec875ca5c6c.tar.gz |
		tar xz -C audioreach-topology.part --strip-components=1
	mv audioreach-topology.part audioreach-topology
fi

docker build -t avatrn-build ..

if [ ! -f busybox ]; then
	docker run --rm -v "$PWD:/w" avatrn-build bash -ec '
		dpkg --add-architecture arm64
		apt-get update
		cd /tmp
		apt-get download busybox-static:arm64
		dpkg-deb -x busybox-static_*.deb x
		install -m755 "$(find x -path "*bin/busybox" -type f)" /w/busybox'
fi
