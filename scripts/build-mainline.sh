#!/bin/bash
# SPDX-License-Identifier: BSD-3-Clause
# Paper exercise: mainline U-Boot and mainline OpenSBI behind our own
# first-stage loader (mainline has none for this chip).
# Needs a finished "build.sh gluur" for bl2 and the packing tools.
# Usage: WORK=dir scripts/build-mainline.sh
set -euo pipefail
here=$(cd "$(dirname "$0")/.." && pwd)
: "${WORK:?set WORK to the build directory}"
export SOURCE_DATE_EPOCH=1796410910 TZ=UTC LC_ALL=C KBUILD_BUILD_USER=gluur KBUILD_BUILD_HOST=build
export PATH=$WORK/tc/riscv64-linux-musl-x86_64/bin:$WORK/tools/usr/bin:/usr/sbin:/usr/bin:/bin
export LD_LIBRARY_PATH=$WORK/tools/usr/lib/x86_64-linux-gnu:$WORK/ssl/usr/lib/x86_64-linux-gnu
export BISON_PKGDATADIR=$WORK/tools/usr/share/bison M4=$WORK/tools/usr/bin/m4
export CROSS_COMPILE=riscv64-unknown-linux-musl-
out=$WORK/out/mainline; m=$WORK/top-mainline
fip=$WORK/out/gluur/fip.bin
[ -s "$fip" ] || { echo "run build.sh gluur first" >&2; exit 1; }
rm -rf "$m"; mkdir -p "$out" "$m/u-boot" "$m/opensbi" "$m/fsbl"
rev() { awk -v n="$1" '$1 == n {print $3}' "$here/sources.conf"; }
tar xf "$WORK/src/mainline.u-boot-$(rev mainline.u-boot).tar.xz" -C "$m/u-boot"
tar xf "$WORK/src/mainline.opensbi-$(rev mainline.opensbi).tar.xz" -C "$m/opensbi"
tar xf "$WORK/src/scpcom.fsbl-$(rev scpcom.fsbl).tar.xz" -C "$m/fsbl"
make -s -C "$m/u-boot" sipeed_licheerv_nano_defconfig
# The host tools want OpenSSL headers; take them from the Debian package
# without installing it.
if [ ! -f "$WORK/ssl/ok" ]; then
	mkdir -p "$WORK/ssl/deb"
	(cd "$WORK/ssl/deb" && apt-get download libssl-dev libssl3t64 >/dev/null)
	for d in "$WORK"/ssl/deb/*.deb; do dpkg-deb -x "$d" "$WORK/ssl"; done
	rm -rf "$WORK/ssl/deb" "$WORK"/ssl/usr/lib/x86_64-linux-gnu/*.a
	touch "$WORK/ssl/ok"
fi
ssl=(HOSTCFLAGS="-I$WORK/ssl/usr/include -I$WORK/ssl/usr/include/x86_64-linux-gnu"
     HOSTLDFLAGS="-L$WORK/ssl/usr/lib/x86_64-linux-gnu")
(cd "$m/u-boot" && scripts/config -d TOOLS_MKEFICAPSULE)
make -s -C "$m/u-boot" olddefconfig
make -s -C "$m/u-boot" -j"$(nproc)" "${ssl[@]}" u-boot.bin
# OpenSBI 1.9 needs an assembler that knows the ratified vector extension; the
# GCC 10 toolchain does not. Unpack Debian's cross compiler for this stage.
if [ ! -f "$WORK/gccdeb/ok" ]; then
	mkdir -p "$WORK/gccdeb/deb"
	(cd "$WORK/gccdeb/deb" && apt-get download $(apt-cache depends --recurse \
		--no-recommends --no-suggests --no-conflicts --no-breaks \
		--no-replaces --no-enhances gcc-riscv64-linux-gnu |
		grep -E '^[a-z].*(riscv64|cross)|^lib(isl|mpc|mpfr|jansson|gmp)[0-9]' |
		grep -v ':' | sort -u) >/dev/null)
	for d in "$WORK"/gccdeb/deb/*.deb; do dpkg-deb -x "$d" "$WORK/gccdeb"; done
	rm -rf "$WORK/gccdeb/deb"
	touch "$WORK/gccdeb/ok"
fi
PATH=$WORK/gccdeb/usr/bin:$PATH CROSS_COMPILE=riscv64-linux-gnu- \
LD_LIBRARY_PATH=$LD_LIBRARY_PATH:$WORK/gccdeb/usr/lib/x86_64-linux-gnu \
make -s -C "$m/opensbi" -j"$(nproc)" PLATFORM=generic FW_FDT_PATH="$m/u-boot/dts/dt.dtb"
# Take our signed-off fip.bin and swap the last two stages.
python3 -I - "$m" "$fip" "$out/fip.bin" <<'P'
import importlib.util, sys
from types import SimpleNamespace
m, old, new = sys.argv[1:]
sp = importlib.util.spec_from_file_location("fiptool", m + "/fsbl/plat/cv181x/fiptool.py")
t = importlib.util.module_from_spec(sp); sp.loader.exec_module(t)
f = t.FIP(); f.read_fip(old)
u = open(m + "/u-boot/u-boot.bin", "rb").read()
# U-Boot needs the 32-byte loader header in front: jump over it, magic, run
# address. Mainline has no such header, so the run address moves 32 bytes down.
hdr = b"\x6f\x00\x00\x02" + b"BL33" + bytes(8) + (0x80200000 - 32).to_bytes(8, "little") + bytes(8)
open(m + "/u-boot-hdr.bin", "wb").write(hdr + u)
f.add_monitor(SimpleNamespace(MONITOR=m + "/opensbi/build/platform/generic/firmware/fw_dynamic.bin"))
f.add_loader_2nd(SimpleNamespace(LOADER_2ND=m + "/u-boot-hdr.bin", compress="lzma"))
open(new, "wb").write(f.make(SimpleNamespace(MONITOR_RUNADDR=0x80000000, BLCP_2ND_RUNADDR=0)))
P
cp "$m/u-boot/.config" "$out/u-boot.config"
cp "$m/u-boot/dts/dt.dtb" "$out/u-boot.dtb"
grep -E 'TEXT_BASE' "$out/u-boot.config" | head -3
python3 -I "$here/scripts/fipinfo.py" "$out/fip.bin" | tee "$out/fipinfo.txt"
[ -n "${KEEP_TOP:-}" ] || rm -rf "$m"
