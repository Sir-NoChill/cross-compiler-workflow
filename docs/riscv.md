# RISC-V guide

RISC-V is the most complex target family in this project because:

1. **Pre-built glibc sysroots for RISC-V are not in Debian stable.** They live in
   Debian ports (unstable), and the package quality is lower than the stable
   archives. For reliable cross-compilation the script uses a
   `riscv-gnu-toolchain` install (existing or built from source) instead of
   `.deb` unpacking.
2. **RISC-V has a composable extension system.** The `-march` / `-mabi` pair
   determines the ABI, which selects which ABI-specific library subdirectory
   the linker and runtime use. A binary built for `lp64d` (double-float) is
   not compatible with a `lp64` (soft-float) sysroot.
3. **A single multilib toolchain serves multiple ABIs.** The `riscv-gnu-toolchain`
   build with `--enable-multilib` produces one sysroot with ABI-specific
   subdirectories (`lib64/lp64d`, `lib64/lp64`, `lib32/ilp32d`, `lib32/ilp32`),
   letting one install serve all supported targets.

---

## Supported targets

### Linux (glibc)

| Target string | Triple | `-march=` | `-mabi=` | Notes |
|---|---|---|---|---|
| `riscv64` / `riscv64gc` | `riscv64-linux-gnu` | `rv64gc` | `lp64d` | **Standard** RV64 Linux |
| `riscv64gcv` / `riscv64v` | `riscv64-linux-gnu` | `rv64gcv` | `lp64d` | + Vector extension |
| `riscv64imac-linux` | `riscv64-linux-gnu` | `rv64imac` | `lp64` | 64-bit soft-float |
| `riscv32gc` | `riscv32-linux-gnu` | `rv32imafdc` | `ilp32d` | 32-bit double-float |
| `riscv32imac-linux` | `riscv32-linux-gnu` | `rv32imac` | `ilp32` | 32-bit soft-float |

### Bare-metal (newlib)

| Target string | Triple | `-march=` | `-mabi=` |
|---|---|---|---|
| `riscv32imac` | `riscv32-unknown-elf` | `rv32imac` | `ilp32` |
| `riscv32imafc` | `riscv32-unknown-elf` | `rv32imafc` | `ilp32f` |
| `riscv32imafdc` | `riscv32-unknown-elf` | `rv32imafdc` | `ilp32d` |
| `riscv64imac` | `riscv64-unknown-elf` | `rv64imac` | `lp64` |
| `riscv64gc-elf` | `riscv64-unknown-elf` | `rv64gc` | `lp64d` |

---

## How RISC-V Linux setup differs from Debian-based targets

ARM / x86_64 targets use Debian `.deb` packages -> unpacked into
`sysroots/<triple>/`. The sysroot is self-contained: GCC runtime, C++ headers,
and the standard library all live inside it.

RISC-V Linux targets use a **riscv-gnu-toolchain install**, which has a
different layout:

```
$RISCV_GNU_TOOLCHAIN_PREFIX/
|--- bin/                                    # riscv64-unknown-linux-gnu-gcc, ...
|--- lib/gcc/riscv64-unknown-linux-gnu/<ver>/
|   |--- lib64/lp64d/                        # libgcc.a, libgcc_eh.a, crtbegin.o
|   |--- lib64/lp64/
|   |--- lib32/ilp32d/
|   `--- lib32/ilp32/
|--- riscv64-unknown-linux-gnu/
|   |--- include/c++/<ver>/                  # C++ standard headers
|   `--- lib64/lp64d/                        # libstdc++.so.6, libstdc++.a
|   `--- lib64/lp64/
|   `--- lib32/ilp32d/
|   `--- lib32/ilp32/
`--- sysroot/
    |--- etc/ld.so.conf.d/                   # glibc search paths
    |--- lib/                                # dynamic linkers for each ABI
    |   |--- ld-linux-riscv64-lp64d.so.1
    |   |--- ld-linux-riscv64-lp64.so.1
    |   |--- ld-linux-riscv32-ilp32d.so.1
    |   `--- ld-linux-riscv32-ilp32.so.1
    |--- lib64/lp64d/                        # libc.so.6, libm.so.6 for lp64d
    |--- lib64/lp64/                         # ...for lp64
    |--- lib32/ilp32d/
    |--- lib32/ilp32/
    `--- usr/
        |--- include/                        # C headers (shared across ABIs)
        `--- lib64/lp64d/                    # crt1.o, libc.so linker scripts
        `--- ...
```

The **GCC toolchain lives outside the sysroot** and the libraries are split
into ABI-specific subdirectories. This is why the RISC-V wrappers need:

