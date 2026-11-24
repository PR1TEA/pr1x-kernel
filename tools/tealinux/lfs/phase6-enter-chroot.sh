#!/bin/sh
# SPDX-License-Identifier: GPL-2.0
#
# LFS 13.1-systemd, Chapter 9: enter the chroot and apply configuration.
#
#   podman run --rm --privileged --security-opt label=disable \
#       -v "$PWD/lfs-build:/work:Z" \
#       -v "$PWD/tools/tealinux/lfs:/opt/tealinux/lfs:ro,Z" \
#       tealinux-lfs-builder:13.1 \
#       /bin/bash -lc '. /opt/tealinux/lfs/env.sh; /opt/tealinux/lfs/phase6-enter-chroot.sh'

set -eu
export LC_ALL=POSIX
umask 022

if [ -z "${LFS:-}" ]; then
	. /opt/tealinux/lfs/env.sh
fi

WORK=$LFS_WORK
LOGS=$LFS_LOGS
mkdir -p "$WORK" "$LOGS"

say() { printf '\n==> %s\n' "$*"; }

if [ -f "$WORK/.phase6-done" ]; then
	say "Phase 6 already marked complete"
	exit 0
fi

say "Mounting virtual kernel filesystems"
mkdir -p "$LFS"/{dev,proc,sys,run} "$LFS/dev/pts" "$LFS/dev/shm"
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

cleanup() {
	set +e
	for m in "$LFS/dev/shm" "$LFS/dev/pts" "$LFS/run" "$LFS/sys" \
		"$LFS/proc" "$LFS/dev/null" "$LFS/dev/zero" "$LFS/dev/full" \
		"$LFS/dev/random" "$LFS/dev/urandom" "$LFS/dev/tty"; do
		mountpoint -q "$m" && umount "$m"
	done
	rm -f "$LFS/dev/null" "$LFS/dev/zero" "$LFS/dev/full" \
		"$LFS/dev/random" "$LFS/dev/urandom" "$LFS/dev/tty" \
		"$LFS/dev/console" "$LFS/dev/ptmx" "$LFS/dev/fd" \
		"$LFS/dev/stdin" "$LFS/dev/stdout" "$LFS/dev/stderr"
}
trap cleanup EXIT INT TERM

say "Entering the chroot for configuration"
cp /opt/tealinux/lfs/phase6-configure.sh "$LFS/tmp/phase6-configure.sh"
chmod 755 "$LFS/tmp/phase6-configure.sh"

chroot "$LFS" /usr/bin/env -i \
	HOME=/root \
	TERM=xterm \
	PATH=/usr/bin:/usr/sbin \
	LC_ALL=POSIX \
	/bin/bash /tmp/phase6-configure.sh

rm -f "$LFS/tmp/phase6-configure.sh"
: >"$WORK/.phase6-done"
say "Phase 6 complete"
