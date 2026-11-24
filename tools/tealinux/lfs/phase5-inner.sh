#!/bin/bash
# SPDX-License-Identifier: GPL-2.0
#
# LFS 13.1-systemd, Chapter 8, executed inside the chroot.
# This file is copied to /tmp/phase5-inner.sh by phase5-enter-chroot.sh.

set -eu
export LC_ALL=POSIX
export CONFIG_SITE=/usr/share/config.site

JOBS=${JOBS:-$(nproc)}
export MAKEFLAGS="-j$JOBS"
BUILD=/build
LOGS=$BUILD/logs
mkdir -p "$LOGS"

say() { printf '\n==> %s\n' "$*"; }

if [ ! -f "$BUILD/packages.txt" ]; then
	echo "missing $BUILD/packages.txt" >&2
	exit 1
fi

# The temporary Python from Chapter 7 was built before zlib.  Meson
# imports gzip, which needs the zlib extension, so build that one module
# against the zlib just installed.
if ! python3 -c 'import zlib' >/dev/null 2>&1; then
	say "Building zlib extension for the temporary Python"
	rm -rf "/build/Python-3.14.7-zlib"
	tar --no-same-owner --no-same-permissions -xf /sources/Python-3.14.7.tar.xz -C /build
	mv /build/Python-3.14.7 /build/Python-3.14.7-zlib
	cd /build/Python-3.14.7-zlib
	suffix=$(python3-config --extension-suffix)
	gcc -shared -fPIC -I/usr/include/python3.14 -I/usr/include -IInclude/internal \
		Modules/zlibmodule.c -lz \
		-o "/usr/lib/python3.14/lib-dynload/zlib${suffix}"
	cd /
	python3 -c 'import zlib' || exit 1
fi

while IFS='|' read -r name tarball dir; do
	[ -n "$name" ] || continue
	case "$name" in \#*) continue ;; esac

	marker="$BUILD/.phase5-$name.done"
	if [ -f "$marker" ]; then
		echo "skip $name"
		continue
	fi

	say "$name"
	rm -rf "/sources/$dir"
	case "$tarball" in
	*.tar.bz2) bzip2 -dc "/sources/$tarball" | tar --no-same-owner --no-same-permissions -xf - -C /sources ;;
	*) tar --no-same-owner --no-same-permissions -xf "/sources/$tarball" -C /sources ;;
	esac
	cd "/sources/$dir"

	if ! bash -e "$BUILD/cmds/$name.sh" >>"$LOGS/$name.log" 2>&1; then
		echo "FAILED: $name" >&2
		tail -n 120 "$LOGS/$name.log" >&2
		exit 1
	fi
	: >"$marker"
done <"$BUILD/packages.txt"

say "Chapter 8 build complete"
test -x /usr/bin/gcc
test -x /usr/bin/bash
test -x /usr/bin/systemctl
test -x /usr/bin/mount
test -x /usr/bin/python3
test -f /usr/lib/systemd/systemd
echo "PHASE5_CHROOT_OK"
