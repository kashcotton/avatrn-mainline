#!/bin/bash
# Start build/avatrn-boot.img from RAM. Nothing gets flashed.
set -e
cd "$(dirname "$0")/.."

if ! fastboot devices | grep -q .; then
	adb reboot bootloader
	until fastboot devices | grep -q .; do sleep 1; done
fi

product=$(fastboot getvar product 2>&1 | awk '/^product:/ {print $2}')
if [ "$product" != avatrn ]; then
	echo "This is a '$product', not an avatrn" >&2
	exit 1
fi

fastboot boot build/avatrn-boot.img
