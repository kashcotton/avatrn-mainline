#!/usr/bin/env python3
"""Add or remove Linux partitions in a copy of the start of Android's super partition.

  super.py show START
  super.py list START SLOT
  super.py add START OUT SLOT NAME=BYTES...
  super.py remove START OUT SLOT

START holds the first megabyte of super. OUT gets the same megabyte with the new table for SLOT
(a or b), and "NAME OFFSET BYTES" is printed for each partition. "list" prints the same for the
ones that are there already. The other slot is not changed.

fastbootd can create partitions too, but it writes the table of the running slot over the table of
the other one. This only uses space that no slot uses.

The format is described in Android's system/core/fs_mgr/liblp.
"""
import hashlib
import struct
import sys

MIB = 1 << 20
SECTOR = 512
GEOMETRY = 4096
METADATA = 12288
PREFIX = "linux_"
PARTITION = struct.Struct("<36s4I")
EXTENT = struct.Struct("<QIQI")


def die(message):
    sys.exit("super.py: " + message)


class Table:
    def __init__(self, blob):
        magic, major, self.minor, self.header_size = struct.unpack_from("<IHHI", blob)
        if magic != 0x414C5030 or major != 10:
            die("not a partition table")
        self.header = bytearray(blob[:self.header_size])
        size, = struct.unpack_from("<I", blob, 44)
        body = blob[self.header_size:self.header_size + size]
        plain = bytearray(self.header)
        plain[12:44] = bytes(32)
        if hashlib.sha256(plain).digest() != blob[12:44]:
            die("bad header checksum")
        if hashlib.sha256(body).digest() != blob[48:80]:
            die("bad table checksum")
        parts = []
        for i in range(4):
            offset, count, entry = struct.unpack_from("<3I", blob, 80 + 12 * i)
            if offset + count * entry > size:
                die("table out of range")
            parts.append((entry, [body[offset + n * entry:offset + (n + 1) * entry]
                                  for n in range(count)]))
        self.entries = [entry for entry, _ in parts]
        if self.entries[0] != PARTITION.size or self.entries[1] != EXTENT.size:
            die("unexpected table layout")
        self.partitions = [list(PARTITION.unpack(p)) for p in parts[0][1]]
        self.extents = [EXTENT.unpack(e) for e in parts[1][1]]
        self.groups, self.devices = parts[2][1], parts[3][1]
        if len(self.devices) != 1:
            die("more than one super device")
        # block device: first sector, alignment, alignment offset, size
        self.first, _, _, self.size = struct.unpack_from("<QIIQ", self.devices[0])

    def name(self, partition):
        return partition[0].rstrip(b"\0").decode()

    def used(self):
        return [(e[2], e[2] + e[0]) for e in self.extents if e[1] == 0]

    def remove_linux(self):
        ours = [p for p in self.partitions if self.name(p).startswith(PREFIX)]
        gone = {i for p in ours for i in range(p[2], p[2] + p[3])}
        self.partitions = [p for p in self.partitions if p not in ours]
        for p in self.partitions:
            p[2] -= sum(i < p[2] for i in gone)
        self.extents = [e for i, e in enumerate(self.extents) if i not in gone]

    def add(self, name, start, sectors):
        group = [g[:36].rstrip(b"\0") for g in self.groups].index(b"default")
        self.partitions.append([name.encode(), 0, len(self.extents), 1, group])
        self.extents.append((sectors, 0, start, 0))

    def pack(self, limit):
        lists = [[PARTITION.pack(*p) for p in self.partitions],
                 [EXTENT.pack(*e) for e in self.extents], self.groups, self.devices]
        header, body = bytearray(self.header), b""
        for i, entries in enumerate(lists):
            struct.pack_into("<3I", header, 80 + 12 * i, len(body), len(entries), self.entries[i])
            body += b"".join(entries)
        struct.pack_into("<I", header, 44, len(body))
        header[48:80] = hashlib.sha256(body).digest()
        header[12:44] = bytes(32)
        header[12:44] = hashlib.sha256(header).digest()
        blob = bytes(header) + body
        if len(blob) > limit:
            die("the table is full")
        return blob + bytes(limit - len(blob))


