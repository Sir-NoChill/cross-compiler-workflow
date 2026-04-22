# Target reference

## x86-64 microarchitecture levels

All four levels produce binaries for the same `x86_64-linux-gnu` triple with the
same glibc ABI.  The level only controls which CPU instructions clang may emit.
A single sysroot (Debian bookworm amd64) covers all four.

| Target string | `-march=` | Instruction sets added | Minimum CPU |
|---|---|---|---|
| `x86_64` / `x86_64v1` | `x86-64` | SSE2 (baseline) | Pentium 4 / Opteron K8 |
| `x86_64v2` | `x86-64-v2` | + CMPXCHG16B, LAHF, POPCNT, SSE4.1, SSE4.2 | Nehalem / Barcelona |
| `x86_64v3` | `x86-64-v3` | + AVX, AVX2, BMI1, BMI2, F16C, FMA, MOVBE | Haswell / Excavator |
| `x86_64v4` | `x86-64-v4` | + AVX-512F/BW/CD/DQ/VL | Skylake-X / Zen 4 |

**Alias forms:** `x86_64-v2`, `x86_64-v3`, `x86_64-v4` (with dash) are also
accepted.

**Sysroot compatibility:** glibc is ABI-compatible across all levels.  An x86_64v4
binary dynamically linked against the Debian bookworm amd64 sysroot will run on
any x86_64v4 machine.

---

## ARM application profile (Linux hosted)

These targets produce dynamically linked ELF binaries for Linux systems running
glibc.  The sysroot comes from Debian bookworm.

| Target | Triple | `-march=` | `-mfpu=` | `-mfloat-abi=` | Deb arch |
|---|---|---|---|---|---|
| `armv6` | `arm-linux-gnueabi` | `armv6` | -- | `soft` | `armel` |
| `armv6hf` | `arm-linux-gnueabihf` | `armv6` | `vfpv2` | `hard` | `armhf` |
| `armv7` / `armv7hf` | `arm-linux-gnueabihf` | `armv7-a` | `neon-vfpv4` | `hard` | `armhf` |
| `armv8` / `aarch64` | `aarch64-linux-gnu` | *(default)* | -- | -- | `arm64` |
| `armv8.1` | `aarch64-linux-gnu` | `armv8.1-a` | -- | -- | `arm64` |
| `armv8.2` | `aarch64-linux-gnu` | `armv8.2-a` | -- | -- | `arm64` |
| `armv8.3` | `aarch64-linux-gnu` | `armv8.3-a` | -- | -- | `arm64` |
| `armv8.4` | `aarch64-linux-gnu` | `armv8.4-a` | -- | -- | `arm64` |
| `armv8.5` | `aarch64-linux-gnu` | `armv8.5-a` | -- | -- | `arm64` |
| `armv8.6` | `aarch64-linux-gnu` | `armv8.6-a` | -- | -- | `arm64` |
| `armv8.7` | `aarch64-linux-gnu` | `armv8.7-a` | -- | -- | `arm64` |
| `armv8.8` | `aarch64-linux-gnu` | `armv8.8-a` | -- | -- | `arm64` |
| `armv8.9` | `aarch64-linux-gnu` | `armv8.9-a` | -- | -- | `arm64` |
| `armv9` | `aarch64-linux-gnu` | `armv9-a` | -- | -- | `arm64` |
| `armv9.1` | `aarch64-linux-gnu` | `armv9.1-a` | -- | -- | `arm64` |
| `armv9.2` | `aarch64-linux-gnu` | `armv9.2-a` | -- | -- | `arm64` |
| `armv9.3` | `aarch64-linux-gnu` | `armv9.3-a` | -- | -- | `arm64` |
| `armv9.4` | `aarch64-linux-gnu` | `armv9.4-a` | -- | -- | `arm64` |

> **`armv8` vs `aarch64`**: these are identical -- both resolve to
> `aarch64-linux-gnu` with no explicit `-march` (clang uses the AArch64
> baseline).  Use `armv9` or a specific `armv8.X` to target a newer ISA version.

---

## ARM microcontroller profile (bare-metal)

These targets produce statically linked ELF binaries for Cortex-M
microcontrollers.  There is no OS, no dynamic linker, and no glibc -- the C
library is newlib.

| Target | Triple | `-march=` | Cortex-M series |
|---|---|---|---|
| `armv6m` | `arm-none-eabi` | `armv6-m` | Cortex-M0, M0+ |
| `armv7m` | `arm-none-eabi` | `armv7-m` | Cortex-M3 |
| `armv7em` | `arm-none-eabi` | `armv7e-m+fp` | Cortex-M4, M7 |
| `armv8m.main` | `arm-none-eabi` | `armv8-m.main` | Cortex-M33, M35P |
| `armv8.1m.main` | `arm-none-eabi` | `armv8.1-m.main+mve` | Cortex-M55 |