- `--sysroot=<prefix>/sysroot` -- C headers and dynamic linker
- `--gcc-toolchain=<prefix>` -- base of the GCC installation
- `-B <prefix>/lib/gcc/.../lib64/lp64d` -- GCC runtime for the ABI (`crtbegin.o`)
- `-L <prefix>/lib/gcc/.../lib64/lp64d` -- `libgcc.a`, `libgcc_eh.a`
- `-L <prefix>/riscv64-unknown-linux-gnu/lib64/lp64d` -- `libstdc++.so`
- `-L <prefix>/sysroot/lib64/lp64d` -- dynamic libc
- `-L <prefix>/sysroot/usr/lib64/lp64d` -- static libc, linker scripts

All of this is generated automatically by `setup_cross_clang.sh`.

---

## Using an existing riscv-gnu-toolchain install

Set `RISCV_GNU_TOOLCHAIN_PREFIX` in `.env` (or your environment):

```sh
# .env
RISCV_GNU_TOOLCHAIN_PREFIX=/home/you/Code/Compilers/GCC/riscv-multilib-linux-install
```

Then:

```sh
./setup_cross_clang.sh riscv64gc          # standard 64-bit Linux
./setup_cross_clang.sh riscv64gcv         # + Vector
./setup_cross_clang.sh riscv64imac-linux  # soft-float 64-bit
./setup_cross_clang.sh riscv32gc          # 32-bit Linux
./setup_cross_clang.sh riscv32imac-linux  # 32-bit soft-float
```

The script validates the prefix by checking for:
- `<prefix>/sysroot/usr/include/`
- `<prefix>/sysroot/<abi>/libc.so.6` for the target's ABI
- `<prefix>/lib/gcc/*/` (any version)

If the prefix is valid but for a different ABI (e.g. lp64d-only install being
used for a lp64 target), the validation fails and the script falls back to
building from source.

### Search paths

If `RISCV_GNU_TOOLCHAIN_PREFIX` is unset, the script tries these well-known
locations before building from source:

1. `$HOME/Code/Compilers/GCC/riscv-multilib-linux-install`
2. `$HOME/riscv-gnu-toolchain`
3. `/opt/riscv`
4. `/usr/local/riscv`

### Marker file

After a successful discovery, the script writes
`sysroots/riscv64-linux-gnu/.riscv_prefix` (or `riscv32-linux-gnu/...`)
containing the absolute path to the toolchain prefix. Subsequent runs read
this marker file instead of re-discovering.

---

## Building riscv-gnu-toolchain from source

If no suitable install is found, the script clones and builds
`riscv-collab/riscv-gnu-toolchain`.

### Prerequisites

```sh
# Arch
sudo pacman -S gcc make bison flex texinfo gawk python3

# Ubuntu/Debian
sudo apt install -y gcc make bison flex texinfo gawk python3 \
    libmpc-dev libgmp-dev libmpfr-dev

# Fedora
sudo dnf install -y gcc make bison flex texinfo gawk python3 \
    libmpc-devel gmp-devel mpfr-devel
```

### Time and space

| Phase | Time | Disk |
|---|---|---|
| Shallow clone | 2-5 min | ~2 GB |
| Configure | < 1 min | negligible |
| `make linux -j$(nproc)` | 20-60 min | 5-8 GB (build tree) |
| Installed toolchain | -- | ~1.5 GB |
| **Peak total** | -- | **~10 GB** |

The build runs parallel to `nproc` cores. On a 16-core machine expect ~20 min;
on a 4-core machine expect ~60 min. Build artefacts under
`<prefix>/src/riscv-gnu-toolchain/build*` can be deleted after install to
reclaim 5-8 GB.

### Build configuration

The script uses `--enable-multilib` so the resulting toolchain serves all ABIs:

```sh
./configure \
    --prefix="<install-prefix>" \
    --with-arch="$TARGET_MARCH" \
    --with-abi="$TARGET_MABI" \
    --enable-multilib
make linux -j"$(nproc)"
```

The `--with-arch` and `--with-abi` set defaults; multilib variants are still
built for the other ABIs.

---

## Running RISC-V binaries under QEMU

### Dynamic linker selection

Each ABI has its own dynamic linker inside the sysroot:

| ABI | Dynamic linker |
|---|---|
| `lp64d` | `sysroot/lib/ld-linux-riscv64-lp64d.so.1` |
| `lp64` | `sysroot/lib/ld-linux-riscv64-lp64.so.1` |
| `ilp32d` | `sysroot/lib/ld-linux-riscv32-ilp32d.so.1` |
| `ilp32` | `sysroot/lib/ld-linux-riscv32-ilp32.so.1` |

### Library search path

The linker needs both the sysroot ABI directories **and** the cross-triple
lib dir (for `libstdc++.so.6`):

```
<sysroot>/<abi_dir>:<sysroot>/usr/<abi_dir>:<prefix>/riscv64-unknown-linux-gnu/<abi_dir>
```

For example, for `rv64gc`/`lp64d`:

