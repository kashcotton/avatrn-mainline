// SPDX-License-Identifier: GPL-2.0-only
/*
 * map-super /dev/super-partition prefix
 *
 * Android keeps several partitions inside "super". This creates a device for each one whose
 * name starts with the prefix and prints "name /dev/dm-N" for it. If super is read-only, they are
 * too. The list of partitions is never changed.
 *
 * The format is described in Android's system/core/fs_mgr/liblp.
 */
#include <linux/dm-ioctl.h>
#include <linux/fs.h>

#define GEOMETRY_OFFSET		4096
#define GEOMETRY_MAGIC		0x616c4467
#define METADATA_OFFSET		12288
#define HEADER_MAGIC		0x414c5030
#define SECTOR			512ULL
#define MAX_METADATA		(256 * 1024)
#define MAX_TARGETS		64

struct geometry {
	unsigned int magic, struct_size;
	unsigned char checksum[32];
	unsigned int metadata_max_size, metadata_slot_count, logical_block_size;
} __attribute__((packed));

struct table {
	unsigned int offset, count, size;
} __attribute__((packed));

struct header {
	unsigned int magic;
	unsigned short major, minor;
	unsigned int header_size;
	unsigned char header_checksum[32];
	unsigned int tables_size;
	unsigned char tables_checksum[32];
	struct table partitions, extents, groups, devices;
} __attribute__((packed));

struct partition {
	char name[36];
	unsigned int attributes, first_extent, extent_count, group;
} __attribute__((packed));

struct extent {
	unsigned long long sectors;
	unsigned int type;
	unsigned long long start;
	unsigned int device;
} __attribute__((packed));

static char metadata[2][MAX_METADATA];
static int read_only;
static char request[16384] __attribute__((aligned(8)));

static void die(const char *message)
{
	fprintf(stderr, "map-super: %s\n", message);
	exit(1);
}

static void read_at(int fd, unsigned long long offset, void *buffer, size_t size)
{
	size_t done = 0;

	if (lseek(fd, offset, SEEK_SET) != (off_t)offset)
		die("can't seek");
	while (done < size) {
		ssize_t n = read(fd, (char *)buffer + done, size - done);

		if (n <= 0)
			die("can't read");
		done += n;
	}
}

static int table_ok(const struct header *h, const struct table *t, size_t size, unsigned int max)
{
	return t->size == size && t->offset <= h->tables_size &&
	       t->count <= (h->tables_size - t->offset) / size &&
	       h->header_size + (unsigned long long)h->tables_size <= max;
}

static const struct header *check(const char *data, unsigned int max)
{
	const struct header *h = (const void *)data;
	const struct partition *p;
	unsigned int i;

	if (h->magic != HEADER_MAGIC || h->major != 10 || h->header_size < sizeof(*h))
		return NULL;
	if (!table_ok(h, &h->partitions, sizeof(struct partition), max) ||
	    !table_ok(h, &h->extents, sizeof(struct extent), max))
		return NULL;
	p = (const void *)(data + h->header_size + h->partitions.offset);
	for (i = 0; i < h->partitions.count; i++)
		if (p[i].first_extent > h->extents.count ||
		    p[i].extent_count > h->extents.count - p[i].first_extent)
			return NULL;
	return h;
}

static const struct partition *partitions(const struct header *h)
{
	return (const void *)((const char *)h + h->header_size + h->partitions.offset);
}

static const struct extent *extents(const struct header *h)
{
	return (const void *)((const char *)h + h->header_size + h->extents.offset);
}

static struct dm_ioctl *new_request(const char *name, unsigned int flags)
{
	struct dm_ioctl *io = (void *)request;

	memset(request, 0, sizeof(request));
	io->version[0] = DM_VERSION_MAJOR;
	io->data_size = sizeof(request);
	io->data_start = sizeof(*io);
	io->flags = flags;
	strlcpy(io->name, name, sizeof(io->name));
	return io;
}

