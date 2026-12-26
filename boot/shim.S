/* SPDX-License-Identifier: GPL-2.0-only */
/*
 * The bootloader only hands over its own device tree. This sits in front of
 * the kernel, looks like an arm64 Image to the bootloader, and starts the real
 * one with our device tree instead.
 *
 *   +0x000000  this
 *   +0x001000  device tree
 *   +0x200000  kernel Image
 */
	.globl _start
_start:
.Lstart:				/* local, so the assembler can resolve it */
	b	1f
	.long	0
	.quad	0			/* text_offset */
	.quad	IMAGE_SIZE		/* set by mkboot.py */
	.quad	0xa			/* little endian, 4K pages, load anywhere */
	.quad	0, 0, 0
	.ascii	"ARM\x64"
	.long	0

1:	adr	x0, .Lstart
	add	x4, x0, #0x200000
	add	x0, x0, #0x1000

	/* Paint the top 64 lines green to show that we got this far */
	mov	x5, #0xb8000000
	mov	w6, #0xff00
	movk	w6, #0xff00, lsl #16
	mov	w7, #0x0e00		/* 1080 * 64 pixels */
	movk	w7, #0x1, lsl #16
2:	str	w6, [x5], #4
	subs	w7, w7, #1
	b.ne	2b
	dsb	sy

	mov	x1, xzr
	mov	x2, xzr
	mov	x3, xzr
	br	x4
