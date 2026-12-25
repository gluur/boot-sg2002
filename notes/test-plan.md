# Test plan: spare SD card

Nothing here has been done yet.

## Rules

- Use a spare card. The working card is taken out and stays untouched: **it is
  the way back.** Power off, swap the cards, power on.
- Use the spare board, not one in service.
- Change one thing at a time.
- Never type `efusew`, `efusew_word` or `mw` at a U-Boot prompt.
- Never put the `scpcom` or `sipeed` comparison builds on a card.

## Before

1. Copy the working card to the spare one and boot it. This proves the spare card
   and gives a serial log to compare with.
2. Save that log. If the working card's `fip.bin` is not the one described in
   `boot-chain.md` (compare its SHA-256, `f3e2a0f0...0e7a`), stop before step B: the
   board may have a newer memory chip that our FSBL does not know.
3. Keep copies of `fip.bin` and `boot.sd` from the first partition.

## Step A: new kernel, old fip.bin

1. Check the new `boot.sd` against the table in `boot-chain.md`.
2. Replace only `boot.sd`. The kernel modules on the second partition must match.
3. For messages, add a `uEnv.txt` that sets `othbootargs=earlycon=sbi
   riscv.fwsz=0x80000 release loglevel=8`. Make it with
   `printf 'othbootargs=...\n\0' > uEnv.txt`.
4. Boot. Good: kernel version on the serial port, network up, 75 MB of video
   memory in the kernel log, then picture and a warm restart.

Way back: put the old `boot.sd` back, or swap cards.

## Step B: our fip.bin, known-good boot.sd

1. Run `fipinfo.py` on the file and compare its SHA-256 with the README.
2. Replace only `fip.bin`. Read it back from the card and compare again.
3. Boot from cold. Then: warm restart, 10 cold starts, a memory test under load,
   and the network and picture for an hour.

Way back: put the old `fip.bin` back, or swap cards.

## Step C: both together

Only after A and B each pass.

## If it does not start

| You see | Likely cause |
|---|---|
| Nothing on the serial port | wiring, or the ROM rejects `fip.bin`: file damaged, or not on the first FAT partition |
| `FSBL` lines, stops in the DDR part | memory setup; compare the DDR lines with the first log |
| Stops after the FSBL, before U-Boot | OpenSBI or U-Boot did not load |
| U-Boot runs, no `boot.sd` | file missing, or too large |
| U-Boot reports a bad configuration | wrong configuration name in `boot.sd` |
| `Starting kernel`, then silence | addresses, device tree, or log level 0; use `uEnv.txt` |
| Kernel cannot mount root | partition layout or `root=` |

Without a serial port: our U-Boot switches the LED on GPIOA14 early on. Seeing it
change means that the first stages work. On which boards it is visible is unknown.

## Serial console

115200 baud, 8N1, no flow control. 3.3 V levels are an assumption; measure first.
Connect ground, receive and transmit only, never a supply pin.

- Chip: UART0, transmit on GPIOA16, receive on GPIOA17.
- LicheeRV Nano, those two pins. The Cube and Lite are understood to
  build on this module; check it on the board.
- **Cube, Lite, PCIe:** the public pages we read name no pins for this console.
  The two serial ports that Sipeed documents for users are UART1 and UART2. They
  do not show boot messages. Find the UART0 pads before step B.

## Can this break a board for good?

Not through files on the card: another card starts it again. The exception is
fuses. Our build has no code that writes them, see `boot-chain.md`.
