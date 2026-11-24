#!/bin/sh
# SPDX-License-Identifier: GPL-2.0
#
# LFS 13.1-systemd, Chapter 6: cross-compile the temporary tools.
#
# Run inside the builder container:
#
#   podman run --rm --security-opt label=disable \
#       -v "$PWD/lfs-build:/work:Z" \
#       -v "$PWD/tools/tealinux/lfs:/opt/tealinux/lfs:ro,Z" \
#       tealinux-lfs-builder:13.1 \
#       /bin/bash -lc '. /opt/tealinux/lfs/env.sh; /opt/tealinux/lfs/phase3-temp-tools.sh'
#
# Like Phase 2, each package has a marker under $LFS_WORK so an interrupted
# run can be resumed; .phase3-done marks the whole phase.

set -eu
export LC_ALL=POSIX
umask 022

if [ -z "${LFS:-}" ]; then
	. /opt/tealinux/lfs/env.sh
fi

export PATH="$LFS/tools/bin:$PATH"
export CONFIG_SITE="${CONFIG_SITE:-$LFS/usr/share/config.site}"
JOBS=${JOBS:-$(nproc)}
export MAKEFLAGS="-j$JOBS"

SRC=$LFS_SOURCES
WORK=$LFS_WORK
LOGS=$LFS_LOGS
mkdir -p "$WORK" "$LOGS" "$LFS/usr/share"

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

extract_pkg() {
	name=$1
	tarball=$2
	rm -rf "$WORK/$name"
	tar -xf "$SRC/$tarball" -C "$WORK"
}

marker() { : >"$WORK/.phase3-$1.done"; }
done_marker() { [ -f "$WORK/.phase3-$1.done" ]; }

if [ -f "$WORK/.phase3-done" ]; then
	say "Phase 3 already marked complete"
	exit 0
fi

# M4 writes CONFIG_SITE so later configure scripts skip posix_spawn
# runtime tests that cannot run on the host.
mkdir -p "$LFS/usr/share"
cat >"$LFS/usr/share/config.site" <<'EOF'
ac_cv_func_posix_spawn_file_actions_addchdir=yes
ac_cv_func_posix_spawn_file_actions_addfchdir=yes
EOF

# ---------------------------------------------------------------- 6.2
if ! done_marker m4; then
	say "M4 1.4.21"
	: >"$LOGS/m4.log"
	extract_pkg m4-1.4.21 m4-1.4.21.tar.xz
	cd "$WORK/m4-1.4.21"
	run_log "$LOGS/m4.log" ./configure \
		--prefix=/usr \
		--host="$LFS_TGT" \
		--build="$(./build-aux/config.guess)"
	run_log "$LOGS/m4.log" make
	run_log "$LOGS/m4.log" make DESTDIR="$LFS" install
	marker m4
fi

# ---------------------------------------------------------------- 6.3
if ! done_marker ncurses; then
	say "Ncurses 6.6"
	: >"$LOGS/ncurses.log"
	extract_pkg ncurses-6.6 ncurses-6.6.tar.gz
	cd "$WORK/ncurses-6.6"
	mkdir build
	cd build
	run_log "$LOGS/ncurses.log" ../configure --prefix="$LFS/tools" AWK=gawk
	run_log "$LOGS/ncurses.log" make -C include
	run_log "$LOGS/ncurses.log" make -C progs tic
	run_log "$LOGS/ncurses.log" install progs/tic "$LFS/tools/bin"
	cd ..
	run_log "$LOGS/ncurses.log" ./configure \
		--prefix=/usr \
		--host="$LFS_TGT" \
		--build="$(./config.guess)" \
		--mandir=/usr/share/man \
		--with-manpage-format=normal \
		--with-shared \
		--without-normal \
		--with-cxx-shared \
		--without-debug \
		--without-ada \
		--disable-stripping \
		AWK=gawk
	run_log "$LOGS/ncurses.log" make
	run_log "$LOGS/ncurses.log" make DESTDIR="$LFS" install
	run_log "$LOGS/ncurses.log" ln -sv libncursesw.so "$LFS/usr/lib/libncurses.so"
	run_log "$LOGS/ncurses.log" sed -e 's/^#if.*XOPEN.*$/#if 1/' \
		-i "$LFS/usr/include/curses.h"
	marker ncurses
fi

