#!/bin/bash
# install.sh root.erofs: install Linux next to Android.
#
# The system goes into space in the super partition that neither slot of Android uses, and the boot
# image replaces the recovery. Android and its data stay. uninstall.sh undoes it.
#
# Run it again to update the system. That keeps your files.
#
# With NO_RECOVERY=1 the recovery isn't replaced. Start Linux with
# "fastboot boot build/avatrn-installed.img" then.
set -eo pipefail
image=$1
[ -f "$image" ] || { echo "usage: $0 root.erofs" >&2; exit 1; }
image=$(cd "$(dirname "$image")" && pwd)/$(basename "$image")
cd "$(dirname "$0")/.."
. scripts/phone.sh

DATA_MB=600

for f in build/avatrn-boot.img build/avatrn-installed.img build/support.erofs; do
	[ -f $f ] || { echo "No $f, run scripts/build.sh first" >&2; exit 1; }
done
[ -f build/linux_data.img ] || docker run --rm -u "$(id -u):$(id -g)" -v "$PWD/build:/w" avatrn-build sh -c "
	truncate -s ${DATA_MB}M /w/linux_data.part && /sbin/mkfs.ext4 -q -L linux_data -m 1 /w/linux_data.part &&
	mv /w/linux_data.part /w/linux_data.img"

check_phone
[ "$(getvar unlocked)" != no ] || { echo "The bootloader is locked" >&2; exit 1; }
start_linux

# uninstall.sh needs the recovery
mkdir -p build/stock
if [ ! -f "build/stock/recovery_$slot.img" ]; then
	receive build/stock/recovery.part "cat \$(/ram/part recovery_$slot)"
	mv build/stock/recovery.part "build/stock/recovery_$slot.img"
fi
receive build/super-start.img "dd if=$super bs=1048576 count=1 2>/dev/null"
[ -f build/stock/super-start.img ] || cp build/super-start.img build/stock/super-start.img

size() { wc -c < "$1" | tr -d ' '; }
old=$(python3 scripts/super.py list build/super-start.img "$slot")

# room NAME BYTES: keep the size of an old partition if the new system fits. Then linux_data doesn't move.
room() {
	local had
	had=$(awk -v name="$1" '$1 == name {print $3}' <<< "$old")
	if [ "${had:-0}" -ge "$2" ]; then echo "$1=$had"; else echo "$1=$2"; fi
}
places=$(python3 scripts/super.py add build/super-start.img build/super-new.img "$slot" \
	"$(room linux_root "$(size "$image")")" "$(room linux_support "$(size build/support.erofs)")" \
	linux_data=$((DATA_MB * 1024 * 1024)))

old_data=$(grep '^linux_data ' <<< "$old" || true)
new_data=$(grep '^linux_data ' <<< "$places")
if [ -n "$old_data" ] && [ "$old_data" != "$new_data" ]; then
	echo "The new system needs more space, so your files can't stay where they are. Save them and run uninstall.sh first." >&2
	exit 1
fi

# The files first, so the table never points to half a system
unlock_super
while read -r name offset _ <&3; do
	case $name in
	linux_root) file=$image ;;
	linux_support) file=build/support.erofs ;;
	linux_data)
		[ -z "$old_data" ] || { echo "Keeping linux_data"; continue; }
		file=build/linux_data.img
		;;
	esac
	echo "Writing $name"
	send "$file" "$name"
	write_super "$name" $((offset / 4096)) 0 $((($(size "$file") + 4095) / 4096))
	run "rm /ram/$name"
done 3<<< "$places"
write_table build/super-new.img "$slot"
lock_super
run '(sleep 1; reboot -f) >/dev/null 2>&1 &' || true

[ -z "$NO_RECOVERY" ] || { echo "Installed, recovery not replaced"; exit 0; }
sleep 5
wait_fastboot
fastboot flash "recovery_$slot" build/avatrn-installed.img
echo
echo "Done. To start Linux, choose Recovery Mode in the bootloader menu. Start goes to Android."
