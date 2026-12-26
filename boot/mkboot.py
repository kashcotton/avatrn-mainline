#!/usr/bin/env python3
"""Pack the shim, device tree and kernel into a boot image for fastboot.

usage: mkboot.py Image board.dtb out.img [ufs]

With "ufs" it starts the installed system, otherwise it waits for one to be copied to RAM.
"""
import gzip
import os
import struct
import subprocess
import sys
import tempfile

DTB_OFFSET = 0x1000
KERNEL_OFFSET = 0x200000
# The image is loaded around 0xa8000000 and Motorola's log buffers start at 0xadfff000
MAX_SIZE = 0x5000000


def build_shim(size, tmp):
    src = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'shim.S')
    obj, binary = tmp + '/shim.o', tmp + '/shim.bin'
    subprocess.check_call(['clang', '--target=aarch64-linux-gnu', f'-DIMAGE_SIZE={size:#x}',
                           '-c', src, '-o', obj])
    # It is never linked, so it can't have relocations
    relocs = subprocess.check_output(['llvm-readobj', '-r', obj], text=True)
    assert 'R_AARCH64' not in relocs
    subprocess.check_call(['llvm-objcopy', '-O', 'binary', '-j', '.text', obj, binary])
    with open(binary, 'rb') as f:
        shim = f.read()
    assert len(shim) <= DTB_OFFSET
    return shim


def main():
    image, dtb, out = sys.argv[1:4]
    with open(image, 'rb') as f:
        kernel = f.read()
    with open(dtb, 'rb') as f:
        tree = f.read()
    if sys.argv[4:] == ['ufs']:
        assert tree.count(b'avatrn.root=ram') == 1
        tree = tree.replace(b'avatrn.root=ram', b'avatrn.root=ufs')
        # Printing everything on the screen is slow. The length has to stay the same.
        verbose = b'earlycon=efifb keep_bootcon console=tty0 loglevel=7 printk.devkmsg=on'
        assert tree.count(verbose) == 1
        tree = tree.replace(verbose, b'console=tty0 loglevel=4'.ljust(len(verbose)))
    assert kernel[56:60] == b'ARM\x64', 'not an arm64 Image'
    assert DTB_OFFSET + len(tree) <= KERNEL_OFFSET

    # image_size from the header, which includes the bss
    size = KERNEL_OFFSET + struct.unpack_from('<Q', kernel, 16)[0]
    assert size < MAX_SIZE, f'image too big: {size:#x}'

    with tempfile.TemporaryDirectory() as tmp:
        blob = build_shim(size, tmp).ljust(DTB_OFFSET, b'\0') + tree
        blob = blob.ljust(KERNEL_OFFSET, b'\0') + kernel
        # The bootloader refuses a gzipped kernel without a device tree after it
        with open(tmp + '/kernel', 'wb') as f:
            f.write(gzip.compress(blob, 6) + tree)
        subprocess.check_call(['mkbootimg', '--header_version', '4',
                               '--kernel', tmp + '/kernel', '-o', out])
    print(f'{out}: {os.path.getsize(out) / 1e6:.1f} MB')


main()
