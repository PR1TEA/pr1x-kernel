# TeaLinux LFS 13.1-systemd build

This directory holds the reproducible build environment and the tracked
scripts for the TeaLinux GNU user space.  All build data lives in the
git-ignored `lfs-build/` directory at the top of the repository; nothing
is written to `My-Projects/` itself.

## Decisions

| Item | Value |
| --- | --- |
| Book | LFS 13.1-systemd |
| Architecture | x86_64 |
| Target triplet | `x86_64-tealinux-linux-gnu` |
| Cross toolchain prefix | `$LFS/tools` (temporary) |
| Final prefix | `/usr` (merged-/usr) |
| Kernel headers | LFS 13.1 `linux-7.1.8` |
| Runtime kernel | TeaLinux 7.4.0-rc3 (`tealinux_gnu_defconfig`) |
| Init | systemd 261.2 |
| Rescue | existing BusyBox initramfs + minimal kernel |

The existing `tealinux_defconfig` and BusyBox initramfs remain untouched
and are still used as the early-boot and rescue environment.

## Layout

```text
lfs-build/
├── sources/     # LFS tarballs and patches
├── rootfs/      # $LFS, the root filesystem being built
│   └── tools/   # cross toolchain (chapters 5 and 6)
├── work/        # per-package build directories
├── logs/        # per-package build logs
└── kernel/      # O= build directory for the GNU kernel
```

`tealinux/lfs-build/` is ignored by git; only this directory
(`tools/tealinux/lfs/`) is tracked.

## Builder container

The host has GCC 16.2.1, while LFS 13.1 was tested with GCC 16.2.0 and
warns about newer compilers.  The build therefore runs in a Fedora 43
container (GCC 15.3.1) with full root inside its user namespace, so no host
root or `sudo` password is needed.

```sh
podman build -t tealinux-lfs-builder:13.1 \
    -f tools/tealinux/lfs/Containerfile tools/tealinux/lfs

podman run --rm -it --privileged --security-opt label=disable \
    -v "$PWD/lfs-build:/work:Z" \
    -v "$PWD/tools/tealinux/lfs:/opt/tealinux/lfs:ro,Z" \
    tealinux-lfs-builder:13.1
```

Inside the container, load the environment (it detects `/work/rootfs`
and uses `/work` as the build root):

```sh
. /opt/tealinux/lfs/env.sh
```

On the host, source the same file from the repository root instead:

```sh
. tools/tealinux/lfs/env.sh
```

## Sources

The LFS 13.1-systemd source set contains 94 files (about 628 MB).
Download and verify it with:

```sh
. tools/tealinux/lfs/env.sh
tools/tealinux/lfs/fetch-sources.sh
```

To re-check an existing download without touching the network:

```sh
tools/tealinux/lfs/fetch-sources.sh --verify-only
```

The lists live in `lfs-build/sources/` and the logs in
`lfs-build/logs/` (`download.log`, `md5sum.log`, `sha256sums.txt`,
`phase1-packages.txt`, `phase1-advisories.txt`).  The post-release LFS
advisories that mention base packages are recorded in
`phase1-advisories.txt`; the build currently follows the book versions.

## Cross-toolchain

Chapter 5 is built inside the same container:

```sh
podman run --rm --privileged --security-opt label=disable \
    -v "$PWD/lfs-build:/work:Z" \
    -v "$PWD/tools/tealinux/lfs:/opt/tealinux/lfs:ro,Z" \
    tealinux-lfs-builder:13.1 \
    /bin/bash -lc '. /opt/tealinux/lfs/env.sh; /opt/tealinux/lfs/phase2-cross-toolchain.sh'
```

It installs the temporary toolchain into `lfs-build/rootfs/tools`:
binutils 2.47, GCC 16.2.0, Linux 7.1.8 headers, glibc 2.44 and
libstdc++ (`6.0.36`).  The script also runs the glibc sanity checks and
verifies that target C and C++ programs link.

## Toolchain check

`check-toolchain.sh` verifies the Chapter 5 toolchain without building
anything: entry points, triplet, sysroot, C/C++/static compilation,
ELF architecture, loader and libc, headers, and that no host library is
used.  It currently passes all 50 checks.

```sh
podman run --rm --security-opt label=disable \
    -v "$PWD/lfs-build:/work:Z" \
    -v "$PWD/tools/tealinux/lfs:/opt/tealinux/lfs:ro,Z" \
    tealinux-lfs-builder:13.1 \
    /bin/bash -lc '. /opt/tealinux/lfs/env.sh; /opt/tealinux/lfs/check-toolchain.sh'
```

## Temporary tools

Chapter 6 cross-builds the temporary tools into `lfs-build/rootfs/usr`:

```sh
podman run --rm --security-opt label=disable \
    -v "$PWD/lfs-build:/work:Z" \
    -v "$PWD/tools/tealinux/lfs:/opt/tealinux/lfs:ro,Z" \
    tealinux-lfs-builder:13.1 \
    /bin/bash -lc '. /opt/tealinux/lfs/env.sh; /opt/tealinux/lfs/phase3-temp-tools.sh'
```