def load(path):
    start = bytearray(open(path, "rb").read())
    magic, size = struct.unpack_from("<II", start, GEOMETRY)
    if len(start) != MIB or magic != 0x616C4467:
        die("%s isn't the first megabyte of super" % path)
    geometry = bytearray(start[GEOMETRY:GEOMETRY + size])
    geometry[8:40] = bytes(32)
    if hashlib.sha256(geometry).digest() != start[GEOMETRY + 8:GEOMETRY + 40]:
        die("bad geometry checksum")
    limit, slots = struct.unpack_from("<II", start, GEOMETRY + 40)
    if slots < 2 or METADATA + 2 * limit * slots > MIB:
        die("unexpected geometry")
    return start, limit, slots


def read_slot(start, limit, slots, slot):
    main = METADATA + limit * slot
    backup = main + limit * slots
    if start[main:main + limit] != start[backup:backup + limit]:
        die("the backup table of slot %s differs" % "ab"[slot])
    return Table(bytes(start[main:main + limit]))


def show(path):
    start, limit, slots = load(path)
    for slot in range(2):
        table = read_slot(start, limit, slots, slot)
        print("slot", "ab"[slot])
        for p in table.partitions:
            where = ["%.0f-%.0f" % (e[2] * SECTOR / MIB, (e[2] + e[0]) * SECTOR / MIB)
                     for e in table.extents[p[2]:p[2] + p[3]] if e[1] == 0]
            print("  %-20s %s" % (table.name(p), " ".join(where)))


def list_linux(path, slot):
    start, limit, slots = load(path)
    table = read_slot(start, limit, slots, "ab".index(slot))
    for p in table.partitions:
        if table.name(p).startswith(PREFIX):
            sectors, _, first, _ = table.extents[p[2]]
            print(table.name(p), first * SECTOR, sectors * SECTOR)


def change(path, out, slot, wanted):
    start, limit, slots = load(path)
    slot = "ab".index(slot)
    tables = [read_slot(start, limit, slots, i) for i in range(2)]
    mine = tables[slot]
    mine.remove_linux()
    # After an update the other slot can have a copy of our entries. map-super checks for that.
    used = [area for table in tables for area in table.used()]
    align = MIB // SECTOR
    position = max([mine.first] + [end for _, end in used])
    for name, size in wanted:
        if not name.startswith(PREFIX) or len(name) > 35:
            die("bad name " + name)
        position = -(-position // align) * align
        sectors = -(-size // MIB) * align
        if (position + sectors) * SECTOR > mine.size:
            die("not enough space in super: %s needs %d MiB, %d MiB left" %
                (name, sectors // align, mine.size // MIB - position // align))
        mine.add(name, position, sectors)
        print(name, position * SECTOR, sectors * SECTOR)
        position += sectors
    blob = mine.pack(limit)
    for offset in (METADATA + limit * slot, METADATA + limit * (slots + slot)):
        start[offset:offset + limit] = blob
    read_slot(start, limit, slots, slot)
    with open(out, "wb") as f:
        f.write(start)


def main(args):
    if len(args) == 2 and args[0] == "show":
        show(args[1])
    elif len(args) == 3 and args[0] == "list" and args[2] in ("a", "b"):
        list_linux(args[1], args[2])
    elif len(args) >= 5 and args[0] == "add" and args[3] in ("a", "b"):
        change(args[1], args[2], args[3],
               [(n, int(s)) for n, s in (a.split("=") for a in args[4:])])
    elif len(args) == 4 and args[0] == "remove" and args[3] in ("a", "b"):
        change(args[1], args[2], args[3], [])
    else:
        sys.exit(__doc__)


main(sys.argv[1:])
