#!/bin/bash
# Copy the GPU and Wi-Fi firmware from the phone into firmware/.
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

image=/vendor/firmware_mnt/image
for f in $(adb shell "ls $image/qca6750" | tr -d '\r' | grep -E '^wpss\.(mdt|b[0-9]+)$'); do
	adb pull $image/qca6750/$f firmware/
done
ath11k=firmware/ath11k/WCN6750/hw1.0
mkdir -p $ath11k
adb pull $image/qca6750/regdb.bin $ath11k/regdb.bin
adb pull $image/bdwlan.elf.avatrn.epa $ath11k/board.bin
