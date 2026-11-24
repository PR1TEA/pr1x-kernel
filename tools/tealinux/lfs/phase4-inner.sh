#!/bin/bash
# SPDX-License-Identifier: GPL-2.0
#
# LFS 13.1-systemd, Chapter 7, executed inside the chroot.
# This file is copied to /tmp/phase4-inner.sh by phase4-enter-chroot.sh.

set -eu
export LC_ALL=POSIX
export CONFIG_SITE=/usr/share/config.site

JOBS=${JOBS:-$(nproc)}
export MAKEFLAGS="-j$JOBS"
LOG=/build/logs
mkdir -p "$LOG"

say() { printf '\n==> %s\n' "$*"; }

run_log() {
	logfile=$1
	shift
	if ! "$@" >>"$logfile" 2>&1; then
		echo "FAILED: $*" >&2
		tail -n 100 "$logfile" >&2
		exit 1
	fi
}

extract() {
	name=$1
	tarball=$2
	rm -rf "/build/$name"
	tar -xf "/sources/$tarball" -C /build
}

marker() { : >"/build/.phase4-$1.done"; }
done_marker() { [ -f "/build/.phase4-$1.done" ]; }

# ---------------------------------------------------------------- 7.5
if ! done_marker dirs; then
	say "Creating directories"
	mkdir -pv /{boot,home,mnt,opt,srv}
	mkdir -pv /etc/{opt,sysconfig}
	mkdir -pv /lib/firmware
	mkdir -pv /media/{floppy,cdrom}
	mkdir -pv /usr/{,local/}{include,src}
	mkdir -pv /usr/lib/locale
	mkdir -pv /usr/local/{bin,lib,sbin}
	mkdir -pv /usr/{,local/}share/{color,dict,doc,info,locale,man}
	mkdir -pv /usr/{,local/}share/{misc,terminfo,zoneinfo}
	mkdir -pv /usr/{,local/}share/man/man{1..8}
	mkdir -pv /var/{cache,local,log,mail,opt,spool}
	mkdir -pv /var/lib/{color,misc,locate}

	ln -sfv /run /var/run
	ln -sfv /run/lock /var/lock

	install -dv -m 0750 /root
	install -dv -m 1777 /tmp /var/tmp
	marker dirs
fi

# ---------------------------------------------------------------- 7.6
if ! done_marker files; then
	say "Creating essential files and symlinks"
	ln -sv /proc/self/mounts /etc/mtab

	cat >/etc/hosts <<'EOF'
127.0.0.1  localhost tealinux
::1        localhost
EOF

	cat >/etc/passwd <<'EOF'
root:x:0:0:root:/root:/bin/bash
bin:x:1:1:bin:/dev/null:/usr/bin/false
daemon:x:6:6:Daemon User:/dev/null:/usr/bin/false
messagebus:x:18:18:D-Bus Message Daemon User:/run/dbus:/usr/bin/false
systemd-journal-gateway:x:73:73:systemd Journal Gateway:/:/usr/bin/false
systemd-journal-remote:x:74:74:systemd Journal Remote:/:/usr/bin/false
systemd-journal-upload:x:75:75:systemd Journal Upload:/:/usr/bin/false
systemd-network:x:76:76:systemd Network Management:/:/usr/bin/false
systemd-resolve:x:77:77:systemd Resolver:/:/usr/bin/false
systemd-timesync:x:78:78:systemd Time Synchronization:/:/usr/bin/false
systemd-coredump:x:79:79:systemd Core Dumper:/:/usr/bin/false
uuidd:x:80:80:UUID Generation Daemon User:/dev/null:/usr/bin/false
systemd-oom:x:81:81:systemd Out Of Memory Daemon:/:/usr/bin/false
nobody:x:65534:65534:Unprivileged User:/dev/null:/usr/bin/false
EOF

	cat >/etc/group <<'EOF'
root:x:0:
bin:x:1:daemon
sys:x:2:
kmem:x:3:
tape:x:4:
tty:x:5:
daemon:x:6:
floppy:x:7:
disk:x:8:
lp:x:9:
dialout:x:10:
audio:x:11:
video:x:12:
utmp:x:13:
clock:x:14:
cdrom:x:15:
adm:x:16:
messagebus:x:18:
systemd-journal:x:23:
input:x:24:
mail:x:34:
kvm:x:61:
systemd-journal-gateway:x:73:
systemd-journal-remote:x:74:
systemd-journal-upload:x:75:
systemd-network:x:76:
systemd-resolve:x:77:
systemd-timesync:x:78:
systemd-coredump:x:79:
uuidd:x:80:
systemd-oom:x:81:
wheel:x:97:
users:x:999:
nogroup:x:65534:
EOF

	echo "tester:x:101:101::/home/tester:/bin/bash" >>/etc/passwd
	echo "tester:x:101:" >>/etc/group
	install -o tester -d /home/tester

	touch /var/log/{btmp,lastlog,faillog,wtmp}
	chgrp -v utmp /var/log/lastlog
	chmod -v 664 /var/log/lastlog
	chmod -v 600 /var/log/btmp
	marker files
fi

