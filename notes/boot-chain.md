# The boot chain of the NanoKVM boards (SG2002)

State: 2026-12-25. Nothing here was run on a board. "Card" means the public
image `20260610_NanoKVM_Rev1_4_3.img`, which was only read.

## Is a newer fip.bin needed?

**No. As far as the source shows, the `fip.bin` already on the card can start
kernel 5.10.276. Keep it, and change only `boot.sd`.**

Reasons:

- The old U-Boot loads any `boot.sd` with the right configuration name and
  addresses. It has no check on the kernel version.
- Newer scpcom U-Boot adds `reserved_mem_addr=` and `reserved_mem_size=` to
  the command line. Their kernel uses them if present. Without them it uses
  the sizes in the device tree, which is what the old `fip.bin` leads to.
- The OpenSBI already on the card serves the running 5.10 kernel. The
  project configuration that the new kernel starts from keeps the old SBI calls
  enabled (`CONFIG_RISCV_SBI_V01=y`).

It is also the smaller risk. A bad `boot.sd` still leaves a working U-Boot
that prints on the serial port. A bad `fip.bin` can leave nothing at all.

What `boot.sd` must keep:

| Item | Value |
|---|---|
| Configuration name | `config-sg2002_licheervnano_sd` |
| Kernel load and entry address | `0x80200000` |
| Size of `boot.sd` | at most 16 MB (buffer at `0x81800000`) |
| Kernel in memory, unpacked | at most 22 MB, or it overwrites that buffer |
| Video memory (`ion`) in the device tree | 75 MB, as on the card |

A 5.10.276 `Image` built on 2026-12-25 was 9,683,968
bytes (9,965,568 in memory), so it fits. The card's kernel takes 9,273,344 in
memory. That build may since have been replaced.

The one good reason for our own `fip.bin` is the fuses, below. That is a
separate step, tested on its own.

## The stages

| Stage | In `fip.bin` as | Source | Our version | Licence |
|---|---|---|---|---|
| Boot ROM | in the chip | closed | fixed | closed |
| First stage (FSBL): clocks, DDR, loads the rest | `bl2` | scpcom/sophgo-fsbl | `1e73867d` | mixed, see below |
| OpenSBI | `monitor`, at `0x80000000` | scpcom/opensbi | `3491ae41`, based on 1.2 | BSD-2-Clause |
| U-Boot 2021.10 | `loader_2nd`, LZMA, at `0x80200000` | scpcom/u-boot | `b9ac6368` | GPL-2.0+ |
| FreeRTOS on the second core | `blcp_2nd`, at `0x8fe00000` | scpcom/FreeRTOS | left out, as on the card | kernel MIT |
| Linux, ramdisk, device tree | not in `fip.bin`; in `boot.sd` | kernel project | - | GPL-2.0 |

Full commits are in `sources.conf`.

FSBL licences: by SPDX tag mostly Unlicense (146 files) and BSD-3-Clause (60),
with a few GPL-2.0+ and eCos-2.0. Some files grant nothing: `cryptodma.h`
(Bitmain) and `efuse.h` (Cvitek) say "All rights reserved", and `bl2_main.c` and
`security.c` name no licence. We did not list every such file. scpcom's
repository has no licence file; Sipeed's copy has a GPL-2 one. Settle this before publishing binaries.

### Parts that exist only as binaries

- **Boot ROM.** Closed and fixed. The FSBL also calls functions in it.
- **DDR setup is not a blob.** It is C source with register tables.
- **`ddr_param.bin`** (8 KB) is packed and loaded, but the code only prints its
  first word. Sipeed's current tree no longer packs it.
- `bl31.bin` and `bl32.bin` in the tree are for ARM and unused here.
- Sipeed's FreeRTOS tree has binary audio objects. We build no FreeRTOS.
- The compiler is a prebuilt download (Xuantie GCC 10.2, pinned by checksum).

## What we built

| | Card | gluur | scpcom | sipeed |
|---|---|---|---|---|
| Size in bytes | 440,832 | 481,280 | 562,176 | 439,296 |
| FSBL | `0x8200` | `0x8400` | `0x8600` | `0x9c00` |
| `ddr_param` | yes | yes, identical | yes | none |
| Second core | none | none | `0x13200` | none |
| OpenSBI | `0x1c000` | `0x25000` | - | `0x1c000` |
| U-Boot, packed | `0x43800` | `0x44400` | `0x44c00` | `0x43800` |
| Code that writes fuses | yes | **no** | yes | yes |

SHA-256 of ours:
`0ffbc01adcd4e40f0f37312d5a20bd3f407280b1ff12eb41614112e0621f9226`.
Building again, and building in a different directory, gives the same bytes.

`fipinfo.py` checks magic values, all checksums, alignment, bounds, overlap,
that U-Boot unpacks, and that nothing is signed or encrypted. All checks pass on
the card's file, ours and the mainline one.

The OpenSBI from our Sipeed build differs from the card's in 2 of 114,688
bytes. So the build reproduces that part of the card almost exactly.

## Sipeed compared with scpcom

