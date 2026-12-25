#!/bin/bash
# SPDX-License-Identifier: BSD-3-Clause
# Unpack host tools and the cross toolchain into $WORK without installing
# anything on the host. For Debian 13 on x86_64.
set -euo pipefail
here=$(cd "$(dirname "$0")/.." && pwd)
: "${WORK:?set WORK to the build directory}"
base=https://github.com/scpcom/riscv-gnu-toolchain/releases/download/riscv64-gcc-thead_20230307-10.2.0-x86_64

if [ ! -x "$WORK/tools/usr/bin/bison" ]; then
	mkdir -p "$WORK/debs" "$WORK/tools"
	(cd "$WORK/debs" && apt-get download m4 bison flex bc cmake cmake-data ninja-build \
		libarchive13t64 libjsoncpp26 librhash1 libuv1t64 >/dev/null)
	for d in "$WORK"/debs/*.deb; do dpkg-deb -x "$d" "$WORK/tools"; done
	rm -rf "$WORK/tools/usr/share/doc" "$WORK/debs"
fi
mkdir -p "$WORK/tc"
while read -r sum f; do
	dir=$WORK/tc/${f%%-gcc-thead*}-x86_64
	[ ! -d "$dir" ] || continue
	curl -fsSL -o "$WORK/tc/$f" "$base/$f"
	echo "$sum  $WORK/tc/$f" | sha256sum -c -
	# only the C compiler and binutils for rv64 are needed
	tar xzf "$WORK/tc/$f" -C "$WORK/tc" --wildcards \
		--exclude='*/cc1plus' --exclude='*lto-dump*' --exclude='*/lto1' \
		--exclude='*gdb*' --exclude='*-g++*' --exclude='*-c++' --exclude='*/plugin' \
		--exclude='*/share' --exclude='*libstdc++*' --exclude='*libsupc++*' \
		--exclude='*/rv32*' --exclude='*/lib32*' --exclude='*/include/c++' --exclude='*qemu*'
	rm "$WORK/tc/$f"
done < "$here/toolchain.sha256"
# save space: strip the host programs, drop C libraries we do not link with
find "$WORK/tc" -type f -size +200k \( -path '*/bin/*' -o -path '*/libexec/*' \) -exec strip {} + 2>/dev/null || true
rm -rf "$WORK"/tc/riscv64-linux-musl-x86_64/sysroot/usr/lib64v* "$WORK"/tc/riscv64-linux-musl-x86_64/sysroot/usr/lib64xthead
# The first-stage loader is built with the glibc compiler in the vendor setup.
# It links no C library (-ffreestanding -nostdinc), so the same compiler
# release in its musl build does the job; this saves a 528 MB download.
b=$WORK/tc/riscv64-linux-x86_64/bin
mkdir -p "$b"
for t in "$WORK"/tc/riscv64-linux-musl-x86_64/bin/riscv64-unknown-linux-musl-*; do
	n=$b/riscv64-unknown-linux-gnu-${t##*-musl-}
	printf '#!/bin/sh\nexec %s "$@"\n' "$t" > "$n"; chmod +x "$n"
done
