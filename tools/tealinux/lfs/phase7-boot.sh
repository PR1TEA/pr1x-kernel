#!/bin/sh
# SPDX-License-Identifier: GPL-2.0
#
# Boot the TeaLinux GNU system in QEMU/KVM.

set -eu
cd "$(CDPATH= cd -- "$(dirname -- "$0")/../../.." && pwd)"

exec qemu-system-x86_64 \
	-enable-kvm -cpu host -m 2048 -smp 2 \
	-kernel lfs-build/kernel/arch/x86/boot/bzImage \
	-drive file=lfs-build/tealinux-gnu-rootfs.ext4,if=virtio,format=raw \
	-netdev user,id=net0 -device virtio-net-pci,netdev=net0 \
	-virtfs local,path="$PWD",mount_tag=host0,security_model=none \
	-append 'root=/dev/vda rw console=ttyS0,115200' \
	-nographic -no-reboot "$@"