# ---------------------------------------------------------------- 6.4
if ! done_marker bash; then
	say "Bash 5.3"
	: >"$LOGS/bash.log"
	extract_pkg bash-5.3 bash-5.3.tar.gz
	cd "$WORK/bash-5.3"
	run_log "$LOGS/bash.log" ./configure \
		--prefix=/usr \
		--build="$(sh support/config.guess)" \
		--host="$LFS_TGT" \
		--without-bash-malloc \
		--docdir=/usr/share/doc/bash-5.3
	run_log "$LOGS/bash.log" make
	run_log "$LOGS/bash.log" make DESTDIR="$LFS" install
	run_log "$LOGS/bash.log" ln -sv bash "$LFS/bin/sh"
	marker bash
fi

# ---------------------------------------------------------------- 6.5
if ! done_marker coreutils; then
	say "Coreutils 9.11"
	: >"$LOGS/coreutils.log"
	extract_pkg coreutils-9.11 coreutils-9.11.tar.xz
	cd "$WORK/coreutils-9.11"
	run_log "$LOGS/coreutils.log" ./configure \
		--prefix=/usr \
		--host="$LFS_TGT" \
		--build="$(./build-aux/config.guess)" \
		--enable-install-program=hostname
	run_log "$LOGS/coreutils.log" make
	run_log "$LOGS/coreutils.log" make DESTDIR="$LFS" install
	run_log "$LOGS/coreutils.log" mv -v "$LFS/usr/bin/chroot" "$LFS/usr/sbin"
	run_log "$LOGS/coreutils.log" mkdir -pv "$LFS/usr/share/man/man8"
	run_log "$LOGS/coreutils.log" mv -v \
		"$LFS/usr/share/man/man1/chroot.1" \
		"$LFS/usr/share/man/man8/chroot.8"
	run_log "$LOGS/coreutils.log" sed -i 's/"1"/"8"/' \
		"$LFS/usr/share/man/man8/chroot.8"
	marker coreutils
fi

# ---------------------------------------------------------------- 6.6
if ! done_marker diffutils; then
	say "Diffutils 3.12"
	: >"$LOGS/diffutils.log"
	extract_pkg diffutils-3.12 diffutils-3.12.tar.xz
	cd "$WORK/diffutils-3.12"
	run_log "$LOGS/diffutils.log" ./configure \
		--prefix=/usr \
		--host="$LFS_TGT" \
		gl_cv_func_strcasecmp_works=yes \
		--build="$(./build-aux/config.guess)"
	run_log "$LOGS/diffutils.log" make
	run_log "$LOGS/diffutils.log" make DESTDIR="$LFS" install
	marker diffutils
fi

# ---------------------------------------------------------------- 6.7
if ! done_marker file; then
	say "File 5.48"
	: >"$LOGS/file.log"
	extract_pkg file-5.48 file-5.48.tar.gz
	cd "$WORK/file-5.48"
	mkdir build
	cd build
	run_log "$LOGS/file.log" ../configure \
		--disable-bzlib \
		--disable-libseccomp \
		--disable-xzlib \
		--disable-zlib
	run_log "$LOGS/file.log" make
	cd ..
	run_log "$LOGS/file.log" ./configure \
		--prefix=/usr \
		--host="$LFS_TGT" \
		--build="$(./config.guess)"
	run_log "$LOGS/file.log" make FILE_COMPILE="$(pwd)/build/src/file"
	run_log "$LOGS/file.log" make DESTDIR="$LFS" install
	run_log "$LOGS/file.log" rm -v "$LFS/usr/lib/libmagic.la"
	marker file
fi

# ---------------------------------------------------------------- 6.8
if ! done_marker findutils; then
	say "Findutils 4.11.0"
	: >"$LOGS/findutils.log"
	extract_pkg findutils-4.11.0 findutils-4.11.0.tar.xz
	cd "$WORK/findutils-4.11.0"
	run_log "$LOGS/findutils.log" ./configure \
		--prefix=/usr \
		--localstatedir=/var/lib/locate \
		--host="$LFS_TGT" \
		--build="$(./build-aux/config.guess)"
	run_log "$LOGS/findutils.log" make
	run_log "$LOGS/findutils.log" make DESTDIR="$LFS" install
	marker findutils
fi

