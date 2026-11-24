#!/bin/sh
# SPDX-License-Identifier: GPL-2.0
#
# Verify the LFS 13.1 Chapter 5 cross-toolchain before Chapter 6.
#
# Run inside the builder container:
#
#   podman run --rm --security-opt label=disable \
#       -v "$PWD/lfs-build:/work:Z" \
#       -v "$PWD/tools/tealinux/lfs:/opt/tealinux/lfs:ro,Z" \
#       tealinux-lfs-builder:13.1 \
#       /bin/bash -lc '. /opt/tealinux/lfs/env.sh; /opt/tealinux/lfs/check-toolchain.sh'

set -u
export LC_ALL=C

if [ -z "${LFS:-}" ]; then
	. /opt/tealinux/lfs/env.sh
fi

export PATH="$LFS/tools/bin:$PATH"
export LFS LFS_TGT LFS_LOGS LFS_WORK

LOG=$LFS_LOGS/toolchain-check.log
TMP=$LFS_WORK/toolchain-check
rm -rf "$TMP"
mkdir -p "$TMP"
: >"$LOG"

pass=0
fail=0

ok() {
	echo "PASS: $*" | tee -a "$LOG"
	pass=$((pass + 1))
}

no() {
	echo "FAIL: $*" | tee -a "$LOG"
	fail=$((fail + 1))
}

chk() {
	desc=$1
	shift
	if "$@" >>"$LOG" 2>&1; then
		ok "$desc"
	else
		no "$desc"
		tail -n 20 "$LOG"
	fi
}

chk_sh() {
	desc=$1
	cmd=$2
	if sh -c "$cmd" >>"$LOG" 2>&1; then
		ok "$desc"
	else
		no "$desc"
		tail -n 20 "$LOG"
	fi
}

printf 'int main(void){return 0;}\n' >"$TMP/check.c"
printf '#include <string>\nint main(){std::string s="ok"; return s.size()!=2;}\n' >"$TMP/check.cc"

echo "Cross-toolchain check for $LFS_TGT" | tee -a "$LOG"

# Binutils and GCC entry points.
for tool in gcc g++ cpp ld as ar ranlib nm objdump readelf strip; do
	chk "tool $tool exists" test -x "$LFS/tools/bin/$LFS_TGT-$tool"
done
chk_sh "cross ld is not a host symlink" "test -f '$LFS/tools/bin/$LFS_TGT-ld' && test ! -L '$LFS/tools/bin/$LFS_TGT-ld'"
chk_sh "gcc reports 16.2.0" "'$LFS_TGT-gcc' --version | grep -q '16.2.0'"
chk_sh "binutils reports 2.47" "'$LFS_TGT-ld' --version | grep -q '2.47'"

# Target and sysroot configuration.
chk_sh "gcc target triplet" "test \"\$('$LFS_TGT-gcc' -dumpmachine)\" = '$LFS_TGT'"
chk_sh "gcc sysroot is LFS" "test \"\$('$LFS_TGT-gcc' -print-sysroot)\" = '$LFS'"
chk_sh "cc1 lives under tools" "case \"\$('$LFS_TGT-gcc' -print-prog-name=cc1)\" in '$LFS'/tools/*) exit 0;; *) exit 1;; esac"
chk_sh "no multilib variants" "! '$LFS_TGT-gcc' -print-multi-lib | grep -q 'm32\\|m64'"

# Compile and link target programs.
chk "C compile" "$LFS_TGT-gcc" "$TMP/check.c" -o "$TMP/check-c"
chk "C++ compile and link" "$LFS_TGT-g++" "$TMP/check.cc" -o "$TMP/check-cxx"
chk "C static link" "$LFS_TGT-gcc" -static "$TMP/check.c" -o "$TMP/check-static"

chk_sh "C binary is ELF64 x86-64" "'$LFS_TGT-readelf' -h '$TMP/check-c' | grep -q 'X86-64'"
chk_sh "C++ binary is ELF64 x86-64" "'$LFS_TGT-readelf' -h '$TMP/check-cxx' | grep -q 'X86-64'"
chk_sh "dynamic binary uses target loader" "'$LFS_TGT-readelf' -l '$TMP/check-c' | grep -q '/lib64/ld-linux-x86-64.so.2'"
chk_sh "static binary has no loader" "! '$LFS_TGT-readelf' -l '$TMP/check-static' | grep -q 'interpreter'"
chk_sh "C binary needs libc" "'$LFS_TGT-readelf' -d '$TMP/check-c' | grep -q 'libc.so.6'"
chk "static target binary runs" "$TMP/check-static"

# Linker really uses the sysroot, not the host libraries.
chk_sh "linker opens target libc" "'$LFS_TGT-gcc' -Wl,--verbose '$TMP/check.c' -o '$TMP/check-verbose' 2>&1 | grep -q 'attempt to open $LFS/usr/lib/libc.so.6'"
chk_sh "linker does not open host libc" "! '$LFS_TGT-gcc' -Wl,--verbose '$TMP/check.c' -o '$TMP/check-verbose' 2>&1 | grep -q 'attempt to open /usr/lib/libc.so.6'"

# Target C library.
chk "libc.so.6 present" test -f "$LFS/usr/lib/libc.so.6"
chk_sh "libc is x86-64" "'$LFS_TGT-readelf' -h '$LFS/usr/lib/libc.so.6' | grep -q 'X86-64'"
chk_sh "glibc version 2.44" "strings '$LFS/usr/lib/libc.so.6' | grep -q 'release version 2.44'"
chk "dynamic loader present" test -e "$LFS/usr/lib/ld-linux-x86-64.so.2"
chk "lib64 loader link" test -L "$LFS/lib64/ld-linux-x86-64.so.2"
chk "lib64 is a directory" test -d "$LFS/lib64"

# Target C++ library and headers.
chk "libstdc++.so.6 present" test -e "$LFS/usr/lib/libstdc++.so.6"
chk "libstdc++ headers present" test -d "$LFS/tools/$LFS_TGT/include/c++/16.2.0"
chk_sh "libstdc++ .la files removed" "! ls '$LFS'/usr/lib/libstdc++*.la >/dev/null 2>&1"

# Kernel, glibc and compiler headers.
for h in stdio.h stdlib.h string.h linux/version.h asm/unistd.h bits/libc-header-start.h gnu/stubs-64.h; do
	chk "header $h" test -f "$LFS/usr/include/$h"
done

# Header search paths.
chk_sh "gcc searches target include" "'$LFS_TGT-gcc' -E -x c -v /dev/null 2>&1 | grep -q '$LFS/usr/include'"
chk_sh "g++ searches libstdc++ headers" "'$LFS_TGT-g++' -E -x c++ -v /dev/null 2>&1 | grep -q 'include/c++/16.2.0'"

# Runtime helper files.
chk_sh "libgcc exists" "f=\$('$LFS_TGT-gcc' -print-libgcc-file-name); test -f \"\$f\""
chk_sh "crtbegin exists" "f=\$('$LFS_TGT-gcc' -print-file-name=crtbegin.o); test -f \"\$f\""

# ldd was fixed by the glibc step.
chk_sh "ldd RTLDLIST is not /usr" "! grep -q 'RTLDLIST=.*/usr' '$LFS/usr/bin/ldd'"

echo
echo "RESULT: $pass passed, $fail failed" | tee -a "$LOG"
if [ "$fail" -ne 0 ]; then
	exit 1
fi