The newlib sysroot is built from source (~40 MB installed). The build uses the
cross-clang wrapper itself as the compiler, so clang must be available before
the bare-metal sysroot can be built.

---

## RISC-V

RISC-V targets are specified by width (32/64) and a sequence of extension letters.
The extension string is part of the architecture -- different extension sets produce
incompatible binaries.

### Linux targets (glibc)

| Target | Triple | `-march=` | `-mabi=` | Notes |
|---|---|---|---|---|
| `riscv64` / `riscv64gc` | `riscv64-linux-gnu` | `rv64gc` | `lp64d` | Standard 64-bit Linux |
| `riscv64gcv` / `riscv64v` | `riscv64-linux-gnu` | `rv64gcv` | `lp64d` | + Vector extension |
| `riscv64imac-linux` | `riscv64-linux-gnu` | `rv64imac` | `lp64` | 64-bit soft-float |
| `riscv32gc` / `riscv32gc-linux` | `riscv32-linux-gnu` | `rv32imafdc` | `ilp32d` | 32-bit double-float |
| `riscv32imac-linux` | `riscv32-linux-gnu` | `rv32imac` | `ilp32` | 32-bit soft-float |

`gc` is shorthand for `imafd_zicsr_zifencei` -- the standard full-featured ISA.

**Sysroot:** these targets use a **multilib `riscv-gnu-toolchain`** install.
The same install serves all four ABIs (`lp64d`, `lp64`, `ilp32d`, `ilp32`) via
ABI-specific subdirectories inside the sysroot. If you already have
`riscv-gnu-toolchain` installed, set `RISCV_GNU_TOOLCHAIN_PREFIX`; otherwise
the script builds it from source (~10 GB, 20-60 min).

See the [RISC-V guide](riscv.md) for the full multilib layout and how
clang finds ABI-specific libraries.

### Bare-metal targets (newlib)

| Target | Triple | `-march=` | `-mabi=` | Notes |
|---|---|---|---|---|
| `riscv32imac` | `riscv32-unknown-elf` | `rv32imac` | `ilp32` | Common 32-bit embedded |
| `riscv32imafc` | `riscv32-unknown-elf` | `rv32imafc` | `ilp32f` | + single-precision float |
| `riscv32imafdc` | `riscv32-unknown-elf` | `rv32imafdc` | `ilp32d` | + double-precision float |
| `riscv64imac` | `riscv64-unknown-elf` | `rv64imac` | `lp64` | 64-bit embedded, no float |
| `riscv64gc-elf` | `riscv64-unknown-elf` | `rv64gc` | `lp64d` | 64-bit bare-metal |

### Extension letter reference

| Letter | Extension | Description |
|---|---|---|
| `i` | I | Base integer ISA (always present) |
| `m` | M | Integer multiply/divide |
| `a` | A | Atomic operations |
| `f` | F | Single-precision floating-point |
| `d` | D | Double-precision floating-point (implies F) |
| `c` | C | Compressed 16-bit instructions |
| `g` | G | Alias for `imafd_zicsr_zifencei` |
| `v` | V | Vector extension (RISC-V V 1.0) |
| `b` | B | Bit manipulation (Zba, Zbb, Zbc) |
| `h` | H | Hypervisor extension |

**ABI rules:**
- Width 32 + no float -> `ilp32`
- Width 32 + `f` only -> `ilp32f`
- Width 32 + `d` (or `g`) -> `ilp32d`
- Width 64 + no float -> `lp64`
- Width 64 + `f` only -> `lp64f`
- Width 64 + `d` (or `g`) -> `lp64d`

**Unsupported RISC-V variants:** any input starting with `riscv` that is not in
the table above (e.g. `riscv32i`, `riscv64imafdc_zba`) will produce an error
listing the supported targets.  Add new entries to `parse_target()` in
`lib/target.sh` to extend support.

---

## Choosing between targets

| Use case | Recommended target |
|---|---|
| Raspberry Pi 1 / Zero | `armv6hf` |
| Raspberry Pi 2/3/4/5 | `armv7` (32-bit) or `aarch64` (64-bit) |
| Modern server (broad compatibility) | `x86_64v2` |
| Modern desktop / workstation | `x86_64v3` |
| HPC / AVX-512 workloads | `x86_64v4` |
| STM32 / nRF52 microcontroller | `armv7em` |
| Raspberry Pi Pico | `armv6m` |
| SiFive HiFive1 / other RISC-V MCU | `riscv32imac` |
| RISC-V Linux board (standard) | `riscv64gc` |
