#!/bin/bash
# Copy the GPU firmware from the phone into firmware/.
# The phone has to be running Android with root over adb ("adb root").
set -e
cd "$(dirname "$0")/.."
mkdir -p firmware

adb root
adb wait-for-device

for f in a710_sqe.fw a710_zap.mdt a710_zap.b00 a710_zap.b01 a710_zap.b02; do
	adb pull /vendor/firmware_mnt/image/$f firmware/
done
adb pull /vendor/firmware/gmu_gen70000.bin firmware/
