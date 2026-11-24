#!/bin/sh
# SPDX-License-Identifier: GPL-2.0
#
# LFS 13.1-systemd, Chapter 8: build the final system.
#
# Run inside the builder container:
#
#   podman run --rm --privileged --security-opt label=disable \
#       -v "$PWD/lfs-build:/work:Z" \
#       -v "$PWD/tools/tealinux/lfs:/opt/tealinux/lfs:ro,Z" \
#       tealinux-lfs-builder:13.1 \
#       /bin/bash -lc '. /opt/tealinux/lfs/env.sh; /opt/tealinux/lfs/phase5-enter-chroot.sh'

set -eu
export LC_ALL=POSIX
umask 022

if [ -z "${LFS:-}" ]; then
	. /opt/tealinux/lfs/env.sh
fi

export PATH="$LFS/tools/bin:$PATH"
JOBS=${JOBS:-$(nproc)}
export MAKEFLAGS="-j$JOBS"

SRC=$LFS_SOURCES
WORK=$LFS_WORK
LOGS=$LFS_LOGS
mkdir -p "$WORK" "$LOGS"

say() { printf '\n==> %s\n' "$*"; }

if [ -f "$WORK/.phase5-done" ]; then
	say "Phase 5 already marked complete"
	exit 0
fi

say "Preparing writable source/build staging under $WORK/phase5"
rm -rf "$WORK/phase5/sources"
mkdir -p "$WORK/phase5/sources" "$WORK/phase5/cmds" "$WORK/phase5/logs"
if ! cp -al "$SRC"/. "$WORK/phase5/sources"/ 2>/dev/null; then
	cp -a "$SRC"/. "$WORK/phase5/sources"/
fi
cp -a /opt/tealinux/lfs/phase5/cmds/. "$WORK/phase5/cmds/"
cp -a /opt/tealinux/lfs/phase5/packages.txt "$WORK/phase5/packages.txt"

say "Mounting virtual kernel filesystems"
mkdir -p "$LFS"/{dev,proc,sys,run,sources,build}
mkdir -p "$LFS/dev/pts" "$LFS/dev/shm"

# Rootless namespaces expose a directory bind of /dev as regular files.
for dev in null zero full random urandom tty; do
	: >"$LFS/dev/$dev"
	mount --bind "/dev/$dev" "$LFS/dev/$dev"
done
ln -sfn tty "$LFS/dev/console"
ln -sfn pts/ptmx "$LFS/dev/ptmx"
ln -sfn /proc/self/fd "$LFS/dev/fd"
ln -sfn /proc/self/fd/0 "$LFS/dev/stdin"
ln -sfn /proc/self/fd/1 "$LFS/dev/stdout"
ln -sfn /proc/self/fd/2 "$LFS/dev/stderr"

mount -t devpts devpts -o gid=5,mode=0620 "$LFS/dev/pts" ||
	mount --bind /dev/pts "$LFS/dev/pts"
mount -t proc proc "$LFS/proc"
mount -t sysfs sysfs "$LFS/sys" || mount --bind /sys "$LFS/sys"
mount -t tmpfs tmpfs "$LFS/run"
mount -t tmpfs -o nosuid,nodev tmpfs "$LFS/dev/shm" ||
	mount --bind /dev/shm "$LFS/dev/shm"

mount --bind "$WORK/phase5/sources" "$LFS/sources"
mount --bind "$WORK/phase5" "$LFS/build"

cleanup() {
	set +e
	for m in "$LFS/dev/shm" "$LFS/dev/pts" "$LFS/build" "$LFS/sources" \
		"$LFS/run" "$LFS/sys" "$LFS/proc" \
		"$LFS/dev/null" "$LFS/dev/zero" "$LFS/dev/full" \
		"$LFS/dev/random" "$LFS/dev/urandom" "$LFS/dev/tty"; do
		mountpoint -q "$m" && umount "$m"
	done
	rm -f "$LFS/dev/null" "$LFS/dev/zero" "$LFS/dev/full" \
		"$LFS/dev/random" "$LFS/dev/urandom" "$LFS/dev/tty" \
		"$LFS/dev/console" "$LFS/dev/ptmx" "$LFS/dev/fd" \
		"$LFS/dev/stdin" "$LFS/dev/stdout" "$LFS/dev/stderr"
	rmdir "$LFS/sources" "$LFS/build" 2>/dev/null || true
}
trap cleanup EXIT INT TERM

say "Entering the chroot for the final system build"
cp /opt/tealinux/lfs/phase5-inner.sh "$LFS/tmp/phase5-inner.sh"
chmod 755 "$LFS/tmp/phase5-inner.sh"

chroot "$LFS" /usr/bin/env -i \
	HOME=/root \
	TERM=xterm \
	PATH=/usr/bin:/usr/sbin \
	MAKEFLAGS="-j$JOBS" \
	JOBS="$JOBS" \
	CONFIG_SITE=/usr/share/config.site \
	LC_ALL=POSIX \
	/bin/bash /tmp/phase5-inner.sh

for f in "$WORK/phase5/logs"/*.log; do
	if [ -f "$f" ]; then
		cp -a "$f" "$LOGS/phase5-$(basename "$f")"
	fi
done
rm -f "$LFS/tmp/phase5-inner.sh"

: >"$WORK/.phase5-done"
say "Phase 5 complete"