static void map(int dm, const char *super, const struct header *h, const struct partition *p,
		const char *name)
{
	const struct extent *e = extents(h) + p->first_extent;
	struct dm_ioctl *io;
	unsigned long long sector = 0;
	unsigned int i;
	char *out;

	if (!p->extent_count || p->extent_count > MAX_TARGETS)
		die("unexpected number of extents");

	io = new_request(name, read_only ? DM_READONLY_FLAG : 0);
	if (ioctl(dm, DM_DEV_CREATE, io))
		die("can't create the device");

	io = new_request(name, read_only ? DM_READONLY_FLAG : 0);
	io->target_count = p->extent_count;
	out = request + sizeof(*io);
	for (i = 0; i < p->extent_count; i++) {
		struct dm_target_spec *spec = (void *)out;

		if (e[i].type != 0 || e[i].device != 0)
			die("unexpected type of extent");
		spec->sector_start = sector;
		spec->length = e[i].sectors;
		strcpy(spec->target_type, "linear");
		snprintf(out + sizeof(*spec), 64, "%s %llu", super, e[i].start);
		spec->next = sizeof(*spec) + 64;
		out += spec->next;
		sector += e[i].sectors;
	}
	if (ioctl(dm, DM_TABLE_LOAD, io))
		die("can't load the table");

	io = new_request(name, 0);
	if (ioctl(dm, DM_DEV_SUSPEND, io))
		die("can't start the device");
	printf("%s /dev/dm-%u\n", name, (unsigned int)(io->dev & 0xff) |
	       (unsigned int)((io->dev >> 12) & 0xfff00));
}

/* An Android update may have given our space to something else */
static int in_use(const struct header *h, const struct extent *ours, const char *prefix)
{
	const struct partition *p = partitions(h);
	unsigned int i, j;

	for (i = 0; i < h->partitions.count; i++) {
		if (!strncmp(p[i].name, prefix, strlen(prefix)))
			continue;
		for (j = 0; j < p[i].extent_count; j++) {
			const struct extent *e = extents(h) + p[i].first_extent + j;

			if (e->type == 0 && e->start < ours->start + ours->sectors &&
			    ours->start < e->start + e->sectors)
				return 1;
		}
	}
	return 0;
}

int main(int argc, char **argv)
{
	const struct header *slots[2], *h = NULL;
	const struct partition *p;
	struct geometry g;
	unsigned int i, j, k, found = 0;
	int fd, dm;

	if (argc != 3)
		die("usage: map-super device prefix");
	fd = open(argv[1], O_RDONLY);
	if (fd < 0)
		die("can't open super");
	if (ioctl(fd, BLKROGET, &read_only))
		die("can't tell if super is read-only");
	read_at(fd, GEOMETRY_OFFSET, &g, sizeof(g));
	if (g.magic != GEOMETRY_MAGIC || g.metadata_max_size > MAX_METADATA ||
	    g.metadata_slot_count < 2)
		die("this isn't a super partition");

	for (i = 0; i < 2; i++) {
		read_at(fd, METADATA_OFFSET + (unsigned long long)i * g.metadata_max_size,
			metadata[i], g.metadata_max_size);
		slots[i] = check(metadata[i], g.metadata_max_size);
		if (!slots[i])
			continue;
		p = partitions(slots[i]);
		for (j = 0; !h && j < slots[i]->partitions.count; j++)
			if (!strncmp(p[j].name, argv[2], strlen(argv[2])))
				h = slots[i];
	}
	close(fd);
	if (!h)
		die("no partitions with this prefix");

	p = partitions(h);
	for (i = 0; i < h->partitions.count; i++) {
		if (strncmp(p[i].name, argv[2], strlen(argv[2])))
			continue;
		for (j = 0; j < p[i].extent_count; j++)
			for (k = 0; k < 2; k++)
				if (slots[k] && in_use(slots[k], extents(h) + p[i].first_extent + j,
						       argv[2]))
					die("Android uses the same space, not touching it");
	}

	dm = open("/dev/mapper/control", O_RDWR);
	if (dm < 0)
		die("can't open /dev/mapper/control");
	for (i = 0; i < h->partitions.count; i++) {
		char name[37] = { 0 };

		if (strncmp(p[i].name, argv[2], strlen(argv[2])))
			continue;
		memcpy(name, p[i].name, 36);
		map(dm, argv[1], h, &p[i], name);
		found++;
	}
	return found ? 0 : 1;
}
