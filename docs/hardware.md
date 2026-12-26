# Hardware notes

Things I found out the hard way, mostly for anyone else working on this phone or another
SM6450/SM7435 one.

## Boot

- The bootloader takes a header v4 image with `fastboot boot`. The kernel has to be gzipped with
  a device tree appended, but it passes its own tree to the kernel and ignores the appended one.
  That's why `boot/shim.S` exists.
- The splash screen framebuffer is at `0xb8000000`, 1080x2400, 32 bpp. The shim paints a green
  bar on it, then kernel messages show up below. If you see the bar and no text, the kernel died
  very early.
- Memory layout in the device tree is for the 8 GB model.

## Things that reset the phone

- GPIOs 0-3, 18-21 and 38. They belong to the secure world, and just reading them is enough.
- Reading unmapped display registers through `/dev/mem`. The DSC block is at `0xae81000`, not
  `0xae80000`.
- Turning off the display GDSC by hand.
- Dumping the GPU state on an unpatched kernel, see the A710 patch.

## Display

Tianma 6.55" AMOLED with a Visionox VTDR6115, 1080x2400 at 144 Hz, DSI video mode with DSC.

The vendor device tree doesn't match what the bootloader does, and the bootloader is right:

- The DSI link is 24 bpp. The vendor tree says 30, and the panel ignores everything if you use it.
- Both DSC slices go in one packet.
- EoT packets are on and the clock is non-continuous.
- The rate control parameters are the DSC 1.2 4:4:4 ones for 8 bpp at 10 bpc. You can read them
  out of the init sequence, command `0x70` is a whole PPS. If they are wrong, flat colours still
  look fine and everything else is noise, so don't test with colour bars like I did.

The panel is still on when Linux starts and won't respond to a reset. It needs its supplies off
for a moment first. The 1.25 V one comes from a PM8350B.

Screenshots only show what was drawn, not what reached the panel.

## Touch

Goodix GT9916 on SPI at `a8c000`. It works with the mainline `goodix_berlin` driver.

- Coordinates are 16 times the screen resolution, so 17280x38400.
- The 1.8 V supply is switched by GPIO 126, which is an eGPIO and needs `egpio_func` in the
  pinctrl driver.
- It reports at 240 Hz.

## GPU

Adreno 710. Mesa has supported it since 26.3. The firmware is on the phone in two places,
`scripts/firmware.sh` gets it. The zap shader is signed, so use the one from your phone.

Only the clocks up to 600 MHz are in the device tree. Android goes up to 940.

## Wi-Fi

WCN6750 on the WPSS remoteproc, with the mainline `ath11k_ahb` driver. `sm6450.dtsi` describes a
WCN3990 instead, which this phone doesn't have.

- The node is the same as on SC7280 except for the MSI address, `0x17210040`.
- ath11k starts the WPSS, so it uses the SC7280 compatible. The SM6450 one starts it at boot.
- Android's board file is `bdwlan.elf.avatrn.epa`. ath11k takes it unchanged as `board.bin`.
- ath11k can't turn on the supplies (PM6450 S7 and S8, PM6150L S8), so they are always on.
- The firmware reports a Qualcomm default MAC address. `boot/mount-rootfs` replaces it with one
  made from the SoC serial number.

## Not started

| Part | Chip |
|---|---|
| Bluetooth | WCN6750 |
| Speakers | 2x Awinic AW882xx |
| NFC | ST21 |
| Fingerprint | Goodix |
| Battery, charging, sensors | behind the ADSP |
