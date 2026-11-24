#!/bin/sh
# SPDX-License-Identifier: GPL-2.0
#
# Fetch and verify the LFS 13.1-systemd source set.
#
# Run from the repository root on the host, or from the builder container
# after sourcing tools/tealinux/lfs/env.sh:
#
#     . tools/tealinux/lfs/env.sh
#     tools/tealinux/lfs/fetch-sources.sh
#
# Use --verify-only to re-check an existing download without fetching.

set -eu
export LC_ALL=C

here=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
repo_root=$(CDPATH= cd -- "$here/../../.." && pwd)
LFS_BUILD=${LFS_BUILD:-$repo_root/lfs-build}
src=$LFS_BUILD/sources
logs=$LFS_BUILD/logs
base=https://www.linuxfromscratch.org/lfs/view/13.1-systemd

verify_only=false
case "${1:-}" in
--verify-only) verify_only=true ;;
"") ;;
*) echo "usage: $0 [--verify-only]" >&2; exit 2 ;;
esac

mkdir -p "$src" "$logs"
cd "$src"

download_status=0

if ! $verify_only; then
	echo "Fetching file lists from $base"
	wget -q -O wget-list-systemd "$base/wget-list-systemd"
	wget -q -O md5sums "$base/md5sums"
fi

if [ ! -f md5sums ]; then
	echo "md5sums is missing; run without --verify-only first" >&2
	exit 1
fi

expected=$(wc -l < md5sums)

if ! $verify_only; then
	echo "Downloading $expected files (existing files are resumed/skipped)"
	set +e
	wget -i wget-list-systemd -P . -c -t 5 --timeout=30 --waitretry=2 \
		> "$logs/download.log" 2>&1
	download_status=$?
	set -e
	echo "Download exit status: $download_status"
fi

# md5sum -c --quiet prints only failures.
set +e
md5sum -c --quiet md5sums > "$logs/md5sum.log" 2>&1
md5_status=$?
set -e

if [ "$md5_status" -ne 0 ]; then
	echo "MD5 verification FAILED; see $logs/md5sum.log" >&2
	exit 1
fi

sha256sum -- *.tar.* *.patch *.zip > "$logs/sha256sums.txt"
{
	echo "LFS 13.1-systemd source manifest"
	echo "generated: $(date -u '+%Y-%m-%dT%H:%M:%SZ')"
	echo "files: $(find . -maxdepth 1 -type f \( -name '*.tar.*' -o -name '*.patch' -o -name '*.zip' \) | wc -l)"
	echo "size: $(du -sh . | cut -f1)"
} > "$logs/phase1-manifest.txt"

echo "MD5 verification: OK ($expected files)"
echo "Manifest: $logs/phase1-manifest.txt"
echo "SHA256:   $logs/sha256sums.txt"

if [ "$download_status" -ne 0 ]; then
	echo "Note: downloader reported an error, but all MD5 sums verified." >&2
fi
