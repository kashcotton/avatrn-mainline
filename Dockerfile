FROM debian:trixie-slim
RUN apt-get update && apt-get install -y --no-install-recommends \
	bc bison busybox ca-certificates ccache clang cpio curl flex gcc git kmod \
	libc6-dev libelf-dev libssl-dev lld llvm make mkbootimg patch perl python3 \
	xz-utils zstd erofs-utils wireless-regdb alsa-utils m4 qemu-user e2fsprogs
