# Prerequisites

## Required software

| Tool | Minimum version | Purpose |
|---|---|---|
| `clang` + `clang++` | 16 | Cross-compiler |
| `ld.lld` | same as clang | Linker (cross-arch capable) |
| `llvm-ar`, `llvm-ranlib`, `llvm-objdump`, `llvm-readelf`, `llvm-strip`, `llvm-objcopy` | same as clang | Binutils replacements |
| `ar` (GNU binutils) | any | Unpacking `.deb` archives |
| `tar` | any | Extracting `.deb` data payloads |
| `gzip` | any | Decompressing Debian `Packages.gz` |
| `curl` or `wget` | any | Downloading packages |
| `python3` | 3.6+ | Symlink fixup (`lib/fix_symlinks.py`) |

### Optional (for QEMU verification)

| Tool | Purpose |
|---|---|
| `qemu-arm-static` | Run armv6/armv7 binaries on any host |
| `qemu-aarch64-static` | Run aarch64 binaries |
| `qemu-riscv64-static` | Run riscv64 Linux binaries (needs >= 7.0 for Vector) |
| `qemu-riscv32-static` | Run riscv32 Linux binaries |
| `qemu-x86_64-static` | Run x86_64 binaries (only needed cross-arch) |

### Optional (for RISC-V Linux sysroot from source)

If `$RISCV_GNU_TOOLCHAIN_PREFIX` is not set, the script builds
`riscv-gnu-toolchain` from source and requires:

| Tool | Purpose |
|---|---|
| `git` | Clone riscv-gnu-toolchain |
| `gcc` (host) | Build the toolchain itself |
| `make` | Build system |
| `bison`, `flex` | Generated parsers |
| `texinfo` | Documentation build |
| `gawk` | Build scripts |

### Optional (for bare-metal newlib)

| Tool | Purpose |
|---|---|
| `gcc` (host) | Build newlib's build tools |
| `make` | Build system |

---

## Installation per distribution

### Arch Linux

```sh
# Core (required)
sudo pacman -S clang lld llvm python binutils curl

# QEMU verification
sudo pacman -S qemu-user-static-binfmt

# RISC-V source build
sudo pacman -S gcc make bison flex texinfo gawk
```

### Ubuntu / Debian

```sh
# Core (required) -- install LLVM 18 from the official LLVM apt repository
# or use whatever version your distro ships (18+ recommended)
sudo apt-get install -y clang lld llvm binutils python3 curl

# For a specific LLVM version:
wget https://apt.llvm.org/llvm.sh
chmod +x llvm.sh && sudo ./llvm.sh 18
sudo apt-get install -y clang-18 lld-18 llvm-18
sudo update-alternatives --install /usr/bin/clang clang /usr/bin/clang-18 100
sudo update-alternatives --install /usr/bin/clang++ clang++ /usr/bin/clang++-18 100

# QEMU verification
sudo apt-get install -y qemu-user-static

# RISC-V source build
sudo apt-get install -y gcc make bison flex texinfo gawk libmpc-dev libgmp-dev libmpfr-dev
```

### Fedora / RHEL

```sh
# Core
sudo dnf install -y clang lld llvm python3 binutils curl

# QEMU verification
sudo dnf install -y qemu-user-static

# RISC-V source build
sudo dnf install -y gcc make bison flex texinfo gawk libmpc-devel gmp-devel mpfr-devel
```

### macOS (Homebrew)

```sh
# Core (macOS ships clang but it's Apple clang -- install LLVM from Homebrew
# for full cross-target support)
brew install llvm python3 curl lld

# Add to PATH (replace 19 with whatever version brew installed)
export PATH="$(brew --prefix llvm)/bin:$PATH"

# QEMU verification
brew install qemu
```

> **Note:** macOS support is best-effort. The wrappers and sysroot acquisition
> work, but QEMU user-mode emulation behaves differently on macOS.

### Nix / NixOS

```sh
nix develop github:your-org/setup-cross-clang
# or, inside a local clone:
nix develop
```

The flake's `devShells.default` provides all runtime and development
prerequisites. See `flake.nix` for the full package list.

---

## Disk space requirements

Space is consumed in two places: the sysroot (per target) and LLVM (once).

### Per-target sysroot

| Target family | Debian arch | Approximate size |
|---|---|---|
| x86_64 (any level) | amd64 | ~300 MB |
| armv6 / armel | armel | ~220 MB |
| armv6hf / armv7 | armhf | ~250 MB |
| aarch64 / armv8+ | arm64 | ~280 MB |
| RISC-V 64 Linux | riscv64 (ports) | ~280 MB |
| ARM bare-metal (any) | n/a (newlib) | ~40 MB |
| RISC-V bare-metal | n/a (newlib) | ~40 MB |

Sysroots are stored in `sysroots/<triple>/` inside the project. Multiple targets
sharing the same triple (e.g. `x86_64v1` and `x86_64v3`) reuse one sysroot.

### RISC-V Linux (source build)

If you don't already have a `riscv-gnu-toolchain` install:

| Step | Disk usage |
|---|---|
| Source clone (shallow) | ~2 GB |
| Build artefacts | ~5-8 GB |
| Installed toolchain | ~1.5 GB |
| Build artefacts can be deleted after install | saves ~5-8 GB |

Total peak: ~10 GB. Set `$RISCV_GNU_TOOLCHAIN_PREFIX` to skip this entirely
if you already have a riscv-gnu-toolchain installed.

### LLVM (if not already installed)

The script does not download LLVM tarballs -- it uses the system package manager.
If clang is already installed (which is typical on developer machines), no
additional LLVM space is needed.

A typical LLVM install via `apt` or `pacman`:

| Component | Approximate size |
|---|---|
| `clang` + `clang++` | ~60 MB |
| `lld` | ~40 MB |
| `llvm` tools (ar, objdump, ...) | ~200 MB |
| Total | ~300 MB |

---

## Network access

The script downloads from:

| Source | What | When |
|---|---|---|
| `ftp.debian.org/debian` | C/C++ sysroot packages | Always (glibc targets) |
| `ftp.ports.debian.org/debian-ports` | riscv64 sysroot | riscv64 Linux only |
| `sourceware.org/pub/newlib` | newlib source | Bare-metal targets |
| `github.com/riscv-collab/riscv-gnu-toolchain` | RISC-V toolchain source | riscv64 Linux, if no existing install |

All downloads go through the standard `curl` or `wget` already on your machine.
No custom tools or package managers are invoked. Override mirrors via `.env`
(see `.env.tmpl`).

---

## Checking your setup

```sh
# Verify clang is new enough
clang --version        # need major version >= 16

# Verify lld is present
ld.lld --version

# Verify LLVM tools
llvm-ar --version
llvm-readelf --version

# Verify ar (GNU binutils)
ar --version

# Verify Python 3
python3 --version

# Dry-run to see what would be installed (no downloads)
./setup_cross_clang.sh --dry-run armv7
```
