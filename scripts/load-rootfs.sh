#!/bin/bash
# load-rootfs.sh root.erofs: copy a root filesystem into the phone's RAM and start it.
# Works with any distro that uses systemd.
set -e
image=$1
[ -f "$image" ] || { echo "usage: $0 root.erofs" >&2; exit 1; }
cd "$(dirname "$image")"; image=$PWD/$(basename "$image"); cd "$OLDPWD"
cd "$(dirname "$0")/.."

phone=fe80::5a:42ff:fe00:1%$(scripts/usb-if.sh)
run() { python3 tools/serial.py "$@"; }

# /run/hold stops the test system from rebooting after 10 minutes
run 'touch /run/hold; mkdir -p /ram; mount -t tmpfs -o size=3g ram /ram'
run 'nc -l -p 9000 > /ram/root.erofs 2>/dev/null & sleep 1'
echo "Sending $(du -h "$image" | cut -f1), this takes a minute or so"
nc -6 -w 5 "$phone" 9000 < "$image"

sum=$(shasum -a 256 "$image" | cut -d' ' -f1)
run 'sha256sum /ram/root.erofs' 60 | grep -q "$sum" || { echo "The copy is damaged, try again" >&2; exit 1; }

run mount-rootfs
run "date -s @$(date +%s) >/dev/null; (sleep 1; touch /run/go) >/dev/null 2>&1 &"
echo "Starting it now"
