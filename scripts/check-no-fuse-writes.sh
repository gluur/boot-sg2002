#!/bin/bash
# SPDX-License-Identifier: BSD-3-Clause
# Fail if the built loader still has a path that can write fuses.
# Usage: check-no-fuse-writes.sh OUTDIR   (needs $WORK/tc)
set -euo pipefail
: "${WORK:?}"
out=$1
nm=$WORK/tc/riscv64-linux-musl-x86_64/bin/riscv64-unknown-linux-musl-nm
od=$WORK/tc/riscv64-linux-musl-x86_64/bin/riscv64-unknown-linux-musl-objdump
bad=0
for e in bl2 u-boot fw_dynamic; do
	f=$out/elf/$e.elf
	[ -s "$f" ] || { echo "missing $f"; exit 1; }
	n=$("$nm" "$f" | wc -l)
	[ "$n" -gt 50 ] || { echo "$e: only $n symbols, cannot check"; exit 1; }
	if "$nm" "$f" | grep -iE 'efuse_(program|prog|write|power_on)|do_efusew|lock_efuse'; then
		echo "$e: FUSE WRITE CODE PRESENT"; bad=1
	else
		echo "$e: $n symbols, no fuse write functions"
	fi
	# The fuse controller's own registers are 0x03050000-0x030500ff. Reads go
	# to the copy at 0x03050100 and up. lui 0x3050 gives the page address;
	# list every use so a person can look at them.
	uses=$("$od" -d "$f" | grep -cE 'lui[[:space:]]+[a-z0-9]+,0x3050$' || true)
	echo "$e: $uses instructions form the fuse page address"
done
exit $bad
