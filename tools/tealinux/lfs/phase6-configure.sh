#!/bin/bash
# SPDX-License-Identifier: GPL-2.0
#
# LFS 13.1-systemd, Chapter 9: basic system configuration.
# This file is copied to /tmp/phase6-configure.sh by phase6-enter-chroot.sh.

set -eu
export LC_ALL=POSIX
export PATH=/usr/bin:/usr/sbin

say() { printf '\n==> %s\n' "$*"; }

say "Writing /etc/fstab"
cat >/etc/fstab <<'EOF'
# Begin /etc/fstab

# file system  mount-point  type   options          dump  fsck
/dev/vda       /            ext4   defaults         1     1

# End /etc/fstab
EOF

say "Configuring host identity"
echo "tealinux" >/etc/hostname
cat >/etc/hosts <<'EOF'
# Begin /etc/hosts

127.0.0.1   localhost
127.0.1.1   tealinux.localdomain tealinux
::1         localhost ip6-localhost ip6-loopback
ff02::1     ip6-allnodes
ff02::2     ip6-allrouters

# End /etc/hosts
EOF

say "Configuring DHCP networking"
mkdir -p /etc/systemd/network
cat >/etc/systemd/network/10-eth-dhcp.network <<'EOF'
[Match]
Name=en* eth*

[Network]
DHCP=ipv4

[DHCPv4]
UseDomains=true
EOF

cat >/etc/resolv.conf <<'EOF'
# QEMU user-mode networking DNS
nameserver 10.0.2.3
EOF

say "Configuring locale and timezone"
cat >/etc/locale.conf <<'EOF'
LANG=en_US.UTF-8
EOF
cat >/etc/profile <<'EOF'
# Begin /etc/profile
export LANG=en_US.UTF-8
# End /etc/profile
EOF
cat >/etc/vconsole.conf <<'EOF'
KEYMAP=us
FONT=Lat2-Terminus16
EOF
cat >/etc/adjtime <<'EOF'
0.0 0 0.0
0
UTC
EOF
echo "Asia/Shanghai" >/etc/timezone
ln -sfn /usr/share/zoneinfo/Asia/Shanghai /etc/localtime

say "Creating inputrc and shells"
cat >/etc/inputrc <<'EOF'
# Begin /etc/inputrc
set horizontal-scroll-mode Off
set meta-flag On
set input-meta On
set convert-meta Off
set output-meta On
set bell-style none

"\eOd": backward-word
"\eOc": forward-word
"\e[1~": beginning-of-line
"\e[4~": end-of-line
"\e[5~": beginning-of-history
"\e[6~": end-of-history
"\e[3~": delete-char
"\e[2~": quoted-insert
"\eOH": beginning-of-line
"\eOF": end-of-line
"\e[H": beginning-of-line
"\e[F": end-of-line
# End /etc/inputrc
EOF

cat >/etc/shells <<'EOF'
# Begin /etc/shells

/bin/sh
/bin/bash

# End /etc/shells
EOF

cat >/etc/securetty <<'EOF'
console
tty1
ttyS0
EOF

say "Setting the root password"
echo 'root:tealinux' | chpasswd

say "Updating the dynamic loader cache"
ldconfig

say "Selecting multi-user target and enabling services"
systemctl --root=/ set-default multi-user.target ||
	ln -sfn /usr/lib/systemd/system/multi-user.target /etc/systemd/system/default.target
systemctl --root=/ enable systemd-networkd.service
systemctl --root=/ enable getty@tty1.service || true
systemctl --root=/ enable serial-getty@ttyS0.service || true
systemctl --root=/ disable systemd-networkd-wait-online.service || true
systemctl --root=/ disable systemd-resolved.service || true
systemctl --root=/ disable systemd-timesyncd.service || true
systemctl --root=/ mask tmp.mount ||
	ln -sfn /dev/null /etc/systemd/system/tmp.mount

sed -i 's/^hosts:.*/hosts: files dns/' /etc/nsswitch.conf

say "Configuration summary"
echo "default target: $(systemctl --root=/ get-default)"
echo "networkd: $(systemctl --root=/ is-enabled systemd-networkd.service 2>/dev/null || true)"
echo "root shell: $(getent passwd root | cut -d: -f7)"
grep '^root:' /etc/shadow | cut -d: -f1-2 | sed 's/:.*/:<hash-set>/'
test -s /etc/fstab
test -s /etc/hostname
test -s /etc/systemd/network/10-eth-dhcp.network
test -L /etc/localtime
test -s /etc/shadow
echo "PHASE6_CONFIG_OK"
