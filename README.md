# Mainline Linux on the Motorola Edge 2024

This is a port of mainline Linux to the Motorola Edge 2024 (codename `avatrn`, model XT2405,
Snapdragon 7s Gen 2). The goal is to run a normal Linux distro with whatever mobile desktop you
like, without Android underneath.

It's early. Right now it only runs from RAM: you boot it with `fastboot boot`, nothing is written
to the phone, and holding the power button takes you back to Android. You can't install it yet
and you can't use it as a phone.

<img src="docs/ztos.png" width="240" alt="ztOS running on the phone">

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

## What works

| | |
|---|---|
| Display | Yes, 1080x2400 at 144 Hz, with brightness |
| Touchscreen | Yes, with multi-touch |
| GPU | Yes, OpenGL ES 3.2 with Mesa 26.3 or newer |
| USB | Yes, serial console and network to a computer |
| Internal storage | Works, but turned off for now so that nothing can damage your data |
| Wi-Fi, Bluetooth | No |
| Sound | No |
| Calls, SMS, mobile data | No |
| Battery level, charging control | No |
| Cameras, sensors, fingerprint, NFC | No |

I only have the 8 GB XT2405-1, so that's the only one it has been tested on.

## Desktops

The kernel doesn't care what runs on top of it. [ztOS](desktops/ztos), which looks like Windows
Phone, is the only one I've set up so far. I'd like to get postmarketOS going next, since that
brings Plasma Mobile, Phosh and GNOME Mobile. `scripts/load-rootfs.sh` should start any arm64
root filesystem that uses systemd.

Ubuntu Touch is a different story. It normally uses the Android kernel, so most of this wouldn't
help.

## Trying it

You need:

- an unlocked bootloader (unlocking erases the phone)
- Android with root over adb, only once, to copy the GPU firmware
- Linux or macOS with Docker, `adb`, `fastboot`, `curl` and Python 3
- about 10 GB of disk space, or 25 GB with ztOS

Then:

    ./scripts/fetch.sh       # download the kernel and patches
    ./scripts/firmware.sh    # copy the GPU firmware from the phone
    ./scripts/build.sh       # build build/avatrn-boot.img
    ./scripts/boot.sh        # boot it, without flashing

You should see a green bar, then kernel messages. After that there's a shell on the USB serial
port (`/dev/ttyACM0` on Linux, `/dev/cu.usbmodemavatrn01` on macOS). It goes back to Android after
10 minutes unless you run `touch /run/hold`.

For a desktop, continue with [desktops/ztos](desktops/ztos).

**Don't flash this.** There's no reason to, and I haven't tested what happens. If something goes
wrong with a RAM boot, hold power until the phone restarts. You do all of this at your own risk.

## What's in here

- `patches/` kernel patches, on top of 6.18.55 and the SM6450 patches from the Xperia 10 VI port
- `boot/` the small loader and initramfs
- `config/` kernel options on top of the postmarketOS config
- `desktops/` root filesystems
- `docs/hardware.md` notes about the hardware

## Help wanted

Wi-Fi is next, then sound. If you have this phone and want to help, or you've tried it on another
model, open an issue.

## Support

If this is useful to you, you can support it through
[GitHub Sponsors](https://github.com/sponsors/kashcotton) or
[Ko-fi](https://ko-fi.com/kashcotton).

## Credits

Most of the SoC support comes from Bruno Gregório's
[Xperia 10 VI port](https://github.com/bruno-gregorio/nura-xperia-10-vi), which uses nearly the
same chip. This wouldn't exist without it. Thanks also to the ztOS, postmarketOS, Mesa freedreno
and Linux MSM people.

## License

GPL-2.0, except where a file says otherwise. The firmware belongs to Motorola and Qualcomm and
isn't included.
