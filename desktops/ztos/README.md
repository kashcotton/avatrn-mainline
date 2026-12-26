# ztOS

[ztOS](https://github.com/Zerone-Laboratories/ztOS) is Arch Linux ARM with a shell that looks
like Windows Phone. `build-rootfs.sh` downloads its QEMU image and changes the few things that
are different on this phone.

    ./desktops/ztos/build-rootfs.sh
    ./scripts/load-rootfs.sh build/ztos.erofs

The login is `zerone` with the password `toor`. For root over SSH, put your public key in
`build/authorized_keys` before building the image, then use `scripts/ssh.sh`.

Android apps (Waydroid) and ztOS's power management daemon are turned off because I haven't
tried them yet.

## Touch patch

`ztmetro-touch.patch` makes swiping between pages easier and flicks less jumpy. The image comes
with a compiler and the patched source, so the easiest way to build it is on the phone:

    ./scripts/ssh.sh
    cd /usr/src/ztmetro
    make -j8 ztmetro settings/ztsettings devtest/zrndevtest devices/ztdevices files/ztfiles \
        phone/ztphone messages/ztmessages contacts/ztcontacts store/ztstore

It takes about two minutes. Copy those programs into a flat `build/ztmetro-bin.tar` and the next
image you build will include them.

The patch is GPL-3.0, like ztOS.
