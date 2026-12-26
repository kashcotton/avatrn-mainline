# avatrn-mainline

Mainline Linux for the Motorola Edge 2024 (`avatrn`, Snapdragon 7s Gen 2).

This repository contains the kernel patches, device tree and build scripts needed to run a standard
Linux distribution on the phone. The port is experimental. It boots from RAM with `fastboot boot`
and does not support installation to internal storage.

<p align="center">
  <img src="docs/ztos.png" width="260" alt="ztOS on the Motorola Edge 2024">
</p>

## Contents

- [Disclaimer](#disclaimer)
- [Hardware support](#hardware-support)
- [Requirements](#requirements)
- [Building and booting](#building-and-booting)
- [Desktop environments](#desktop-environments)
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
| Touchscreen | Working | Multi-touch |
| GPU | Working | Adreno 710, OpenGL ES 3.2, requires Mesa 26.3 or newer |
| USB | Working | Serial console and networking |
| Internal storage | Disabled | Turned off in the device tree to protect existing data |
| Wi-Fi | Working | WCN6750, 2.4, 5 and 6 GHz |
| Bluetooth | Not working | WCN6750 |
| Audio | Not working | |
| Calls, SMS, mobile data | Not working | |
| Battery and charging | Not working | |
| Cameras | Not working | |
| Sensors, fingerprint, NFC | Not working | |

Technical details are in [docs/hardware.md](docs/hardware.md).

## Requirements

**Phone**

- Unlocked bootloader. Unlocking it erases all data on the phone.
- Android with root access over ADB, used once to copy the firmware.

**Computer**

- Linux or macOS
- Docker, `adb`, `fastboot`, `curl` and Python 3
- 10 GB of free disk space, or 25 GB to build ztOS as well

## Building and booting

> [!WARNING]
> Do not flash the boot image. It has only been tested with `fastboot boot`.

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

3. Build the boot image, which is written to `build/avatrn-boot.img`:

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

## Desktop environments

| Environment | Status |
|---|---|
| [ztOS](desktops/ztos) | Working |
| postmarketOS (Plasma Mobile, Phosh, GNOME Mobile) | Planned |

`scripts/load-rootfs.sh` copies a root filesystem to the phone's RAM and starts it. It accepts an
EROFS image of an arm64 distribution that uses systemd. Changes made while it is running are lost
on reboot.

Ubuntu Touch ports normally use the Android kernel, so it is not supported here.

## Repository layout

| Path | Contents |
|---|---|
| `patches/` | Kernel patches for Linux 6.18.55, applied after the SM6450 base patches |
| `config/` | Kernel options, merged with the postmarketOS SM6450 configuration |
| `boot/` | Boot shim, image packer and initramfs scripts |
| `scripts/` | Download, build and boot scripts |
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
- [postmarketOS](https://postmarketos.org)
- The Mesa freedreno and Linux MSM developers

## License

GPL-2.0, unless a file states otherwise. See [LICENSE](LICENSE). Firmware is the property of
Motorola and Qualcomm and is not distributed in this repository.
