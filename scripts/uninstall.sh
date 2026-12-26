#!/bin/bash
# uninstall.sh: remove what install.sh added and restore the recovery. This deletes your Linux
# files. Android stays as it is.
set -eo pipefail
cd "$(dirname "$0")/.."
. scripts/phone.sh

check_phone
[ -f "build/stock/recovery_$slot.img" ] || { echo "No build/stock/recovery_$slot.img" >&2; exit 1; }
fastboot flash "recovery_$slot" "build/stock/recovery_$slot.img"
start_linux
receive build/super-start.img "dd if=$super bs=1048576 count=1 2>/dev/null"
python3 scripts/super.py remove build/super-start.img build/super-new.img "$slot"
unlock_super
write_table build/super-new.img "$slot"
lock_super
run '(sleep 1; reboot -f) >/dev/null 2>&1 &' || true
