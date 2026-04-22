# How it works

`setup_cross_clang.sh` sets up a complete cross-compilation toolchain by running
five sequential phases. This document walks through each phase so you understand
exactly what is being installed and why.

## Background: what makes cross-compilation hard

A cross-compiler needs three things beyond just the compiler binary:

1. **Target headers** -- the C/C++ standard library headers (`<stdio.h>`,
   `<vector>`, ...) written for the target architecture (e.g. ARM has different
   `bits/wordsize.h` from x86-64).

2. **Target libraries** -- the pre-built shared and static libraries the linker
   links against: `libc.so.6`, `libstdc++.so.6`, `libgcc_s.so.1`, `libc.a`, etc.
   These are *ARM* ELF files even though you are building on x86-64.

3. **Target CRT files** -- the C runtime startup objects (`crt1.o`, `crti.o`,
   `crtbegin.o`, ...) that are linked into every executable and must match the
   target's ABI.

Together, items 1-3 form the **sysroot** -- a miniature fake root filesystem that
contains the target's view of the world. clang's `--sysroot=<path>` flag makes
it look in that directory instead of the host `/`.

---

## Phase 1 -- Target resolution

`parse_target()` in `lib/target.sh` translates the human-readable target string
into a structured set of variables:

| Variable | Example | Meaning |
|---|---|---|
| `TARGET_TRIPLE` | `arm-linux-gnueabihf` | LLVM target triple |
| `TARGET_MARCH` | `armv7-a` | `-march=` flag |
| `TARGET_MFPU` | `neon-vfpv4` | `-mfpu=` flag (ARM 32-bit only) |
| `TARGET_FLOAT_ABI` | `hard` | `-mfloat-abi=` (ARM 32-bit only) |
| `TARGET_MABI` | `lp64d` | `-mabi=` flag (RISC-V only) |
| `TARGET_OS_FAMILY` | `linux-glibc` | Which sysroot type to acquire |
| `TARGET_DEBIAN_ARCH` | `armhf` | Debian package architecture name |

This is purely a string-parsing step -- no files are read or written.

---

## Phase 2 -- LLVM/clang detection

`detect_llvm()` in `lib/llvm.sh` searches for a suitable clang installation in
order:

1. `$XCROSS_LLVM_PREFIX/bin/clang` (if the env var is set)
2. `clang` in `$PATH`
3. Versioned `clang-XX` binaries in `$PATH` (tries 22 ... 16)
4. Falls back to the system package manager (`apt`, `pacman`, `dnf`, `brew`)

Minimum version is 16 (configurable via `XCROSS_LLVM_MIN_VERSION`). The script
records the paths of `clang`, `clang++`, `ld.lld`, `llvm-ar`, `llvm-readelf`,
etc. for use in later phases.

---

## Phase 3 -- Sysroot acquisition

This is the most involved phase. Behaviour depends on `TARGET_OS_FAMILY`:

### `linux-glibc` targets (x86-64, ARM, ARM64)

`sysroot_debian()` in `lib/sysroot/debian.sh`:

1. Fetches `Packages.gz` from a Debian mirror for the target architecture.
2. Parses the index to find the current download URLs for each required package.
3. Downloads and unpacks seven `.deb` archives into `sysroots/<triple>/`:

   | Package | Provides |
   |---|---|
   | `libc6` | `libc.so.6`, dynamic linker (`ld-linux-*.so`) |
   | `libc6-dev` | `crt1.o`, `crti.o`, `crtn.o`, `libc.a`, `libc.so` |
   | `linux-libc-dev` | Kernel headers (`linux/errno.h`, `asm/`, ...) |
   | `libgcc-s1` | `libgcc_s.so.1` (C++ exception unwinder runtime) |
   | `libgcc-N-dev` | `libgcc.a`, `libgcc_eh.a`, `libgcc_s.so` stub |
   | `libstdc++6` | `libstdc++.so.6` (C++ stdlib runtime) |
   | `libstdc++-N-dev` | C++ headers, `libstdc++.a`, `libstdc++.so` stub |

4. Runs `lib/fix_symlinks.py` to convert absolute symlinks to relative ones.
   Debian packages use absolute symlinks (e.g. `libm.so -> /lib/arch/libm-2.36.so`)
   which break when the directory is used as a `--sysroot`.

### `baremetal` targets (Cortex-M, RISC-V bare-metal)

`sysroot_newlib()` in `lib/sysroot/newlib.sh` downloads a newlib tarball and
builds it from source using the cross-clang itself as the compiler.
No OS, no dynamic linker -- just the C standard library.

### `riscv-build` targets (RISC-V Linux)

`sysroot_riscv_build()` in `lib/sysroot/riscv_build.sh`:

