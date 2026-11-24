#!/bin/sh
# SPDX-License-Identifier: GPL-2.0
#
# Environment for the TeaLinux LFS 13.1-systemd build.
#
# On the host, source this from the repository root:
#
#     . tools/tealinux/lfs/env.sh
#
# Inside the builder container the lfs-build/ directory is mounted at
# /work, so the same file detects that layout automatically.

REPO_ROOT=${REPO_ROOT:-$(pwd)}

if [ -z "${LFS_BUILD:-}" ]; then
	if [ -d /work/rootfs ]; then
		LFS_BUILD=/work
	else
		LFS_BUILD=$REPO_ROOT/lfs-build
	fi
fi

export LFS_BUILD
export LFS="${LFS:-$LFS_BUILD/rootfs}"
export LFS_TGT="${LFS_TGT:-x86_64-tealinux-linux-gnu}"
export LFS_SOURCES="${LFS_SOURCES:-$LFS_BUILD/sources}"
export LFS_WORK="${LFS_WORK:-$LFS_BUILD/work}"
export LFS_LOGS="${LFS_LOGS:-$LFS_BUILD/logs}"

export LC_ALL=POSIX
export CONFIG_SITE="${CONFIG_SITE:-$LFS/usr/share/config.site}"
export MAKEFLAGS="${MAKEFLAGS:--j$(nproc)}"
export PATH="$LFS/tools/bin:$PATH"
