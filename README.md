# avatrn-mainline

Mainline Linux for the Motorola Edge 2024 (`avatrn`, Snapdragon 7s Gen 2).

This repository contains the kernel patches, device tree and build scripts needed to run a standard
Linux distribution on the phone. The port is experimental. It runs from RAM with `fastboot boot`, or from
internal storage next to Android.

<p align="center">
  <img src="docs/ztos.png" width="260" alt="ztOS on the Motorola Edge 2024">
</p>

## Contents

- [Disclaimer](#disclaimer)
- [Hardware support](#hardware-support)
- [Requirements](#requirements)
- [Building and booting](#building-and-booting)
- [Desktop environments](#desktop-environments)
- [Installing next to Android](#installing-next-to-android)
- [Repository layout](#repository-layout)
- [Contributing](#contributing)
- [Support the project](#support-the-project)
- [Credits](#credits)
- [License](#license)

## Disclaimer

```c
#include <std_disclaimer.h>

/*
 * Your warranty is now void.
 *
 * I am not responsible for bricked devices, dead SD cards,
 * thermonuclear war, or you getting fired because the alarm app failed. Please
 * do some research if you have any concerns about features included in this ROM
 * before flashing it! YOU are choosing to make these modifications, and if
 * you point the finger at me for messing up your device, I will laugh at you.
 */
```

## Hardware support

Tested on the XT2405-1 with 8 GB of RAM. Other variants are untested.

| Component | Status | Notes |
|---|---|---|
| Display | Working | 1080x2400 at 144 Hz, adjustable brightness |
| Touchscreen | Working | Multi-touch with up to 10 fingers |
| GPU | Working | Adreno 710, OpenGL ES 3.2, requires Mesa 26.3 or newer |
| USB | Partial | Serial console and networking with a computer. Docks, headphones and other USB devices do not work yet |
| Internal storage | Working | Write-protected unless you install Linux |
| Wi-Fi | Working | WCN6750, 2.4, 5 and 6 GHz |
| Bluetooth | Working | Audio playback, mice and keyboards |
| Audio | Partial | Speakers and main microphone work. Earpiece and second microphone are untested, USB-C headphones do not work yet |
| Battery and charging | Working | Charge level, wired and wireless charging |
| Sensors | Working | Accelerometer, gyroscope, compass, light, proximity, pressure |
| Vibration | Working | |
| Flashlight | Working | |
| Moto gestures | Working | Chop twice for the flashlight, twist twice for the camera app. Tapping the back twice for a screenshot is untested |
| Sleep | Partial | Processors sleep and the power button or an alarm wakes the phone. The SoC doesn't reach its lowest power state. One test used 3% battery in 68 minutes |
| Ambient display | Partial | Dim clock on the lock screen: on movement, always or off. The clock is sometimes out of place. Waking it by picking up the phone is untested |
| Calls, SMS, mobile data | In progress | The modem starts and finds a network, not yet tested with a SIM card. Calls have no sound yet |
| Cameras | Partial | Main, ultrawide and front give raw pictures at 30 fps with libcamera. In the camera app they are dark, green and upside down. No autofocus |
| NFC | In progress | The chip starts and looks for tags. Reading one is untested |
| eSIM | Partial | Profiles can be downloaded, enabled, disabled and deleted. Connecting to a network does not work yet |
| Fingerprint | Not working | Controlled by TrustZone, may not be possible to support |

Technical details are in [docs/hardware.md](docs/hardware.md).

## Requirements

**Phone**

- Unlocked bootloader. Unlocking it erases all data on the phone. Some carrier versions cannot be
  unlocked, so check this before buying one.
- Android with root access over ADB, used once to copy the firmware. `adb root` has to work. This was
  tested on LineageOS with "Rooted debugging" turned on in Developer options. Stock Android with
  Magisk is untested, and normally refuses `adb root`.

**Computer**

- Linux or macOS
- Docker, `adb`, `fastboot`, `curl` and Python 3
- 10 GB of free disk space, or 25 GB to build a desktop as well

## Building and booting

> [!WARNING]
> Do not flash `build/avatrn-boot.img`. It is only meant for `fastboot boot`. To install Linux, see
> [Installing next to Android](#installing-next-to-android).

1. Clone the repository and download the kernel source and base patches:

   ```sh
   git clone https://github.com/kashcotton/avatrn-mainline.git
   cd avatrn-mainline
   ./scripts/fetch.sh
   ```

2. Connect the phone while it is running Android and copy its firmware:

   ```sh
   ./scripts/firmware.sh
   ```

3. Build the boot image and `build/support.erofs`, which holds the kernel modules, firmware and
   settings for the phone:

   ```sh
   ./scripts/build.sh
   ```

4. Boot the image from RAM:

   ```sh
   ./scripts/boot.sh
   ```

A green bar appears at the top of the screen, followed by the kernel log. A shell is then available
on the USB serial port:

| Computer | Port |
|---|---|
| Linux | `/dev/ttyACM0` |
| macOS | `/dev/cu.usbmodemavatrn01` |

The phone restarts into Android after 10 minutes. To stop this, run `touch /run/hold` in the shell.
To return to Android at any time, hold the power button until the phone restarts.

> [!CAUTION]
> `firmware/` and `build/support.erofs` contain the IMEI and radio calibration of your phone. Do not
> share them.

## Desktop environments

| Environment | Status |
|---|---|
| [Nura](desktops/nura), formerly postmarketOS, with Plasma Mobile | Working |
| Nura with Phosh or GNOME Mobile | Untested |
| [ztOS](desktops/ztos) | Working |

`scripts/load-rootfs.sh` copies a root filesystem to the phone's RAM and starts it. It accepts an
EROFS image of an arm64 distribution that uses systemd, and adds `build/support.erofs` on top.
Changes made while it is running are lost on reboot, unless you install it.

Ubuntu Touch ports normally use the Android kernel, so it is not supported here.

## Installing next to Android

> [!CAUTION]
> This writes to internal storage and has been tested on one phone. Back up your data first.
> `scripts/uninstall.sh` is untested.

Build a desktop, then run:

```sh
./scripts/install.sh build/nura.erofs
```

The script:

- puts the system in space in the `super` partition that Android does not use. This includes 600 MB
  for your files.
- saves the recovery of the active slot to `build/stock/` and replaces it with Linux. Android's
  recovery and `adb reboot fastboot` are not available while Linux is installed.
- leaves Android and its data in place.

To start Linux, open the bootloader menu with Power and Volume Down and choose Recovery Mode. The
normal start option still goes to Android. Starting Linux from this menu has not been confirmed yet.
`fastboot boot build/avatrn-installed.img` also starts it.

Run the script again to update the system and keep your files. It stops without changing anything
if the new image needs a different amount of space.

An Android update can overwrite the space Linux uses, so do not install updates while Linux is
installed. To remove Linux and restore the recovery, run `./scripts/uninstall.sh` and keep
`build/stock/` until then.

## Repository layout

| Path | Contents |
|---|---|
| `patches/` | Kernel patches for Linux 6.18.55, applied after the SM6450 base patches |
| `config/` | Kernel options, merged with the Nura SM6450 configuration |
| `boot/` | Boot shim, image packer and initramfs scripts |
| `scripts/` | Download, build, boot and install scripts |
| `support/`, `audio/` | Sound, sensor, modem and gesture setup, added to every desktop |
| `desktops/` | Root filesystem builds |
| `tools/` | Serial console helper |
| `docs/` | Hardware documentation |

## Contributing

Bug reports, test results from other variants and pull requests are welcome. Please include the
model number and the kernel log (`dmesg`) when reporting a problem.

## Support the project

- [GitHub Sponsors](https://github.com/sponsors/kashcotton)
- [Ko-fi](https://ko-fi.com/kashcotton)

## Credits

- Bruno Gregório, for the [Sony Xperia 10 VI port](https://github.com/bruno-gregorio/nura-xperia-10-vi)
  that provides most of the SoC support
- [ztOS](https://github.com/Zerone-Laboratories/ztOS)
- [Nura](https://nura.eco)
- David Heidelberg, for the C-PHY support in the camera driver
- The Mesa freedreno and Linux MSM developers

## License

GPL-2.0, unless a file states otherwise. See [LICENSE](LICENSE). The keypad font is made from Noto
Sans and is under the [SIL Open Font License](support/usr/share/avatrn/fonts/OFL.txt). Firmware is the property of
Motorola and Qualcomm and is not distributed in this repository.
