#!/bin/bash
# SPDX-License-Identifier: BSD-3-Clause
# Build fip.bin. Usage: WORK=dir scripts/build.sh VARIANT [OUTDIR]
#
#   gluur         scpcom sources, our patches, no second-core firmware
#   scpcom        scpcom sources as they are, with FreeRTOS on the second core
#   sipeed        Sipeed sources as they are, no second-core firmware (their setting)
#
# scpcom and sipeed are for comparison only: their first-stage loader can
# write fuses. Do not put them on a card.
set -euo pipefail
here=$(cd "$(dirname "$0")/.." && pwd)
: "${WORK:?set WORK to the build directory}"
variant=${1:?variant}
out=${2:-$WORK/out/$variant}
board=sg2002_licheervnano_sd
# fixed date: commit date of LicheeSG-Nano-Build 8c12fc9b1a6f
export SOURCE_DATE_EPOCH=1796410910 TZ=UTC LC_ALL=C
export KBUILD_BUILD_USER=gluur KBUILD_BUILD_HOST=build

case "$variant" in
gluur|scpcom) tree=scpcom ;;
sipeed) tree=sipeed ;;
*) echo "unknown variant $variant" >&2; exit 2 ;;
esac

# A fixed path inside the build tree: some __FILE__ strings end up in the image.
top=$WORK/top
rm -rf "$top"; mkdir -p "$top" "$out"
# unpack NAME DIR: also sets rev to the pinned commit
unpack() {
	rev=$(awk -v n="$1" '$1 == n {print $3}' "$here/sources.conf")
	mkdir -p "$2"; tar xf "$WORK/src/$1-$rev.tar.xz" -C "$2"
}
if [ $tree = scpcom ]; then
	for m in build opensbi u-boot-2021.10 freertos; do unpack "scpcom.$m" "$top/$m"; done
	unpack scpcom.freertos-source "$top/freertos/Source"
	unpack scpcom.fsbl "$top/fsbl"
else
	unpack sipeed "$top"
fi
fsblrev=${rev:0:7}
mkdir -p "$top/host-tools" "$top/ramdisk"
ln -s "$WORK/tc" "$top/host-tools/gcc"

if [ "$variant" = gluur ]; then
	for p in "$here"/patches/*.patch; do patch -d "$top" -p1 --no-backup-if-mismatch <"$p"; done
	sed -i 's/^CONFIG_ENABLE_FREERTOS=y/# CONFIG_ENABLE_FREERTOS is not set/' \
		"$top/build/boards/sg200x/$board/${board}_defconfig"
	fsblrev=$fsblrev-gluur
fi
# Same video memory as the image on the cards: 75 MB for video. (scpcom's own
# NanoKVM script also sets 75 MB, but a smaller boot logo buffer.)
sed -i 's/ION_SIZE = .* \* SIZE_1M$/ION_SIZE = 75 * SIZE_1M/' "$top/build/boards/sg200x/$board/memmap.py"
grep -q '    ION_SIZE = 75 \* SIZE_1M' "$top/build/boards/sg200x/$board/memmap.py"

# Reproducible: no wall clock and no dependence on a surrounding git tree.
sed -i "s|\$(shell date -Is)|$(date -u -d @$SOURCE_DATE_EPOCH +%Y-%m-%dT%H:%M:%SZ)|" \
	"$top/fsbl/make_helpers/build_macros.mk"
sed -i "s|^BUILD_STRING := g\$(shell git.*|BUILD_STRING := g$fsblrev|; /^BUILD_STRING := \${BUILD_STRING}/d" \
	"$top/fsbl/Makefile"

export PATH=$WORK/tools/usr/bin:/usr/sbin:/usr/bin:/bin
export LD_LIBRARY_PATH=$WORK/tools/usr/lib/x86_64-linux-gnu
export BISON_PKGDATADIR=$WORK/tools/usr/share/bison M4=$WORK/tools/usr/bin/m4
cd "$top"
set +eu
# shellcheck disable=SC1091
source build/cvisetup.sh >/dev/null
defconfig $board || exit 1
build_uboot || exit 1
set -eu
fip=$top/install/soc_$board/fip.bin
cp "$fip" "$out/fip.bin"
cp "$top/u-boot-2021.10/build/$board/.config" "$out/u-boot.config"
cp "$top/build/output/$board/cvi_board_memmap.h" "$out/"
cp "$top/build/.config" "$out/board.config"
mkdir -p "$out/elf"
cp "$top/fsbl/build/$board/bl2/bl2.elf" "$out/elf/" 2>/dev/null || find "$top/fsbl/build" -name 'bl2.elf' -exec cp {} "$out/elf/" \;
cp "$top/u-boot-2021.10/build/$board/u-boot" "$out/elf/u-boot.elf"
cp "$top/opensbi/build/platform/generic/firmware/fw_dynamic.elf" "$out/elf/"
cp "$top/u-boot-2021.10/build/$board/tools/mkimage" "$out/"
python3 -I "$here/scripts/fipinfo.py" "$out/fip.bin" | tee "$out/fipinfo.txt"
if [ "$variant" = gluur ]; then "$here/scripts/check-no-fuse-writes.sh" "$out"; fi
(cd "$out" && sha256sum fip.bin u-boot.config cvi_board_memmap.h board.config > SHA256SUMS)
[ -n "${KEEP_TOP:-}" ] || rm -rf "$top"
