# Gluur boot chain for the SG2002

> [!IMPORTANT]
> **This repository has moved** to [`soc/sg200x/boot`](https://github.com/gluur/gluur/tree/main/soc/sg200x/boot) in `gluur/gluur`, next to the kernel for the same chip.
> Nothing changes here any more. The releases and the notes stay, and the new place gives the same `fip.bin` as 0.1.1.

This repository builds `fip.bin`, the first file that a Sophgo SG2002 loads from the SD card. It is for the NanoKVM Cube, Lite and PCIe, and uses only pinned public source. One file serves all three boards.

It is a part of Gluur, open source software to see and control a computer from a browser. Gluur replaces closed parts of these boards with open ones, wherever that is possible. For the video parts, see [Open video stack](https://gluur.github.io/docs/project/open-video/).

> [!WARNING]
> This `fip.bin` starts a NanoKVM PCIe since 2026-12-27, warm and after a power cut. A NanoKVM Cube or Lite is not tested yet. Test it only on a spare SD card, and keep your working card as the way back. Read the [test plan](notes/test-plan.md) first.

## Do you need this?

**To run a newer kernel, probably not.** As far as the source shows, the `fip.bin` already on your card can start one. See [Is a newer fip.bin needed?](notes/boot-chain.md#is-a-newer-fipbin-needed).

This build is useful if you want to:

- build the boot files yourself, and get the same bytes each time
- remove the code that writes the chip's fuses, which can never be undone
- check or compare existing `fip.bin` files

## About the boot chain

The SG2002 starts in stages. Each stage loads the next one:

| Stage | What it does | Where it is |
|---|---|---|
| Boot ROM | Loads the first stage from the SD card | In the chip; closed and fixed |
| First stage (FSBL) | Sets up the clocks and memory, then loads the next two | `fip.bin` |
| OpenSBI | Provides low-level services to the kernel | `fip.bin` |
| U-Boot | Loads the kernel from `boot.sd` | `fip.bin` |
| Linux | Runs the system | `boot.sd`, not built here |

## Building fip.bin

### Before starting

You need:

- Debian 13 on x86-64
- `gcc`, `make`, `git`, `curl`, `python3`, `patch` and `xz-utils`
- about 1 GB of free disk space
- an internet connection

The scripts download other build tools and the compiler into your build directory. They do not install anything on your system.

### Steps

1. Clone this repository and go to its directory:

   ```bash
   git clone https://github.com/gluur/boot-sg2002
   cd boot-sg2002
   ```

2. Set `WORK` to a build directory:

   ```bash
   export WORK="$HOME/boot-sg2002-work"
   ```

3. Download the source and the tools:

   ```bash
   scripts/fetch.sh scpcom
   scripts/tools.sh
   ```

4. Build `fip.bin`:

   ```bash
   scripts/build.sh gluur
   ```

   The build also checks the format of the file, and stops with an error if it finds code that writes fuses.

5. Compare the checksum:

   ```bash
   sha256sum "$WORK/out/gluur/fip.bin"
   ```

   The first part of the output must be:

   ```text
   0ffbc01adcd4e40f0f37312d5a20bd3f407280b1ff12eb41614112e0621f9226
   ```

To try the file on a board, follow the [test plan](notes/test-plan.md).

## Checking an existing fip.bin

`fipinfo.py` needs only Python 3. It lists the stages in a file, and checks the header, offsets and checksums:

```bash
python3 scripts/fipinfo.py fip.bin
```

Each check that passes starts with `ok`.

## Building the comparison variants

You can also build the source of others to compare with ours.

> [!CAUTION]
> Never put the `scpcom` or `sipeed` variant on a card. Both can write fuses, and a wrong fuse can make the chip refuse unsigned SD cards for good.

| Variant | Source | Commands |
|---|---|---|
| `scpcom` | scpcom's source without our patches | `scripts/fetch.sh scpcom`<br>`scripts/build.sh scpcom` |
| `sipeed` | Sipeed's source without our patches | `scripts/fetch.sh sipeed`<br>`scripts/build.sh sipeed` |
| `mainline` | Mainline U-Boot and OpenSBI behind our first stage | `scripts/fetch.sh mainline`<br>`scripts/build-mainline.sh` |

Run `scripts/tools.sh` before any of them. The `mainline` variant also needs a finished `gluur` build, and it is not meant for use: it does not start the kernel in `boot.sd` by itself.

## Known limits

- No board has started with this `fip.bin` yet.
- Boards with the newer memory chips that Sipeed added in November 2026 may not start with it.
- We found no public description of the boot console pins on the Cube, Lite or PCIe.

## Further reading

- [The boot chain](notes/boot-chain.md): sources, licences, differences between the versions, and what the boot stage decides
- [Test plan](notes/test-plan.md): testing on a spare card, finding faults, and the way back
- [`sources.conf`](sources.conf): the exact source commits

## Licence

Our own files are under the [BSD 3-Clause licence](LICENSE). This covers everything outside `patches/`.

The patches follow the files that they change:

| Patch | Licence |
|---|---|
| [U-Boot: no fuse commands](patches/0002-u-boot-no-fuse-commands.patch) | GPL-2.0+ |
| [First stage: never write fuses](patches/0001-fsbl-never-write-fuses.patch) | BSD-3-Clause for our changes, `bl2_opt.c` and `platform.h`; unclear for the rest |

For the first-stage patch, `efuse.h` says "All rights reserved" (Cvitek), and `bl2_main.c` and `security.c` name no licence. We can grant no rights to the original lines from those three files.

The source that the scripts download keeps its own licences, and so does any `fip.bin` built from it.
