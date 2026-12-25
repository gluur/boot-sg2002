#!/bin/bash
# SPDX-License-Identifier: BSD-3-Clause
# Fetch the pinned sources of one tree into $WORK/src. Usage: fetch.sh scpcom|sipeed|mainline
set -euo pipefail
here=$(cd "$(dirname "$0")/.." && pwd)
: "${WORK:?set WORK to the build directory}"
tree=${1:?scpcom, sipeed or mainline}
mkdir -p "$WORK/src"

# get DIR URL COMMIT [sparse patterns...]: git itself verifies the content
# against the commit id, so no separate checksum is needed. The checked-out
# files are then kept as one compressed archive to save space.
get() {
	local dir=$1 url=$2 rev=$3 arc=$1-$3.tar.xz; shift 3
	if [ -s "$arc" ]; then echo "have $arc"; return; fi
	[ -d "$dir/.git" ] || git init -q "$dir"
	if [ "$(git -C "$dir" rev-parse -q --verify HEAD 2>/dev/null)" != "$rev" ]; then
		git -C "$dir" remote add origin "$url" 2>/dev/null || true
		git -C "$dir" config remote.origin.promisor true
		git -C "$dir" config remote.origin.partialclonefilter blob:none
		[ $# -eq 0 ] || git -C "$dir" sparse-checkout set --no-cone "$@"
		git -C "$dir" fetch -q --depth 1 --filter=blob:none origin "$rev"
		git -C "$dir" checkout -q --detach "$rev"
	fi
	[ "$(git -C "$dir" rev-parse HEAD)" = "$rev" ]
	[ -z "$(git -C "$dir" status --porcelain)" ]
	tar cf - --sort=name -C "$dir" --exclude=.git . | xz -T4 -1 > "$arc.tmp"
	mv "$arc.tmp" "$arc"
	rm -rf "$dir"
	echo "fetched $arc"
}

while read -r name url rev; do
	case "$name" in
	''|'#'*) ;;
	scpcom.*) [ "$tree" = scpcom ] || continue
		case "$name" in
		*.freertos) get "$WORK/src/$name" "$url" "$rev" '/*' '!/Demo/' '!/Test/' ;;
		*.build) get "$WORK/src/$name" "$url" "$rev" '/*' '!/tools/cv18*' ;;
		*.u-boot*) get "$WORK/src/$name" "$url" "$rev" '/*' '!/doc/' '!/test/py/' ;;
		*) get "$WORK/src/$name" "$url" "$rev" ;;
		esac ;;
	mainline.*) [ "$tree" = mainline ] || continue
		case "$name" in
		*.u-boot) get "$WORK/src/$name" "$url" "$rev" '/*' '!/doc/' '!/test/py/' \
			'!/arch/*/dts/' '!/arch/*/mach-*/*.c' '/arch/riscv/dts/' \
			'!/dts/upstream/src/*/' '/dts/upstream/src/riscv/' ;;
		*) get "$WORK/src/$name" "$url" "$rev" ;;
		esac ;;
	sipeed) [ "$tree" = sipeed ] || continue
		get "$WORK/src/sipeed" "$url" "$rev" /build/ /fsbl/ /opensbi/ /u-boot-2021.10/ /middleware/v2/component/panel/ \
			'!/build/tools/cv18*' '!/u-boot-2021.10/doc/' '!/u-boot-2021.10/test/py/' ;;
	esac
done < "$here/sources.conf"
