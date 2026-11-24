#!/bin/sh
# SPDX-License-Identifier: GPL-2.0
#
# LFS 13.1-systemd, Chapter 5: build the cross-toolchain.
#
# Run inside the builder container:
#
#   podman run --rm --privileged --security-opt label=disable \
#       -v "$PWD/lfs-build:/work:Z" \
#       -v "$PWD/tools/tealinux/lfs:/opt/tealinux/lfs:ro,Z" \
#       tealinux-lfs-builder:13.1 \
#       /bin/bash -lc '. /opt/tealinux/lfs/env.sh; /opt/tealinux/lfs/phase2-cross-toolchain.sh'
#
# The script is idempotent per package: a marker under $LFS_WORK records
# completed packages and a final .phase2-done marks the whole phase.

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

marker() { : >"$WORK/.phase2-$1.done"; }
done_marker() { [ -f "$WORK/.phase2-$1.done" ]; }

# In the merged-/usr layout /lib64 is a real directory, not a symlink.
if [ -L "$LFS/lib64" ]; then
	rm -f "$LFS/lib64"
fi
mkdir -p "$LFS/lib64"

if [ -f "$WORK/.phase2-done" ]; then
	say "Phase 2 already marked complete"
	exit 0
fi

# ---------------------------------------------------------------- 5.2
if ! done_marker binutils-pass1; then
	say "Binutils 2.47 pass 1"
	: >"$LOGS/binutils-pass1.log"
	extract_pkg binutils-2.47 binutils-2.47.tar.xz
	cd "$WORK/binutils-2.47"
	mkdir build
	cd build
	run_log "$LOGS/binutils-pass1.log" ../configure \
		--prefix="$LFS/tools" \
		--with-sysroot="$LFS" \
		--target="$LFS_TGT" \
		--disable-nls \
		--enable-gprofng=no \
		--disable-werror \
		--enable-new-dtags \
		--enable-default-hash-style=gnu
	run_log "$LOGS/binutils-pass1.log" make
	run_log "$LOGS/binutils-pass1.log" make install
	marker binutils-pass1
fi

# ---------------------------------------------------------------- 5.3
if ! done_marker gcc-pass1; then
	say "GCC 16.2.0 pass 1 (this takes the longest)"
	: >"$LOGS/gcc-pass1.log"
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
	run_log "$LOGS/gcc-pass1.log" ../configure \
		--target="$LFS_TGT" \
		--prefix="$LFS/tools" \
		--with-glibc-version=2.44 \
		--with-sysroot="$LFS" \
		--with-newlib \
		--without-headers \
		--enable-default-pie \
		--enable-default-ssp \
		--disable-fixincludes \
		--disable-nls \
		--disable-shared \
		--disable-multilib \
		--disable-threads \
		--disable-libatomic \
		--disable-libgomp \
		--disable-libquadmath \
		--disable-libssp \
		--disable-libvtv \
		--disable-libstdcxx \
		--enable-languages=c,c++
	run_log "$LOGS/gcc-pass1.log" make
	run_log "$LOGS/gcc-pass1.log" make install

	incdir=$("$LFS_TGT-gcc" -print-file-name=include)
	test -n "$incdir"
	cat ../gcc/limitx.h ../gcc/glimits.h ../gcc/limity.h >"$incdir/limits.h"
	marker gcc-pass1
fi

# ---------------------------------------------------------------- 5.4
if ! done_marker linux-headers; then
	say "Linux 7.1.8 API headers"
	: >"$LOGS/linux-headers.log"
	extract_pkg linux-7.1.8 linux-7.1.8.tar.xz
	cd "$WORK/linux-7.1.8"
	run_log "$LOGS/linux-headers.log" make mrproper
	run_log "$LOGS/linux-headers.log" make headers
	find usr/include -type f ! -name '*.h' -delete
	run_log "$LOGS/linux-headers.log" cp -rv usr/include "$LFS/usr"
	marker linux-headers
fi