It builds M4, Ncurses, Bash, Coreutils, Diffutils, File, Findutils,
Gawk, Grep, Gzip, Make, Patch, Sed, Tar, Xz, binutils pass 2 and GCC
pass 2.  The target GCC 16.2.0 was verified in a chroot: it compiled and
ran a C program against the target glibc.

## Chroot and temporary tools

`phase4-enter-chroot.sh` sets ownership, mounts `/dev`, `/dev/pts`,
`/proc`, `/sys`, `/run` and `/dev/shm`, binds the sources and a build
directory into the target, then runs `phase4-inner.sh` inside the
chroot.  The inner script creates the directory skeleton, `/etc/passwd`,
`/etc/group`, `/etc/hosts`, `/etc/mtab` and the log files, builds
Gettext 1.0, Bison 3.8.2, Perl 5.44.0, Python 3.14.7, Texinfo 7.3 and
Util-linux 2.42.2, then removes `/tools` and stale documentation.

Because this runs in a rootless user namespace, a directory bind of
`/dev` exposes device nodes as regular files.  The script instead binds
`/dev/null`, `/dev/zero`, `/dev/full`, `/dev/random`, `/dev/urandom` and
`/dev/tty` individually over regular placeholder files; `/dev/null` then
reports as a character device and Gettext configures correctly.

```sh
podman run --rm --privileged --security-opt label=disable \
    -v "$PWD/lfs-build:/work:Z" \
    -v "$PWD/tools/tealinux/lfs:/opt/tealinux/lfs:ro,Z" \
    tealinux-lfs-builder:13.1 \
    /bin/bash -lc '. /opt/tealinux/lfs/env.sh; /opt/tealinux/lfs/phase4-enter-chroot.sh'
```

The removed temporary toolchain is kept as a hardlink backup in
`lfs-build/work/tools-backup`.  The target rootfs is 2.4 GB and no
longer contains `/tools`.

## Final system

`phase5-enter-chroot.sh` builds the Chapter 8 packages from the writable
source staging area into the chroot; `phase5-inner.sh` runs one
`phase5/cmds/<package>.sh` per entry in `phase5/packages.txt` (80
packages).  The final system includes GCC 16.2.0, Glibc 2.44, Systemd
261.2, Python 3.14.7 and the full LFS base user space.

Practical adjustments made while building:

- The temporary Python was built before zlib; the inner script builds
  its `zlib` extension so Meson can import `gzip`.
- Source archives are extracted with `--no-same-owner`; the `less`
  tarball contains an unmapped uid (197609) that a rootless user
  namespace cannot restore.
- GCC is built with `-j2` and an unlimited stack; `-j12` produced
  `cc1plus` internal compiler errors on this host.
- Util-linux' test suite is skipped because it needs separately built
  test programs.

The resulting rootfs is 4.7 GB; `/tools` is absent.  The final target
is selected in Chapter 9 (`systemctl set-default`).

## System configuration

`phase6-enter-chroot.sh` mounts the virtual filesystems and runs
`phase6-configure.sh`, which writes:

- `/etc/fstab` (`/dev/vda` on `/`)
- `/etc/hostname`, `/etc/hosts`
- DHCP network configuration for `en*`/`eth*` via systemd-networkd
- `/etc/locale.conf`, `/etc/profile`, `/etc/vconsole.conf`, timezone
- `/etc/inputrc`, `/etc/shells`, `/etc/securetty`
- root password (`tealinux`)
- multi-user default target, networkd and serial getty enabled,
  resolved/timesyncd disabled, `tmp.mount` masked

QEMU user-mode networking uses `10.0.2.3` as DNS; the address is
available through DHCP.

## GNU kernel and boot

- `phase7-kernel.sh` builds `tealinux_gnu_defconfig`: systemd/cgroup/
  namespace/security options, virtio-blk/net, ext4, 9p and serial
  console, with modules disabled.  The result is a 16 MB `bzImage`.
- `phase7-image.sh` creates an 8 GiB ext4 image inside the builder
  container with `mkfs.ext4 -d`, preserving UIDs and setuid bits.
- `phase7-boot.sh` starts QEMU/KVM with the image, user-mode networking
  and a 9p share.

Tested result: systemd reaches `multi-user.target` with no failed units,
serial login works as `root` / `tealinux`, DHCP gives `ens3` an address
of `10.0.2.15/24`, the QEMU gateway answers ping, and the 9p share
mounts.  The old BusyBox initramfs and minimal kernel still boot as the
rescue environment.

## Build phases

| Phase | Content | Status |
| --- | --- | --- |
| 0 | Directory skeleton, builder image, env | done |
| 1 | LFS sources and checksums (94/94 MD5) | done |
| 2 | Chapter 5 cross toolchain | done |
| 3 | Chapter 6 cross temporary tools | done |
| 4 | Chapter 7 chroot temporary tools | done |
| 5 | Chapter 8 final system (systemd) | done |
| 6 | Chapter 9 system configuration | done |
| 7 | GNU kernel, ext4 image, QEMU test | done |

## Git rules

* Work only on `dev/kernel-build`.
* Never commit or merge into `master`.
* No merge commits unless explicitly requested.
* No `Signed-off-by` tags from automated work.
