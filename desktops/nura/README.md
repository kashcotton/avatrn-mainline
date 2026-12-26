# Nura

[Nura](https://nura.eco) used to be called postmarketOS. `build-rootfs.sh` builds an image from its
packages, with Plasma Mobile and the usual apps.

    ./desktops/nura/build-rootfs.sh
    ./scripts/load-rootfs.sh build/nura.erofs

The user is `user` and the password `147147`, which is also the PIN for the lock screen. For root
over SSH, put your public key in `build/authorized_keys` before building the image, then use
`scripts/ssh.sh`.

To get a different interface, set `UI`, for example `UI=phosh`. Only Plasma Mobile has been tested.

`iio-sensor-proxy-delay.patch` makes the screen wait until you hold the phone still before it
rotates. `plasma-mobile-status-bar.patch` lines up the status bar with the camera hole, and
`plasma-dialer-imei.patch` makes the IMEI fit on the screen and adds a button to copy it.

Waydroid is in the image, but it hasn't been tested.
