#!/usr/bin/env python3
"""Run a command on the phone's USB serial console.

usage: serial.py 'command' [timeout in seconds]

For an interactive shell use screen or picocom on the same port.
"""
import glob
import os
import select
import sys
import termios
import time
import tty


def find_port():
    for pattern in ('/dev/cu.usbmodemavatrn*', '/dev/serial/by-id/*avatrn*'):
        ports = sorted(glob.glob(pattern))
        if ports:
            return ports[0]
    sys.exit("No serial port, is the phone running the test system?")


def read_until(fd, marker, timeout):
    data = b''
    end = time.time() + timeout
    while marker not in data and time.time() < end:
        if select.select([fd], [], [], 0.2)[0]:
            try:
                data += os.read(fd, 65536)
            except BlockingIOError:
                pass
    return data


def write(fd, data):
    while data:
        try:
            data = data[os.write(fd, data[:512]):]
        except BlockingIOError:
            time.sleep(0.01)


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    command = sys.argv[1]
    timeout = float(sys.argv[2]) if len(sys.argv) > 2 else 20

    fd = os.open(find_port(), os.O_RDWR | os.O_NOCTTY | os.O_NONBLOCK)
    tty.setraw(fd)
    attrs = termios.tcgetattr(fd)
    attrs[2] |= termios.CLOCAL
    termios.tcsetattr(fd, termios.TCSANOW, attrs)

    # The quotes keep the markers from matching their own echo
    write(fd, b'\x03\nstty -echo; PS1=; echo RE""ADY\n')
    read_until(fd, b'READY\r\n', 5)
    write(fd, command.encode() + b'\necho; echo __EN""D__$?\n')

    out = read_until(fd, b'__END__', timeout)
    out += read_until(fd, b'\n', 1)
    text, _, status = out.decode(errors='replace').replace('\r\n', '\n').partition('__END__')
    print(text.rstrip())
    sys.exit(0 if status.strip() == '0' else 1)


main()
