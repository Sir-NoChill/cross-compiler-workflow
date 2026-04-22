# Sysroots

A **sysroot** is a directory that mimics the root filesystem of the target system.
When clang is invoked with `--sysroot=/path`, it prepends that path to all
absolute include and library paths, effectively making it look for headers in
`/path/usr/include` and libraries in `/path/lib` and `/path/usr/lib`.

## Structure of a Debian-derived sysroot

After running `setup_cross_clang.sh armv7`, the sysroot at
`sysroots/arm-linux-gnueabihf/` looks like this:

```
sysroots/arm-linux-gnueabihf/
|--- lib/
|   `--- arm-linux-gnueabihf/
|       |--- ld-linux-armhf.so.3     <- dynamic linker binary
|       |--- libc.so.6               <- glibc runtime
|       |--- libm.so.6               <- math library
|       |--- libgcc_s.so.1           <- GCC C++ exception support
|       `--- libpthread.so.0         <- POSIX threads
|
|--- usr/
|   |--- include/
|   |   |--- stdio.h                 <- C standard headers
|   |   |--- arm-linux-gnueabihf/    <- arch-specific headers (bits/wordsize.h, ...)
|   |   `--- c++/
|   |       `--- 12/                 <- C++ standard library headers
|   |           |--- vector
|   |           |--- string
|   |           `--- ...
|   `--- lib/
|       |--- arm-linux-gnueabihf/
|       |   |--- crt1.o              <- C runtime entry point
|       |   |--- crti.o              <- constructor/destructor frames
|       |   |--- crtn.o
|       |   |--- libc.so             <- GNU ld linker script (references libc.so.6)
|       |   |--- libc.a              <- static C library
|       |   |--- libstdc++.so.6      <- C++ stdlib runtime (symlink)
|       |   `--- libstdc++.so.6.0.30 <- actual C++ stdlib shared library
|       `--- gcc/
|           `--- arm-linux-gnueabihf/
|               `--- 12/
|                   |--- libgcc.a    <- GCC low-level runtime (div, mod, ...)
|                   |--- libgcc_eh.a <- C++ exception handling runtime
|                   |--- libgcc_s.so <- GNU ld linker script -> libgcc_s.so.1
|                   |--- libstdc++.a <- static C++ stdlib
|                   |--- libstdc++.so <- linker stub -> libstdc++.so.6
|                   |--- crtbegin.o  <- GCC constructor frame (dynamic)
|                   `--- crtend.o
`--- etc/
    `--- ld.so.conf.d/
        `--- arm-linux-gnueabihf.conf  <- ld.so library search paths
```

## Why the GCC version directory matters

clang with `--sysroot` does not automatically add `usr/lib/gcc/<triple>/<ver>/`
to the library search path when using `lld`.  This directory contains the linker
scripts `libgcc_s.so` and `libstdc++.so` (which reference the versioned `.so`
files) and the static archives `libgcc.a`, `libgcc_eh.a`, `libstdc++.a`.

The wrappers therefore include:

```
-B/sysroots/<triple>/usr/lib/gcc/<triple>/<ver>
-L/sysroots/<triple>/usr/lib/gcc/<triple>/<ver>
```

The `-B` flag tells clang where to find `crtbegin.o` and `crtend.o`.
The `-L` flag tells `lld` where to find `libgcc.a`, `libgcc_s.so`, and
`libstdc++.so`.

## Why absolute symlinks must be fixed

Debian packages contain symlinks with absolute targets.  For example:

```
lib/arm-linux-gnueabihf/libm.so.6  ->  /lib/arm-linux-gnueabihf/libm-2.36.so
```

With `--sysroot=/path`, clang resolves include-file paths relative to the
sysroot.  But symlinks are resolved by the kernel, not clang -- the kernel follows
the absolute path `/lib/arm-linux-gnueabihf/libm-2.36.so` on the **host**
filesystem, which is wrong (or doesn't exist).

`lib/fix_symlinks.py` converts all absolute symlinks to relative ones:

```
lib/arm-linux-gnueabihf/libm.so.6  ->  libm-2.36.so  (relative, same directory)
```

After this conversion, symlink resolution stays within the sysroot tree regardless
of where the sysroot directory is located.

## libc.so and the GNU ld linker scripts

The file `usr/lib/arm-linux-gnueabihf/libc.so` is not a shared library -- it is
a GNU ld linker script:

```
/* GNU ld script */
OUTPUT_FORMAT(elf32-littlearm)
GROUP ( /lib/arm-linux-gnueabihf/libc.so.6
        /usr/lib/arm-linux-gnueabihf/libc_nonshared.a
        AS_NEEDED ( /lib/ld-linux-armhf.so.3 ) )
```

The paths inside the script are absolute.  `lld` with `--sysroot` prepends the
sysroot to these absolute paths, so `/lib/arm-linux-gnueabihf/libc.so.6` becomes
`<sysroot>/lib/arm-linux-gnueabihf/libc.so.6`.  No modification to the linker
script is necessary.

## Running binaries from the sysroot with QEMU

For QEMU user-mode emulation, the dynamic linker must be invoked explicitly with
`--library-path` pointing at the sysroot's library directories:

```sh
SYSROOT="sysroots/arm-linux-gnueabihf"
qemu-arm-static \
  "$SYSROOT/lib/arm-linux-gnueabihf/ld-linux-armhf.so.3" \
  --library-path "$SYSROOT/lib/arm-linux-gnueabihf:$SYSROOT/usr/lib/arm-linux-gnueabihf" \
  ./your_binary
```

This is more reliable than QEMU's `-L` flag (which is supposed to prefix all
library lookups but is inconsistent on some Linux hosts where `/lib -> /usr/lib`).

## Sysroot download details

| Target arch | Mirror | Release | Component |
|---|---|---|---|
| `amd64` | `ftp.debian.org/debian` | bookworm | main |
| `armhf` | `ftp.debian.org/debian` | bookworm | main |
| `armel` | `ftp.debian.org/debian` | bookworm | main |
| `arm64` | `ftp.debian.org/debian` | bookworm | main |
| `riscv64` | `ftp.ports.debian.org/debian-ports` | unstable | main |

The script fetches the `Packages.gz` index first, parses it with `awk` to find
the exact download URL of each package (avoiding version hard-coding), then
downloads and unpacks each `.deb` in order.

`.deb` archives are `ar(1)` archives containing a `data.tar.xz` (or `.zst`) with
the installed files.  The script uses:

```sh
ar x package.deb           # extracts debian-binary, control.tar.*, data.tar.*
tar -xf data.tar.xz -C $SYSROOT_DIR
```

No package manager or root access is required.

## Reusing an existing sysroot

If you already have a working sysroot (e.g. from a Yocto build, a Buildroot
output, or a previous run), point the script at it:

```sh
# Skip sysroot download entirely for a specific target
XCROSS_SYSROOT=/path/to/your/sysroot ./setup_cross_clang.sh armv7 --no-verify
```

Or set the variable in `.env`:

```sh
# .env
XCROSS_SYSROOT=/opt/poky/sysroots/cortexa9t2hf-neon-poky-linux-gnueabi
```
