#!/bin/sh
# SPDX-License-Identifier: GPL-2.0
#
# Create the bootable ext4 root filesystem from the configured LFS rootfs.
# The image is created inside the builder container so that ownership and
# setuid bits match the container's UID 0.

set -eu
cd "$(CDPATH= cd -- "$(dirname -- "$0")/../../.." && pwd)"

podman run --rm -v "$PWD/lfs-build:/work:Z" tealinux-lfs-builder:13.1 /bin/bash -c '
set -e
truncate -s 8G /work/tealinux-gnu-rootfs.ext4
mkfs.ext4 -q -F -L tealinux \
	-E root_owner=0:0 \
	-d /work/rootfs /work/tealinux-gnu-rootfs.ext4
e2fsck -fn /work/tealinux-gnu-rootfs.ext4
'

qemu-img info lfs-build/tealinux-gnu-rootfs.ext4 | head -5
ls -lh lfs-build/tealinux-gnu-rootfs.ext4