- **Memory chips.** On 2026-11-06 Sipeed added support for more DDR chips to
  the FSBL (package types 8 to 11). scpcom's version and the card's lack it. **A
  newer board with such memory may not start with our `fip.bin`.** Before that
  change the DDR tables of the two trees are the same.
- FSBL: scpcom adds resume from suspend and changes the clock order.
- OpenSBI: Sipeed has 0.9, scpcom is based on 1.2. The card has Sipeed's.
- U-Boot: same base. scpcom adds a NanoKVM display command, the reserved
  memory arguments, a fix in the device tree overlap check and a 1 ms delay in
  the SD driver. Sipeed has an i2c overflow fix of 2025-12-17 that scpcom lacks.
- FreeRTOS: scpcom turns it on, Sipeed and the card do not.
- Device tree: scpcom runs the SD card at 50 MHz instead of 25, and adds nodes.
- Both trees reserve 105 MB for video. NanoKVM cards use 75 MB, and so do we.

## Mainline

What it can do, by its documentation and configuration: U-Boot v2026.10 has
`sipeed_licheerv_nano_defconfig` with serial port and SD card. OpenSBI v1.9
has a generic platform for it.

What it cannot do:

- It has no first stage. Clocks and DDR still need the vendor FSBL.
- It does not start our `boot.sd` by itself: its boot command looks for
  standard distribution boot files.
- No boot picture, no video, no Ethernet, no watchdog.

`build-mainline.sh` puts both behind our FSBL. The result is well formed (609,792
bytes, SHA-256 `e8ec7d758df7ae6a47221480f0742c1e74c5f59f0a2c9e7115c69890d42b9f8c`).
On paper it reaches the U-Boot prompt. Unproven: the 32-byte loader header we
add in front of U-Boot, which moves its load address to `0x801fffe0`. OpenSBI
1.9 needs a newer compiler than the vendor's; the script takes Debian's, which is
not pinned, so this variant is not reproducible over time.

## What the boot stage decides

| Topic | Decided where | Value |
|---|---|---|
| DDR type | FSBL reads the package type from a fuse | - |
| Memory for Linux | device tree in `boot.sd`; U-Boot does not change it | 254 MB; top 2 MB kept for the second core |
| Memory for video | device tree | 75 MB at `0x8b300000` |
| Boot picture | device tree and U-Boot, must agree | 8000 KB at `0x8ab30000` |
| OpenSBI | build | first 512 KB |
| Command line | U-Boot, replaces the one in the device tree | below |
| Board type | build, one name for all three boards | user space tells them apart |
| Device tree | the configuration name in `boot.sd` | one only |
| Environment storage | none; changes are not saved | `uEnv.txt` can override |
| Boot delay | U-Boot | 0 seconds |
| Console | U-Boot and kernel | `ttyS0`, 115200 baud |

Command line on the card: `root=/dev/mmcblk0p2 rootwait rw
console=ttyS0,115200 earlycon=sbi riscv.fwsz=0x80000 release loglevel=0`.

**`uEnv.txt`.** The card's U-Boot reads this file from the first partition
before it boots, and takes any variable from it. So log level, root partition
and boot command can change without a new `fip.bin`. It is plain text,
`name=value` per line, and must end with a newline followed by a zero byte;
otherwise U-Boot also reads whatever was in memory after it.

**Watchdog.** The FSBL starts the watchdog only in its reset routine, after a
fatal error. U-Boot has no watchdog driver. So it is off when Linux starts, and
nothing resets the board if the kernel hangs before its own driver runs.

**How `boot.sd` is made.** It is a U-Boot FIT image. The vendor build fills in
the template `multi.its` (uncompressed `Image`, ramdisk `boot.cpio.gz`, one
device tree), sets load and entry to `0x80200000`, and runs `mkimage -f multi.its
-r boot.itb`. The result is copied to the card as `boot.sd`. Our build leaves a
matching `mkimage` in its output.

## Fuses: can the chip be made unbootable?

**Yes, by writing fuses. Nothing else on these SD-booting boards is permanent.**
Fuses can turn on secure boot, after which the chip refuses unsigned cards for
good.

- The vendor FSBL, including the card's, writes to fuses **by itself on every
  boot** if two bits are still clear. They only lock the chip's serial number
  against change, and do not affect booting. A board that has run a vendor card has
  very likely had this done already.
- The vendor U-Boot has the commands `efusew` and `efusew_word`, which also
  work over USB download. Those are the dangerous ones.

Our patches remove all of it. `check-no-fuse-writes.sh` passes on our build and
fails on the scpcom and Sipeed builds, so the check does detect the code. What is
left only reads fuses. U-Boot's general `mw` command can still write any
register by hand.

## Can it be built without GNU?

On the board, mostly already: U-Boot, Linux and BusyBox are GPL but not GNU
projects, OpenSBI is BSD, and Alpine uses musl. The build does use GNU tools: GCC,
binutils, make, bison, bash. Mainline U-Boot and OpenSBI support Clang. The FSBL
would need small changes for its T-Head instructions. The vendor's 5.10 kernel is
the hard part. No GPL code at all is not realistic. None of this was tried;
prove the GCC build on hardware first, then move one stage at a time.
