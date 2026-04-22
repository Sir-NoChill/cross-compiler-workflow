# setup_cross_clang

A single shell script that installs a complete clang-based cross-compilation
toolchain for any supported Linux target.

```
./setup_cross_clang.sh armv7
./setup_cross_clang.sh aarch64
./setup_cross_clang.sh riscv64gc
./setup_cross_clang.sh x86_64v3
```

After running you get wrapper binaries (`clang-armv7`, `clang++-armv7`, `armv7-ar`,
...) and a CMake toolchain file -- all pointing at a self-contained sysroot inside the
project directory.

## What it does

Cross-compilation requires more than just a compiler flag. For each target this
script:

1. Locates or installs a suitable LLVM/clang (>= 16).
2. Downloads and unpacks a minimal Debian sysroot -- the C/C++ headers and
   libraries for the target architecture -- directly from Debian's package
   repositories, with no package manager or root required.
3. Emits thin shell wrappers (`bin/clang-<target>`, `bin/clang++-<target>`,
   `bin/<target>-ar`, ...) with the correct `--target`, `--sysroot`, `-march`, and
   linker flags already baked in.
4. Writes a CMake toolchain file (`cmake/<target>.cmake`).
5. Optionally verifies the toolchain by cross-compiling a test program and running
   it under QEMU.

Everything lands **adjacent to the script** so the whole tree is portable and
self-contained. Run `./setup_cross_clang.sh install` to symlink the wrappers into
`~/.bin`.

## Quick start

```sh
# Clone
git clone <repo> cross
cd cross

# Install prerequisites (see docs/prerequisites.md for all distros)
# Arch:
sudo pacman -S clang lld llvm python qemu-user-static-binfmt

# Set up a toolchain
./setup_cross_clang.sh armv7         # ARMv7 hard-float Linux
./setup_cross_clang.sh aarch64       # ARM64 Linux
./setup_cross_clang.sh x86_64v3      # x86-64 with AVX2

# Use it
clang-armv7   hello.c   -o hello_arm
clang++-armv7 hello.cpp -o hello_arm_cxx

# Test cross-compiled binary (requires qemu-arm-static)
qemu-arm-static sysroots/arm-linux-gnueabihf/lib/arm-linux-gnueabihf/ld-linux-armhf.so.3 \
  --library-path sysroots/arm-linux-gnueabihf/lib/arm-linux-gnueabihf:sysroots/arm-linux-gnueabihf/usr/lib/arm-linux-gnueabihf \
  ./hello_arm_cxx

# Add to PATH
./setup_cross_clang.sh install       # symlinks bin/* into ~/.bin
export PATH="$HOME/.bin:$PATH"
```

Or with Nix:

```sh
nix develop       # drops into a shell with all prerequisites
nix run . -- armv7
```

## Supported targets