# ---------------------------------------------------------------- 7.7
if ! done_marker gettext; then
	say "Gettext 1.0"
	: >"$LOG/gettext.log"
	extract gettext-1.0 gettext-1.0.tar.xz
	cd /build/gettext-1.0
	run_log "$LOG/gettext.log" ./configure --disable-shared
	run_log "$LOG/gettext.log" make
	run_log "$LOG/gettext.log" cp -v \
		gettext-tools/src/msgfmt \
		gettext-tools/src/msgmerge \
		gettext-tools/src/xgettext \
		/usr/bin
	marker gettext
fi

# ---------------------------------------------------------------- 7.8
if ! done_marker bison; then
	say "Bison 3.8.2"
	: >"$LOG/bison.log"
	extract bison-3.8.2 bison-3.8.2.tar.xz
	cd /build/bison-3.8.2
	run_log "$LOG/bison.log" ./configure \
		--prefix=/usr \
		--docdir=/usr/share/doc/bison-3.8.2
	run_log "$LOG/bison.log" make
	run_log "$LOG/bison.log" make install
	marker bison
fi

# ---------------------------------------------------------------- 7.9
if ! done_marker perl; then
	say "Perl 5.44.0"
	: >"$LOG/perl.log"
	extract perl-5.44.0 perl-5.44.0.tar.xz
	cd /build/perl-5.44.0
	run_log "$LOG/perl.log" sh Configure -des \
		-D prefix=/usr \
		-D vendorprefix=/usr \
		-D useshrplib \
		-D privlib=/usr/lib/perl5/5.44/core_perl \
		-D archlib=/usr/lib/perl5/5.44/core_perl \
		-D sitelib=/usr/lib/perl5/5.44/site_perl \
		-D sitearch=/usr/lib/perl5/5.44/site_perl \
		-D vendorlib=/usr/lib/perl5/5.44/vendor_perl \
		-D vendorarch=/usr/lib/perl5/5.44/vendor_perl
	run_log "$LOG/perl.log" make
	run_log "$LOG/perl.log" make install
	marker perl
fi

# ---------------------------------------------------------------- 7.10
if ! done_marker python; then
	say "Python 3.14.7"
	: >"$LOG/python.log"
	extract Python-3.14.7 Python-3.14.7.tar.xz
	cd /build/Python-3.14.7
	run_log "$LOG/python.log" ./configure \
		--prefix=/usr \
		--enable-shared \
		--without-ensurepip \
		--without-static-libpython
	run_log "$LOG/python.log" make
	run_log "$LOG/python.log" make install
	marker python
fi

# ---------------------------------------------------------------- 7.11
if ! done_marker texinfo; then
	say "Texinfo 7.3"
	: >"$LOG/texinfo.log"
	extract texinfo-7.3 texinfo-7.3.tar.xz
	cd /build/texinfo-7.3
	run_log "$LOG/texinfo.log" ./configure --prefix=/usr
	run_log "$LOG/texinfo.log" make
	run_log "$LOG/texinfo.log" make install
	marker texinfo
fi

# ---------------------------------------------------------------- 7.12
if ! done_marker util-linux; then
	say "Util-linux 2.42.2"
	: >"$LOG/util-linux.log"
	extract util-linux-2.42.2 util-linux-2.42.2.tar.xz
	cd /build/util-linux-2.42.2
	mkdir -pv /var/lib/hwclock
	run_log "$LOG/util-linux.log" ./configure \
		--libdir=/usr/lib \
		--runstatedir=/run \
		--disable-chfn-chsh \
		--disable-login \
		--disable-nologin \
		--disable-su \
		--disable-setpriv \
		--disable-runuser \
		--disable-pylibmount \
		--disable-static \
		--disable-liblastlog2 \
		--without-python \
		ADJTIME_PATH=/var/lib/hwclock/adjtime \
		--docdir=/usr/share/doc/util-linux-2.42.2
	run_log "$LOG/util-linux.log" make
	run_log "$LOG/util-linux.log" make install
	marker util-linux
fi

# ---------------------------------------------------------------- 7.13
if ! done_marker cleanup; then
	say "Cleaning up temporary tools"
	rm -rf /usr/share/info/* /usr/share/man/* /usr/share/doc/*
	for d in /usr/lib /usr/libexec; do
		[ -d "$d" ] && find "$d" -name '*.la' -delete
	done
	rm -rf /tools
	marker cleanup
fi

say "Chapter 7 chroot work complete"
test -x /usr/bin/gcc
test -x /usr/bin/python3
test -x /usr/bin/perl
test -x /usr/bin/bison
test -x /usr/bin/msgfmt
test -x /usr/bin/makeinfo
test -x /usr/bin/mount
test ! -e /tools

echo
echo "Target temporary-system versions:"
/usr/bin/gcc --version | head -n 1
/usr/bin/python3 --version
/usr/bin/perl -v | sed -n 2p
/usr/bin/bison --version | head -n 1
/usr/bin/makeinfo --version | head -n 1
/usr/bin/mount --version | head -n 1
/usr/bin/msgfmt --version | head -n 1
echo "PHASE4_CHROOT_OK"
