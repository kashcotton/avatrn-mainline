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
- The firmware reports a Qualcomm default MAC address. `support/usr/lib/avatrn/set-address` replaces
  it with one made from the SoC serial number.

## Bluetooth

The other half of the WCN6750, on `uart11`. The driver needs `msbtfw11.mbn` and `msnv11.bin` from
the Bluetooth partition. It waits for a public address before it does anything, and only accepts
one a second or two after `hci0` appears.

## Sound

- Two Awinic AW88261 on `i2c2`, `0x34` at the top, also the earpiece, and `0x35` at the bottom.
- Motorola's settings file works as `aw88261_acf.bin`. It sets the amplifiers to 32 bit samples, so
  they stay silent until the driver changes that.
- The volume control is an attenuation, 0 is the loudest. Changing the profile resets it to 0.
- The microphones are on a WCD937x.

## Sensors

They all belong to the ADSP. `hexagonrpcd` gives it the settings from `/vendor/etc/sensors` and the
calibration from `persist`, and has to connect within a few seconds after the ADSP starts.

Motorola's gesture detectors run there too. `mot_chopchop` and `mot_camgest` send message 772 for
every gesture once you enable them. There are also `mot_tap` for taps on the back and `mot_ltv` for
lifting the phone.

## Vibration

A linear motor on the PM8350B, 235 Hz. The boost converter is switched by a PMIC sequence, which is
triggered through SDAM 46 of the PMK8350.

## Modem

- It crashes with `rmts_get_buffer api failed` until `rmtfs` runs with copies of `modemst1`,
  `modemst2`, `fsg` and `fsc`. Changes stay in memory, the partitions are never written.
- SIM slot 1 is the tray, 2 is the eSIM.
- Calls need a voice graph on the ADSP, which mainline can't set up. The Poco F5 has patches for it:
  https://github.com/Halhadus/marble-call-audio
- Without a SIM it takes ModemManager about a minute after the start to show the modem.

## ADSP services

Sound, battery status and charging all go through the ADSP. It says hello as soon as its channel
opens, and `qrtr-smd` dropped that if the driver was still in its probe function. On those boots
there is no sound card and the battery is at 0%. There is a patch for it.

## Sleep

- `s2idle` is the default. In `deep`, every message from the ADSP or the modem woke the phone up.
- The RTC of the PMK8350 can wake the phone. Its time can't be set, only an offset can be kept.
- `qcom_stats` shows the CPUs, the ADSP and the modem asleep. `cxsd`, `aosd` and `ddr` stay at 0,
  so something still keeps CX on. The WPSS doesn't enter sleep after a normal boot, but stopping it
  makes no difference.
- Two drivers kept the crystal on: UFS enabled its lane clocks twice, and the DSI PHY left its
  interface clock prepared. There are patches for both.

## Cameras

| Camera | Sensor | Bus | Link |
|---|---|---|---|
| Main | Sony IMX896 | `cci0_i2c1`, `0x10` | CSIPHY1, C-PHY, 3 trios |
| Ultrawide | GalaxyCore GC13A2 | `cci0_i2c0`, `0x39` | CSIPHY0, D-PHY, 4 lanes |
| Front | Samsung S5KJD1 | `cci1_i2c1`, `0x10` | CSIPHY3, D-PHY, 4 lanes |

- Most of their supplies come from a WL2864C on `i2c2`, `0x29`.
- One driver, `table-sensor`, handles all three. The register tables are the ones Android uses.
- The Bayer order is GBRG for the ultrawide camera and GRBG for the front one.
- libcamera needs `CONFIG_DMABUF_HEAPS_SYSTEM`. The CMA area is too small for its buffers.
- The TFE takes 32 bits per clock cycle. The main camera overflows it at 432 MHz and needs 548.
- Reading the CSID and VFE registers through `/dev/mem` while streaming reset the phone.

## NFC

An ST54J at `a80000`, address `0x08`, that speaks plain NCI. It can send idle bytes (`0x7e`) before a frame,
so they have to be skipped.

## Not started

The fingerprint reader is a Goodix one behind TrustZone.