# ---------------------------------------------------------------- 6.9
if ! done_marker gawk; then
	say "Gawk 5.4.1"
	: >"$LOGS/gawk.log"
	extract_pkg gawk-5.4.1 gawk-5.4.1.tar.xz
	cd "$WORK/gawk-5.4.1"
	run_log "$LOGS/gawk.log" sed -i 's/extras//' Makefile.in
	run_log "$LOGS/gawk.log" ./configure \
		--prefix=/usr \
		--host="$LFS_TGT" \
		--build="$(./build-aux/config.guess)"
	run_log "$LOGS/gawk.log" make
	run_log "$LOGS/gawk.log" make DESTDIR="$LFS" install
	marker gawk
fi

# ---------------------------------------------------------------- 6.10
if ! done_marker grep; then
	say "Grep 3.12"
	: >"$LOGS/grep.log"
	extract_pkg grep-3.12 grep-3.12.tar.xz
	cd "$WORK/grep-3.12"
	run_log "$LOGS/grep.log" ./configure \
		--prefix=/usr \
		--host="$LFS_TGT" \
		--build="$(./build-aux/config.guess)"
	run_log "$LOGS/grep.log" make
	run_log "$LOGS/grep.log" make DESTDIR="$LFS" install
	marker grep
fi

# ---------------------------------------------------------------- 6.11
if ! done_marker gzip; then
	say "Gzip 1.14"
	: >"$LOGS/gzip.log"
	extract_pkg gzip-1.14 gzip-1.14.tar.xz
	cd "$WORK/gzip-1.14"
	run_log "$LOGS/gzip.log" ./configure --prefix=/usr --host="$LFS_TGT"
	run_log "$LOGS/gzip.log" make
	run_log "$LOGS/gzip.log" make DESTDIR="$LFS" install
	marker gzip
fi

# ---------------------------------------------------------------- 6.12
if ! done_marker make; then
	say "Make 4.4.1"
	: >"$LOGS/make.log"
	extract_pkg make-4.4.1 make-4.4.1.tar.gz
	cd "$WORK/make-4.4.1"
	run_log "$LOGS/make.log" ./configure \
		--prefix=/usr \
		--host="$LFS_TGT" \
		--build="$(./build-aux/config.guess)"
	run_log "$LOGS/make.log" make
	run_log "$LOGS/make.log" make DESTDIR="$LFS" install
	marker make
fi

# ---------------------------------------------------------------- 6.13
if ! done_marker patch; then
	say "Patch 2.8"
	: >"$LOGS/patch.log"
	extract_pkg patch-2.8 patch-2.8.tar.xz
	cd "$WORK/patch-2.8"
	run_log "$LOGS/patch.log" ./configure \
		--prefix=/usr \
		--host="$LFS_TGT" \
		--build="$(./build-aux/config.guess)"
	run_log "$LOGS/patch.log" make
	run_log "$LOGS/patch.log" make DESTDIR="$LFS" install
	marker patch
fi

# ---------------------------------------------------------------- 6.14
if ! done_marker sed; then
	say "Sed 4.10"
	: >"$LOGS/sed.log"
	extract_pkg sed-4.10 sed-4.10.tar.xz
	cd "$WORK/sed-4.10"
	run_log "$LOGS/sed.log" ./configure \
		--prefix=/usr \
		--host="$LFS_TGT" \
		--build="$(./build-aux/config.guess)"
	run_log "$LOGS/sed.log" make
	run_log "$LOGS/sed.log" make DESTDIR="$LFS" install
	marker sed
fi

# ---------------------------------------------------------------- 6.15
if ! done_marker tar; then
	say "Tar 1.35"
	: >"$LOGS/tar.log"
	extract_pkg tar-1.35 tar-1.35.tar.xz
	cd "$WORK/tar-1.35"
	run_log "$LOGS/tar.log" ./configure \
		--prefix=/usr \
		--host="$LFS_TGT" \
		--build="$(./build-aux/config.guess)"
	run_log "$LOGS/tar.log" make
	run_log "$LOGS/tar.log" make DESTDIR="$LFS" install
	marker tar
fi

