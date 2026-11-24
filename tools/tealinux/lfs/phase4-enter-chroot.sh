#!/bin/sh
# SPDX-License-Identifier: GPL-2.0
#
# LFS 13.1-systemd, Chapter 7: enter the chroot, create the basic
# filesystem layout, and build the remaining temporary tools.
#
# Run inside the builder container:
#
#   podman run --rm --privileged --security-opt label=disable \
#       -v "$PWD/lfs-build:/work:Z" \
#       -v "$PWD/tools/tealinux/lfs:/opt/tealinux/lfs:ro,Z" \
#       tealinux-lfs-builder:13.1 \
#       /bin/bash -lc '. /opt/tealinux/lfs/env.sh; /opt/tealinux/lfs/phase4-enter-chroot.sh'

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

if [ -f "$WORK/.phase4-done" ]; then
	say "Phase 4 already marked complete"
	exit 0
fi

say "Setting root ownership under $LFS"
chown -R root:root "$LFS/usr" "$LFS/var" "$LFS/etc" "$LFS/tools"
chown -R root:root "$LFS/lib64"

# Keep a cheap hardlink backup of the temporary toolchain before the
# chroot cleanup removes /tools.
if [ ! -d "$WORK/tools-backup" ]; then
	if ! cp -al "$LFS/tools" "$WORK/tools-backup" 2>/dev/null; then
		cp -a "$LFS/tools" "$WORK/tools-backup"
	fi
fi

say "Mounting virtual kernel filesystems"
mkdir -p "$LFS"/{dev,proc,sys,run,sources,build}
mkdir -p "$LFS/dev/pts" "$LFS/dev/shm"

# A directory bind of /dev exposes device nodes as regular files in this
# rootless namespace.  Bind the individual nodes instead: a bind onto a
# regular placeholder file preserves the character device.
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

mkdir -p "$WORK/phase4"
mount --bind "$SRC" "$LFS/sources"
mount --bind "$WORK/phase4" "$LFS/build"

cleanup() {
	set +e
	for m in "$LFS/dev/shm" "$LFS/dev/pts" "$LFS/build" "$LFS/sources" \
		"$LFS/run" "$LFS/sys" "$LFS/proc" \
		"$LFS/dev/null" "$LFS/dev/zero" "$LFS/dev/full" \
		"$LFS/dev/random" "$LFS/dev/urandom" "$LFS/dev/tty"; do
		mountpoint -q "$m" && umount "$m"
	done
	rmdir "$LFS/sources" "$LFS/build" 2>/dev/null || true
}
trap cleanup EXIT INT TERM

say "Copying the chroot script and entering the chroot"
cp /opt/tealinux/lfs/phase4-inner.sh "$LFS/tmp/phase4-inner.sh"
chmod 755 "$LFS/tmp/phase4-inner.sh"

chroot "$LFS" /usr/bin/env -i \
	HOME=/root \
	TERM=xterm \
	PATH=/usr/bin:/usr/sbin \
	MAKEFLAGS="-j$JOBS" \
	JOBS="$JOBS" \
	CONFIG_SITE=/usr/share/config.site \
	LC_ALL=POSIX \
	/bin/bash /tmp/phase4-inner.sh

for f in "$WORK/phase4/logs"/*; do
	if [ -f "$f" ]; then
		cp -a "$f" "$LOGS/phase4-$(basename "$f")"
	fi
done
rm -f "$LFS/tmp/phase4-inner.sh"

: >"$WORK/.phase4-done"
say "Phase 4 complete"