| Input | Architecture | ABI | Sysroot source |
|---|---|---|---|
| `x86_64` / `x86_64v1` | x86-64 baseline | glibc | Debian bookworm amd64 |
| `x86_64v2` | x86-64 + SSE4.2/POPCNT | glibc | Debian bookworm amd64 |
| `x86_64v3` | x86-64 + AVX2/BMI2 | glibc | Debian bookworm amd64 |
| `x86_64v4` | x86-64 + AVX-512 | glibc | Debian bookworm amd64 |
| `armv6` | ARMv6 soft-float | glibc | Debian bookworm armel |
| `armv6hf` | ARMv6 hard-float | glibc | Debian bookworm armhf |
| `armv7` | ARMv7-A NEON | glibc | Debian bookworm armhf |
| `armv8` / `aarch64` | AArch64 baseline | glibc | Debian bookworm arm64 |
| `armv8.1` ... `armv9.4` | AArch64 + ISA version | glibc | Debian bookworm arm64 |
| `armv6m` | Cortex-M0 bare-metal | newlib | built from source |
| `armv7m` | Cortex-M3 bare-metal | newlib | built from source |
| `armv7em` | Cortex-M4/M7 bare-metal | newlib | built from source |
| `armv8m.main` | Cortex-M33 bare-metal | newlib | built from source |
| `armv8.1m.main` | Cortex-M55 bare-metal | newlib | built from source |
| `riscv64` / `riscv64gc` | RISC-V 64 Linux | glibc lp64d | riscv-gnu-toolchain |
| `riscv64gcv` / `riscv64v` | RISC-V 64 + Vector | glibc lp64d | riscv-gnu-toolchain |
| `riscv64imac-linux` | RISC-V 64 Linux | glibc lp64 (soft) | riscv-gnu-toolchain |
| `riscv32gc` / `riscv32gc-linux` | RISC-V 32 Linux | glibc ilp32d | riscv-gnu-toolchain |
| `riscv32imac-linux` | RISC-V 32 Linux | glibc ilp32 (soft) | riscv-gnu-toolchain |
| `riscv32imac` | RISC-V 32 bare-metal | newlib ilp32 | built from source |
| `riscv32imafc` | RISC-V 32 + float | newlib ilp32f | built from source |
| `riscv32imafdc` | RISC-V 32 + double | newlib ilp32d | built from source |
| `riscv64imac` | RISC-V 64 bare-metal | newlib lp64 | built from source |
| `riscv64gc-elf` | RISC-V 64 bare-metal | newlib lp64d | built from source |

Run `./setup_cross_clang.sh --list` for the full machine-readable list.

## Directory layout after setup

```
setup_cross_clang.sh          Entry point
.env.tmpl                     Configuration template (copy to .env to override)
lib/                          Internal modules (not user-facing)
bin/
  clang-armv7                 -> clang --target=arm-linux-gnueabihf --sysroot=... ...
  clang++-armv7
  armv7-ar / armv7-ld / ...
sysroots/
  arm-linux-gnueabihf/        Self-contained Debian sysroot (~250 MB)
    usr/include/              C and C++ headers
    usr/lib/arm-linux-gnueabihf/   libc, libstdc++, crt*.o
    lib/arm-linux-gnueabihf/       libc.so.6, ld-linux-armhf.so.3
cmake/
  armv7.cmake                 CMake toolchain file
tests/                        Test suite (run: bash tests/run_tests.sh)
docs/                         Extended documentation
```

## Environment variables

Copy `.env.tmpl` to `.env` and edit to override defaults:

| Variable | Default | Purpose |
|---|---|---|
| `XCROSS_PREFIX` | script directory | Root for `bin/`, `sysroots/`, `cmake/` |
| `XCROSS_LLVM_PREFIX` | (auto-detect) | Path to an existing LLVM install |
| `XCROSS_LLVM_MIN_VERSION` | `16` | Minimum acceptable clang major version |
| `XCROSS_DEBIAN_MIRROR` | `http://ftp.debian.org/debian` | Debian package mirror |
| `RISCV_GNU_TOOLCHAIN_PREFIX` | (auto-build) | Existing riscv-gnu-toolchain install |

## Running the tests

```sh
bash tests/run_tests.sh                  # all suites
bash tests/run_tests.sh test_parse_target.sh   # one suite
```

The QEMU tests (`test_qemu.sh`) automatically skip for any target whose toolchain
has not yet been set up.

## Further reading

- [How it works](docs/how-it-works.md) -- detailed walkthrough of each phase
- [Prerequisites](docs/prerequisites.md) -- per-distro install instructions and space requirements
- [Targets](docs/targets.md) -- full target reference with flags
- [Sysroots](docs/sysroots.md) -- deep dive on sysroot acquisition and structure
- [RISC-V guide](docs/riscv.md) -- RISC-V specifics and the `riscv-gnu-toolchain` build
- [Troubleshooting](docs/troubleshooting.md) -- common failures and fixes