# ---------------------------------------------------------------- 5.5
if ! done_marker glibc; then
	say "Glibc 2.44"
	: >"$LOGS/glibc.log"
	extract_pkg glibc-2.44 glibc-2.44.tar.xz
	cd "$WORK/glibc-2.44"

	run_log "$LOGS/glibc.log" patch -Np1 -i "$SRC/glibc-fhs-1.patch"
	run_log "$LOGS/glibc.log" patch -Np1 -i "$SRC/glibc-2.44-upstream_fixes-1.patch"

	case $(uname -m) in
	x86_64)
		run_log "$LOGS/glibc.log" ln -sfv ../lib/ld-linux-x86-64.so.2 "$LFS/lib64"
		run_log "$LOGS/glibc.log" ln -sfv ../lib/ld-linux-x86-64.so.2 "$LFS/lib64/ld-lsb-x86-64.so.3"
		;;
	esac

	mkdir build
	cd build
	echo "rootsbindir=/usr/sbin" >configparms

	run_log "$LOGS/glibc.log" ../configure \
		--prefix=/usr \
		--host="$LFS_TGT" \
		--build="$(../scripts/config.guess)" \
		--disable-nscd \
		libc_cv_slibdir=/usr/lib \
		--enable-kernel=5.10

	if ! make -j"$JOBS" >>"$LOGS/glibc.log" 2>&1; then
		say "glibc parallel make failed; retrying with -j1"
		if ! make -j1 >>"$LOGS/glibc.log" 2>&1; then
			tail -n 100 "$LOGS/glibc.log" >&2
			exit 1
		fi
	fi

	run_log "$LOGS/glibc.log" make DESTDIR="$LFS" install
	run_log "$LOGS/glibc.log" sed '/RTLDLIST=/s@/usr@@g' -i "$LFS/usr/bin/ldd"

	say "Glibc sanity checks"
	sanity_log=$LOGS/glibc-sanity.log
	: >"$sanity_log"
	if ! {
		echo 'int main(){}' | "$LFS_TGT-gcc" -x c - -v -Wl,--verbose
	} >dummy.log 2>&1; then
		tail -n 40 dummy.log >&2
		exit 1
	fi
	sanity() {
		desc=$1
		shift
		if ! sh -c "$*" >>"$sanity_log" 2>&1; then
			echo "SANITY FAILED: $desc" >&2
			tail -n 30 "$sanity_log" >&2
			exit 1
		fi
	}
	sanity "dynamic linker" "'$LFS_TGT-readelf' -l a.out | grep ': /lib'"
	sanity "start files" "grep -E -o '$LFS/lib.*/S?crt[1in].*succeeded' dummy.log"
	sanity "include search" "grep -B3 '^ $LFS/usr/include' dummy.log"
	sanity "linker search paths" "grep 'SEARCH.*/usr/lib' dummy.log | sed 's|; |\\n|g'"
	sanity "libc search" "grep '/lib.*/libc.so.6 ' dummy.log"
	sanity "loader found" "grep found dummy.log"
	rm -f a.out dummy.log

	marker glibc
fi

# ---------------------------------------------------------------- 5.6
if ! done_marker libstdc++; then
	say "Libstdc++ 16.2.0"
	: >"$LOGS/libstdc++.log"
	if [ ! -d "$WORK/gcc-16.2.0" ]; then
		extract_pkg gcc-16.2.0 gcc-16.2.0.tar.xz
	fi
	cd "$WORK/gcc-16.2.0"
	rm -rf build-libstdc++
	mkdir build-libstdc++
	cd build-libstdc++
	run_log "$LOGS/libstdc++.log" env CXX="$LFS_TGT-gcc" \
		../libstdc++-v3/configure \
		--host="$LFS_TGT" \
		--build="$(../config.guess)" \
		--prefix=/usr \
		--disable-multilib \
		--disable-nls \
		--disable-libstdcxx-pch \
		--with-gxx-include-dir="/tools/$LFS_TGT/include/c++/16.2.0"
	run_log "$LOGS/libstdc++.log" make
	run_log "$LOGS/libstdc++.log" make DESTDIR="$LFS" install
	rm -f "$LFS"/usr/lib/libstdc++.la \
		"$LFS"/usr/lib/libstdc++exp.la \
		"$LFS"/usr/lib/libstdc++fs.la \
		"$LFS"/usr/lib/libsupc++.la
	marker libstdc++
fi

say "Cross-toolchain summary"
"$LFS_TGT-gcc" --version | head -n 1
"$LFS_TGT-ld" --version | head -n 1
"$LFS_TGT-gcc" -dumpmachine
test -f "$LFS/usr/lib/libc.so.6"
test -f "$LFS/usr/lib/libstdc++.so.6"

: >"$WORK/.phase2-done"
say "Phase 2 complete"