1. Checks `$RISCV_GNU_TOOLCHAIN_PREFIX` and a few well-known locations
   (`$HOME/Code/Compilers/GCC/riscv-multilib-linux-install`, `$HOME/riscv-gnu-toolchain`,
   `/opt/riscv`, `/usr/local/riscv`). If the install passes validation for the
   target ABI, records the prefix in `sysroots/<triple>/.riscv_prefix` and sets
   `XCROSS_SYSROOT` / `XCROSS_RISCV_GCC_PREFIX` to point at it directly (no copy).
2. Otherwise clones `riscv-collab/riscv-gnu-toolchain` from GitHub and runs
   `./configure --with-arch=<march> --with-abi=<mabi> --enable-multilib`
   followed by `make linux -j$(nproc)` to produce a multilib glibc toolchain.

See `docs/riscv.md` for the multilib sysroot layout and why RISC-V needs
per-ABI library search paths.

---

## Phase 4 -- Wrapper generation

`generate_wrappers()` in `lib/wrappers.sh` emits executable shell scripts in
`bin/`. Each wrapper is a single `exec` call with all the cross-compilation flags
already baked in:

```sh
#!/bin/sh
# xcross-wrapper: target=arm-linux-gnueabihf sysroot=... llvm=/usr/bin/clang
exec '/usr/bin/clang' \
  '--target=arm-linux-gnueabihf' \
  '--sysroot=/path/to/sysroot' \
  '-B/path/to/sysroot/usr/lib/gcc/arm-linux-gnueabihf/12' \
  '-L/path/to/sysroot/usr/lib/gcc/arm-linux-gnueabihf/12' \
  '-fuse-ld=lld' \
  '-march=armv7-a' \
  '-mfpu=neon-vfpv4' \
  '-mfloat-abi=hard' \
  "$@"
```

The `-B<dir>` and `-L<dir>` flags point at the GCC runtime directory.
For Debian-based sysroots this is inside the sysroot at
`usr/lib/gcc/<triple>/<ver>/`, discovered by `_find_gcc_dir()`.
For RISC-V Linux (multilib) it is *outside* the sysroot at
`<prefix>/lib/gcc/riscv64-unknown-linux-gnu/<ver>/<abi>/`, resolved via
`XCROSS_RISCV_GCC_PREFIX` and the ABI subdir.  These explicit flags are
needed because `lld` does not add those paths to its library search path
on `--sysroot` alone, and clang's `--gcc-toolchain` discovery does not
cover all layouts reliably.

For each target the following wrappers are created:

| Wrapper | Backed by |
|---|---|
| `clang-<target>` | `clang` |
| `clang++-<target>` | `clang++` |
| `<target>-ld` | `ld.lld` |
| `<target>-ar` | `llvm-ar` |
| `<target>-ranlib` | `llvm-ranlib` |
| `<target>-objcopy` | `llvm-objcopy` |
| `<target>-objdump` | `llvm-objdump` |
| `<target>-strip` | `llvm-strip` |
| `<target>-readelf` | `llvm-readelf` |

A CMake toolchain file is also written to `cmake/<target>.cmake`.

---

## Phase 5 -- Verification

`verify_toolchain()` in `lib/verify.sh` performs three checks:

**Check 1 -- C compilation**: compiles `tests/fixtures/hello.c` and verifies the
output ELF has the correct machine type.

**Check 2 -- x86-64 ISA level** (x86-64 targets only): compiles
`tests/fixtures/hello_march.c`, which uses inline assembly to force emission of
level-specific instructions (`popcnt` for v2, `ymm` for v3, `zmm` for v4).
`llvm-objdump -d` scans the disassembly for the characteristic mnemonic.

**Check 3 -- C++ runtime under QEMU** (Linux glibc targets + QEMU available):
compiles `tests/fixtures/test_cxx.cpp` and runs it via QEMU using the
`ld-linux-*.so` dynamic linker from the sysroot with `--library-path` pointing at
the sysroot's library directories.  The test exercises virtual dispatch,
`unique_ptr`, STL algorithms, exception hierarchy, and `std::throw_with_nested`.

---

## Why clang instead of a GCC cross-compiler

clang has first-class multi-target support built in: a single `clang` binary can
compile for any architecture it was built with support for.  Switching targets
is a flag change (`--target=<triple>`), not a separate binary.

A traditional GCC cross-compiler (`arm-linux-gnueabihf-gcc`) requires GCC to be
*compiled* for each target triple -- typically 30-60 minutes per target.  This
project avoids that entirely: the sysroot provides the target's runtime libraries,
and the host clang does the compilation.

The only piece that still needs to be "built for the target" is the GCC runtime
(`libgcc.a`), and that comes pre-built in the Debian `libgcc-N-dev` package.
