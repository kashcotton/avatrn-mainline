#!/bin/bash
# Copy the firmware from the phone into firmware/.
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

# Wi-Fi, the modem, and the ADSP for sound, charging and sensors
for f in $(adb shell "cd $image; ls adsp.* battmgr.jsn modem.* ipa_fws.* qca6750/wpss.*" | tr -d '\r' | grep -E '\.(mdt|jsn|b[0-9]+)$'); do
	adb pull $image/$f firmware/
done
ath11k=firmware/ath11k/WCN6750/hw1.0
mkdir -p $ath11k
adb pull $image/qca6750/regdb.bin $ath11k/regdb.bin
adb pull $image/bdwlan.elf.avatrn.epa $ath11k/board.bin

# Bluetooth
mkdir -p firmware/qca
for f in msbtfw11.mbn msbtfw11.tlv msnv11.bin; do
	adb pull /vendor/bt_firmware/image/$f firmware/qca/
done

# Speaker settings
adb pull /vendor/firmware/aw882xx_acf.bin firmware/aw88261_acf.bin

# Carrier settings for the modem
adb pull $image/modem_pr firmware/

# The modem's own storage. This has your IMEI and radio calibration in it, so don't share it,
# or a support.erofs made with it.
slot=$(adb shell getprop ro.boot.slot_suffix | tr -d '\r')
mkdir -p firmware/rmtfs
chmod 700 firmware/rmtfs
for p in modemst1:modem_fs1 modemst2:modem_fs2 "fsg$slot:modem_fsg" fsc:modem_fsc; do
	adb exec-out "cat /dev/block/by-name/${p%%:*}" > "firmware/rmtfs/${p##*:}"
done

# Sensor settings and calibration
hexagonfs=firmware/hexagonfs
mkdir -p $hexagonfs/sensors $hexagonfs/socinfo
adb pull /vendor/etc/sensors/config $hexagonfs/sensors/
adb pull /vendor/etc/sensors/sns_reg_config $hexagonfs/sensors/sns_reg.conf
adb pull /mnt/vendor/persist/sensors/registry/registry $hexagonfs/sensors/
adb pull /mnt/vendor/persist/sensors/registry/sns_reg_version $hexagonfs/sensors/
for f in hw_platform platform_subtype platform_subtype_id platform_version soc_id revision; do
	adb exec-out "cat /sys/devices/soc0/$f" > $hexagonfs/socinfo/$f
done