# ---------------------------------------------------------------- 6.16
if ! done_marker xz; then
	say "Xz 5.8.3"
	: >"$LOGS/xz.log"
	extract_pkg xz-5.8.3 xz-5.8.3.tar.xz
	cd "$WORK/xz-5.8.3"
	run_log "$LOGS/xz.log" ./configure \
		--prefix=/usr \
		--host="$LFS_TGT" \
		--build="$(./build-aux/config.guess)" \
		--disable-static \
		--docdir=/usr/share/doc/xz-5.8.3
	run_log "$LOGS/xz.log" make
	run_log "$LOGS/xz.log" make DESTDIR="$LFS" install
	run_log "$LOGS/xz.log" rm -v "$LFS/usr/lib/liblzma.la"
	marker xz
fi

# ---------------------------------------------------------------- 6.17
if ! done_marker binutils-pass2; then
	say "Binutils 2.47 pass 2"
	: >"$LOGS/binutils-pass2.log"
	extract_pkg binutils-2.47 binutils-2.47.tar.xz
	cd "$WORK/binutils-2.47"
	run_log "$LOGS/binutils-pass2.log" sed '6031s/$add_dir//' -i ltmain.sh
	mkdir build
	cd build
	run_log "$LOGS/binutils-pass2.log" ../configure \
		--prefix=/usr \
		--build="$(../config.guess)" \
		--host="$LFS_TGT" \
		--disable-nls \
		--enable-shared \
		--enable-gprofng=no \
		--disable-werror \
		--enable-64-bit-bfd \
		--enable-new-dtags \
		--enable-default-hash-style=gnu
	run_log "$LOGS/binutils-pass2.log" make
	run_log "$LOGS/binutils-pass2.log" make DESTDIR="$LFS" install
	for lib in bfd ctf ctf-nobfd opcodes sframe; do
		rm -fv "$LFS/usr/lib/lib$lib.a" "$LFS/usr/lib/lib$lib.la"
	done
	marker binutils-pass2
fi

# ---------------------------------------------------------------- 6.18
if ! done_marker gcc-pass2; then
	say "GCC 16.2.0 pass 2 (longest)"
	: >"$LOGS/gcc-pass2.log"
	extract_pkg gcc-16.2.0 gcc-16.2.0.tar.xz
	cd "$WORK/gcc-16.2.0"
	tar -xf "$SRC/mpfr-4.2.2.tar.xz"
	mv mpfr-4.2.2 mpfr
	tar -xf "$SRC/gmp-6.3.0.tar.xz"
	mv gmp-6.3.0 gmp
	tar -xf "$SRC/mpc-1.4.1.tar.xz"
	mv mpc-1.4.1 mpc
	case $(uname -m) in
	x86_64)
		sed -e '/m64=/s/lib64/lib/' -i.orig gcc/config/i386/t-linux64
		;;
	esac
	mkdir build
	cd build
	run_log "$LOGS/gcc-pass2.log" ../configure \
		--build="$(../config.guess)" \
		--host="$LFS_TGT" \
		--target="$LFS_TGT" \
		--prefix=/usr \
		--with-build-sysroot="$LFS" \
		--enable-default-pie \
		--enable-default-ssp \
		--disable-fixincludes \
		--disable-nls \
		--disable-multilib \
		--disable-libatomic \
		--disable-libgomp \
		--disable-libquadmath \
		--disable-libsanitizer \
		--disable-libssp \
		--disable-libvtv \
		--enable-languages=c,c++ \
		CXX_FOR_TARGET="$LFS_TGT-gcc -nostdinc++" \
		LDFLAGS_FOR_TARGET="-L$PWD/$LFS_TGT/libgcc" \
		target_configargs=gcc_cv_target_thread_file=posix
	run_log "$LOGS/gcc-pass2.log" make
	run_log "$LOGS/gcc-pass2.log" make DESTDIR="$LFS" install
	run_log "$LOGS/gcc-pass2.log" ln -sv gcc "$LFS/usr/bin/cc"
	marker gcc-pass2
fi

say "Phase 3 summary"
test -x "$LFS/usr/bin/gcc"
test -L "$LFS/usr/bin/cc"
"$LFS_TGT-readelf" -l "$LFS/usr/bin/gcc" | grep -q 'interpreter'
for cmd in bash cat chmod cp date dd echo grep gzip ls mkdir mv rm sed sh sleep tar touch xz; do
	test -x "$LFS/usr/bin/$cmd" || test -x "$LFS/bin/$cmd"
done
test -f "$LFS/usr/lib/libstdc++.so.6"

: >"$WORK/.phase3-done"
say "Phase 3 complete"
