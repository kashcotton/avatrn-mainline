# Shared by install.sh and uninstall.sh. Both work from build/avatrn-boot.img, which runs in RAM, so
# it doesn't matter what Android allows.

run() { python3 tools/serial.py "$@"; }
hash() { shasum -a 256 | cut -d' ' -f1; }

wait_fastboot() {
	for i in $(seq 180); do
		fastboot devices | grep -q . && return
		[ "$(adb devices | sed -n 2p | cut -f2)" = device ] && adb reboot bootloader
		[ "$i" != 5 ] || echo "Waiting for the bootloader. If it doesn't start, hold Power and Volume Down."
		sleep 1
	done
	echo "The phone didn't get to the bootloader" >&2
	return 1
}

getvar() { fastboot getvar "$1" 2>&1 | awk -v name="$1:" '$1 == name {print $2}'; }

# Check the phone in the bootloader and set $slot to a or b
check_phone() {
	wait_fastboot
	[ "$(getvar product)" = avatrn ] || { echo "This isn't an avatrn" >&2; return 1; }
	slot=$(getvar current-slot | tr -d _)
	case $slot in a|b) ;; *) echo "Unknown slot '$slot'" >&2; return 1 ;; esac
	state=$(getvar snapshot-update-status)
	case $state in ''|none) ;; *) echo "Android is in the middle of an update ($state)" >&2; return 1 ;; esac
}

# Start Linux from RAM. In its shell, "part NAME" then prints the device of a partition.
start_linux() {
	fastboot boot build/avatrn-boot.img
	for _ in $(seq 60); do
		interface=$(scripts/usb-if.sh 2>/dev/null) && break
		sleep 1
	done
	[ -n "$interface" ] || { echo "Linux didn't start" >&2; return 1; }
	sleep 4
	run 'touch /run/hold; mkdir -p /ram; mount -t tmpfs -o size=3g ram /ram'
	run 'echo "for p in /sys/block/sd*/sd*; do . \$p/uevent; [ \"\$PARTNAME\" != \"\$1\" ] || echo /dev/\${p##*/}; done" > /ram/part; chmod +x /ram/part'
	super=$(run '/ram/part super')
	case $super in /dev/sd[a-z]*[0-9]) ;; *) echo "No super partition" >&2; return 1 ;; esac
}

# send FILE NAME: copy a file to /ram/NAME
send() {
	run "nc -l -p 9000 > /ram/$2 2>/dev/null & sleep 1"
	nc -6 -w 5 "fe80::5a:42ff:fe00:1%$interface" 9000 < "$1"
	run "sha256sum /ram/$2" 60 | grep -q "$(hash < "$1")" || { echo "Couldn't copy $1 to the phone" >&2; return 1; }
}

# receive FILE COMMAND: save what a command on the phone prints
receive() {
	run "($2) > /ram/out; nc -l -p 9000 < /ram/out >/dev/null 2>&1 & sleep 3"
	nc -6 -d -w 5 "fe80::5a:42ff:fe00:1%$interface" 9000 > "$1"
	run 'sha256sum /ram/out; rm /ram/out' 60 | grep -q "$(hash < "$1")" || { echo "Couldn't read from the phone" >&2; return 1; }
}

# Only super can be written, and only until lock_super
unlock_super() {
	disk=${super%%[0-9]*}
	run "for p in $disk[0-9]*; do blockdev --setro \$p || exit; done; blockdev --setrw $disk; blockdev --setrw $super"
}
lock_super() { run "sync; blockdev --setro $super; lock-storage"; }

# write_super NAME BLOCK SKIP COUNT: write COUNT 4 KiB blocks of /ram/NAME to super and compare them
write_super() {
	run "dd if=/ram/$1 of=$super bs=4096 seek=$2 skip=$3 count=$4 conv=notrunc,fsync 2>/dev/null && echo 3 > /proc/sys/vm/drop_caches &&
dd if=/ram/$1 bs=4096 skip=$3 count=$4 2>/dev/null | sha256sum > /ram/want && dd if=$super bs=4096 skip=$2 count=$4 2>/dev/null | sha256sum | cmp - /ram/want" 300 ||
		{ echo "Couldn't write $1 to super" >&2; return 1; }
}

# write_table FILE SLOT: write the table of one slot, first the backup, then the main copy
write_table() {
	case $2 in a) n=0 ;; b) n=1 ;; esac
	send "$1" super-start
	# Three slots of 64 KiB, after 12 KiB
	for at in $((3 + 16 * (3 + n))) $((3 + 16 * n)); do
		write_super super-start $at $at 16
	done
	run "dd if=$super bs=1048576 count=1 2>/dev/null | cmp - /ram/super-start" || { echo "The partition table is wrong" >&2; return 1; }
}