```sh
SYSROOT=$RISCV_GNU_TOOLCHAIN_PREFIX/sysroot
LD=$SYSROOT/lib/ld-linux-riscv64-lp64d.so.1
LIB_PATH="$SYSROOT/lib64/lp64d:$SYSROOT/usr/lib64/lp64d:$RISCV_GNU_TOOLCHAIN_PREFIX/riscv64-unknown-linux-gnu/lib64/lp64d"

qemu-riscv64-static "$LD" --library-path "$LIB_PATH" ./your_binary
```

### QEMU vector support

For `rv64gcv` binaries (Vector extension), QEMU needs explicit CPU flags:

```sh
qemu-riscv64-static -cpu rv64,v=true,vlen=128 "$LD" --library-path "$LIB_PATH" ./binary
```

Without `v=true`, the binary will `SIGILL` on any vector instruction.

The script's `_qemu_run` helper (`lib/verify.sh`) detects the `v` extension
in `-march` and adds this flag automatically.

### QEMU binaries

| Target triple | QEMU binary |
|---|---|
| `riscv64-linux-gnu` | `qemu-riscv64-static` |
| `riscv32-linux-gnu` | `qemu-riscv32-static` |

Install on Arch: `pacman -S qemu-user-static-binfmt`
Install on Debian/Ubuntu: `apt install qemu-user-static`

---

## Compiler and runtime feature detection

The RISC-V toolchain sets preprocessor macros that reflect the selected
ISA extensions and ABI. `tests/fixtures/test_riscv.cpp` uses these:

| Macro | Meaning |
|---|---|
| `__riscv_xlen` | `32` or `64` (register width) |
| `__riscv_float_abi_double` | Defined if `-mabi=lp64d` or `-mabi=ilp32d` |
| `__riscv_float_abi_single` | Defined if `-mabi=lp64f` or `-mabi=ilp32f` |
| `__riscv_float_abi_soft` | Defined if `-mabi=lp64` or `-mabi=ilp32` |
| `__riscv_c` | Defined if `c` (compressed) extension enabled |
| `__riscv_v` / `__riscv_vector` | Defined if `v` (Vector) extension enabled |
| `__riscv_m` | Defined if `m` (multiply/divide) extension enabled |
| `__riscv_a` | Defined if `a` (atomic) extension enabled |

---

## Adding new RISC-V extension variants

The supported targets are enumerated explicitly in `parse_target()` in
`lib/target.sh`. Any `riscv*` input that does not match a known entry produces
an error listing the supported targets.

To add a new variant, add a case to `parse_target()`:

```sh
# Example: riscv64gc with bit-manipulation (B extension)
riscv64gcb)
    TARGET_TRIPLE='riscv64-linux-gnu'
    TARGET_ARCH='riscv64'
    TARGET_MARCH='rv64gcb'    # or rv64gc_zba_zbb_zbc
    TARGET_MABI='lp64d'
    TARGET_OS_FAMILY='linux-glibc'
    TARGET_SYSROOT_TYPE='riscv-build'
    ;;
```

Then add tests to `tests/test_parse_target.sh` and `tests/test_qemu.sh`.

**ABI rules:**

| XLEN | Float extensions | ABI |
|---|---|---|
| 32 | none | `ilp32` |
| 32 | `f` only | `ilp32f` |
| 32 | `d` (or `g`) | `ilp32d` |
| 64 | none | `lp64` |
| 64 | `f` only | `lp64f` |
| 64 | `d` (or `g`) | `lp64d` |

The multilib toolchain ships with `lp64d`, `lp64`, `ilp32d`, `ilp32` variants.
`lp64f` and `ilp32f` are not shipped by default but can be built with
`--enable-multilib` and a custom multilib configuration.

---

## Troubleshooting

### `unable to find library -lgcc`

Your `RISCV_GNU_TOOLCHAIN_PREFIX` install doesn't have the ABI-specific GCC
runtime. Check:

```sh
ls $RISCV_GNU_TOOLCHAIN_PREFIX/lib/gcc/riscv64-unknown-linux-gnu/*/lib64/
```

If `lp64` or `lp64d` subdirectories are missing, rebuild the toolchain with
`--enable-multilib`.

### `qemu: unknown option 'cpu rv64,v=true'`

Your `qemu-riscv64-static` is too old (< 7.0). Upgrade QEMU:

```sh
qemu-riscv64-static --version   # need >= 7.0 for Vector 1.0 support
```

### `Illegal instruction` at runtime

The binary was compiled for a higher ISA than QEMU (or the target hardware)
supports. For Vector binaries, ensure `-cpu rv64,v=true` is passed to QEMU.

### Sysroot validation fails for my existing install

The script checks for specific files (`sysroot/<abi>/libc.so.6`). If your
toolchain layout differs (e.g. Yocto SDK), set both variables manually:

```sh
# .env
XCROSS_SYSROOT=/opt/poky-riscv/sysroots/riscv64-poky-linux
RISCV_GNU_TOOLCHAIN_PREFIX=/opt/poky-riscv
```

And run `./setup_cross_clang.sh riscv64gc --no-verify` to skip the automatic
verification step.
