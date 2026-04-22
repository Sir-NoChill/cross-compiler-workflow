#!/bin/sh
# lib/target.sh -- Target string parsing
#
# Call parse_target <input> to set the TARGET_* variables below.
#
# Output variables:
#   TARGET_TRIPLE       Full LLVM target triple  (e.g. aarch64-linux-gnu)
#   TARGET_ARCH         Base architecture        (x86_64 | arm | aarch64 | riscv32 | riscv64)
#   TARGET_MARCH        -march= flag value       (empty = use compiler default)
#   TARGET_MABI         -mabi= flag value        (RISC-V; empty if unused)
#   TARGET_MFPU         -mfpu= flag value        (ARM 32-bit soft-float; empty if unused)
#   TARGET_FLOAT_ABI    -mfloat-abi= flag value  (ARM 32-bit; empty if unused)
#   TARGET_OS_FAMILY    linux-glibc | baremetal
#   TARGET_SYSROOT_TYPE debian | newlib | riscv-build
#   TARGET_DEBIAN_ARCH  Debian arch name for sysroot download (amd64|armhf|armel|arm64|riscv64)
#                       (empty for bare-metal targets)

_target_clear() {
    TARGET_TRIPLE=''
    TARGET_ARCH=''
    TARGET_MARCH=''
    TARGET_MABI=''
    TARGET_MFPU=''
    TARGET_FLOAT_ABI=''
    TARGET_OS_FAMILY=''
    TARGET_SYSROOT_TYPE=''
    TARGET_DEBIAN_ARCH=''
}

parse_target() {
    _target_clear
    local input="$1"
    [ -z "$input" ] && die "No target specified"

    case "$input" in

        # -- x86-64 microarchitecture levels ------------------------------
        x86_64|x86_64v1|x86_64-v1)
            TARGET_TRIPLE='x86_64-linux-gnu'
            TARGET_ARCH='x86_64'
            TARGET_MARCH='x86-64'
            TARGET_OS_FAMILY='linux-glibc'
            TARGET_SYSROOT_TYPE='debian'
            TARGET_DEBIAN_ARCH='amd64'
            ;;
        x86_64v2|x86_64-v2)
            TARGET_TRIPLE='x86_64-linux-gnu'
            TARGET_ARCH='x86_64'
            TARGET_MARCH='x86-64-v2'
            TARGET_OS_FAMILY='linux-glibc'
            TARGET_SYSROOT_TYPE='debian'
            TARGET_DEBIAN_ARCH='amd64'
            ;;
        x86_64v3|x86_64-v3)
            TARGET_TRIPLE='x86_64-linux-gnu'
            TARGET_ARCH='x86_64'
            TARGET_MARCH='x86-64-v3'
            TARGET_OS_FAMILY='linux-glibc'
            TARGET_SYSROOT_TYPE='debian'
            TARGET_DEBIAN_ARCH='amd64'
            ;;
        x86_64v4|x86_64-v4)
            TARGET_TRIPLE='x86_64-linux-gnu'
            TARGET_ARCH='x86_64'
            TARGET_MARCH='x86-64-v4'
            TARGET_OS_FAMILY='linux-glibc'
            TARGET_SYSROOT_TYPE='debian'
            TARGET_DEBIAN_ARCH='amd64'
            ;;

        # -- ARM application profile -- Linux hosted -----------------------
        armv6)
            TARGET_TRIPLE='arm-linux-gnueabi'
            TARGET_ARCH='arm'
            TARGET_MARCH='armv6'
            TARGET_FLOAT_ABI='soft'
            TARGET_OS_FAMILY='linux-glibc'
            TARGET_SYSROOT_TYPE='debian'
            TARGET_DEBIAN_ARCH='armel'
            ;;
        armv6hf)
            TARGET_TRIPLE='arm-linux-gnueabihf'
            TARGET_ARCH='arm'
            TARGET_MARCH='armv6'
            TARGET_MFPU='vfpv2'
            TARGET_FLOAT_ABI='hard'
            TARGET_OS_FAMILY='linux-glibc'
            TARGET_SYSROOT_TYPE='debian'
            TARGET_DEBIAN_ARCH='armhf'
            ;;
        armv7|armv7hf)
            TARGET_TRIPLE='arm-linux-gnueabihf'
            TARGET_ARCH='arm'
            TARGET_MARCH='armv7-a'
            TARGET_MFPU='neon-vfpv4'
            TARGET_FLOAT_ABI='hard'
            TARGET_OS_FAMILY='linux-glibc'
            TARGET_SYSROOT_TYPE='debian'
            TARGET_DEBIAN_ARCH='armhf'
            ;;
        # 64-bit ARM: aarch64 / armv8 baseline
        armv8|aarch64)
            TARGET_TRIPLE='aarch64-linux-gnu'
            TARGET_ARCH='aarch64'
            TARGET_MARCH=''
            TARGET_OS_FAMILY='linux-glibc'
            TARGET_SYSROOT_TYPE='debian'
            TARGET_DEBIAN_ARCH='arm64'
            ;;
        # 64-bit ARM: specific ISA versions
        armv8.1)
            TARGET_TRIPLE='aarch64-linux-gnu'; TARGET_ARCH='aarch64'
            TARGET_MARCH='armv8.1-a'
            TARGET_OS_FAMILY='linux-glibc'; TARGET_SYSROOT_TYPE='debian'; TARGET_DEBIAN_ARCH='arm64'
            ;;
        armv8.2)
            TARGET_TRIPLE='aarch64-linux-gnu'; TARGET_ARCH='aarch64'
            TARGET_MARCH='armv8.2-a'
            TARGET_OS_FAMILY='linux-glibc'; TARGET_SYSROOT_TYPE='debian'; TARGET_DEBIAN_ARCH='arm64'
            ;;
        armv8.3)
            TARGET_TRIPLE='aarch64-linux-gnu'; TARGET_ARCH='aarch64'
            TARGET_MARCH='armv8.3-a'
            TARGET_OS_FAMILY='linux-glibc'; TARGET_SYSROOT_TYPE='debian'; TARGET_DEBIAN_ARCH='arm64'
            ;;
        armv8.4)
            TARGET_TRIPLE='aarch64-linux-gnu'; TARGET_ARCH='aarch64'
            TARGET_MARCH='armv8.4-a'
            TARGET_OS_FAMILY='linux-glibc'; TARGET_SYSROOT_TYPE='debian'; TARGET_DEBIAN_ARCH='arm64'
            ;;
        armv8.5)
            TARGET_TRIPLE='aarch64-linux-gnu'; TARGET_ARCH='aarch64'
            TARGET_MARCH='armv8.5-a'
            TARGET_OS_FAMILY='linux-glibc'; TARGET_SYSROOT_TYPE='debian'; TARGET_DEBIAN_ARCH='arm64'
            ;;
        armv8.6)
            TARGET_TRIPLE='aarch64-linux-gnu'; TARGET_ARCH='aarch64'
            TARGET_MARCH='armv8.6-a'
            TARGET_OS_FAMILY='linux-glibc'; TARGET_SYSROOT_TYPE='debian'; TARGET_DEBIAN_ARCH='arm64'
            ;;
        armv8.7)
            TARGET_TRIPLE='aarch64-linux-gnu'; TARGET_ARCH='aarch64'
            TARGET_MARCH='armv8.7-a'
            TARGET_OS_FAMILY='linux-glibc'; TARGET_SYSROOT_TYPE='debian'; TARGET_DEBIAN_ARCH='arm64'
            ;;
        armv8.8)
            TARGET_TRIPLE='aarch64-linux-gnu'; TARGET_ARCH='aarch64'
            TARGET_MARCH='armv8.8-a'
            TARGET_OS_FAMILY='linux-glibc'; TARGET_SYSROOT_TYPE='debian'; TARGET_DEBIAN_ARCH='arm64'
            ;;
        armv8.9)
            TARGET_TRIPLE='aarch64-linux-gnu'; TARGET_ARCH='aarch64'
            TARGET_MARCH='armv8.9-a'
            TARGET_OS_FAMILY='linux-glibc'; TARGET_SYSROOT_TYPE='debian'; TARGET_DEBIAN_ARCH='arm64'
            ;;
        armv9)
            TARGET_TRIPLE='aarch64-linux-gnu'; TARGET_ARCH='aarch64'
            TARGET_MARCH='armv9-a'
            TARGET_OS_FAMILY='linux-glibc'; TARGET_SYSROOT_TYPE='debian'; TARGET_DEBIAN_ARCH='arm64'
            ;;
        armv9.1)
            TARGET_TRIPLE='aarch64-linux-gnu'; TARGET_ARCH='aarch64'
            TARGET_MARCH='armv9.1-a'
            TARGET_OS_FAMILY='linux-glibc'; TARGET_SYSROOT_TYPE='debian'; TARGET_DEBIAN_ARCH='arm64'
            ;;
        armv9.2)
            TARGET_TRIPLE='aarch64-linux-gnu'; TARGET_ARCH='aarch64'
            TARGET_MARCH='armv9.2-a'
            TARGET_OS_FAMILY='linux-glibc'; TARGET_SYSROOT_TYPE='debian'; TARGET_DEBIAN_ARCH='arm64'
            ;;
        armv9.3)
            TARGET_TRIPLE='aarch64-linux-gnu'; TARGET_ARCH='aarch64'
            TARGET_MARCH='armv9.3-a'
            TARGET_OS_FAMILY='linux-glibc'; TARGET_SYSROOT_TYPE='debian'; TARGET_DEBIAN_ARCH='arm64'
            ;;
        armv9.4)
            TARGET_TRIPLE='aarch64-linux-gnu'; TARGET_ARCH='aarch64'
            TARGET_MARCH='armv9.4-a'
            TARGET_OS_FAMILY='linux-glibc'; TARGET_SYSROOT_TYPE='debian'; TARGET_DEBIAN_ARCH='arm64'
            ;;

        # -- ARM microcontroller profile -- bare-metal (Cortex-M) ----------
        armv6m)
            TARGET_TRIPLE='arm-none-eabi'
            TARGET_ARCH='arm'
            TARGET_MARCH='armv6-m'
            TARGET_OS_FAMILY='baremetal'
            TARGET_SYSROOT_TYPE='newlib'
            ;;
        armv7m)
            TARGET_TRIPLE='arm-none-eabi'
            TARGET_ARCH='arm'
            TARGET_MARCH='armv7-m'
            TARGET_OS_FAMILY='baremetal'
            TARGET_SYSROOT_TYPE='newlib'
            ;;
        armv7em)
            TARGET_TRIPLE='arm-none-eabi'
            TARGET_ARCH='arm'
            TARGET_MARCH='armv7e-m+fp'
            TARGET_OS_FAMILY='baremetal'
            TARGET_SYSROOT_TYPE='newlib'
            ;;
        armv8m.main)
            TARGET_TRIPLE='arm-none-eabi'
            TARGET_ARCH='arm'
            TARGET_MARCH='armv8-m.main'
            TARGET_OS_FAMILY='baremetal'
            TARGET_SYSROOT_TYPE='newlib'
            ;;
        armv8.1m.main)
            TARGET_TRIPLE='arm-none-eabi'
            TARGET_ARCH='arm'
            TARGET_MARCH='armv8.1-m.main+mve'
            TARGET_OS_FAMILY='baremetal'
            TARGET_SYSROOT_TYPE='newlib'
            ;;

        # -- RISC-V Linux targets (64-bit) ---------------------------------
        # lp64d: double-float ABI -- the standard for most RV64 Linux distros
        riscv64|riscv64gc)
            TARGET_TRIPLE='riscv64-linux-gnu'
            TARGET_ARCH='riscv64'
            TARGET_MARCH='rv64gc'
            TARGET_MABI='lp64d'
            TARGET_OS_FAMILY='linux-glibc'
            TARGET_SYSROOT_TYPE='riscv-build'
            ;;
        # lp64d + Vector extension (RISC-V V 1.0)
        riscv64gcv|riscv64v)
            TARGET_TRIPLE='riscv64-linux-gnu'
            TARGET_ARCH='riscv64'
            TARGET_MARCH='rv64gcv'
            TARGET_MABI='lp64d'
            TARGET_OS_FAMILY='linux-glibc'
            TARGET_SYSROOT_TYPE='riscv-build'
            ;;
        # lp64: soft-float ABI for RV64 without hardware float (e.g. rv64imac CPUs)
        riscv64imac-linux)
            TARGET_TRIPLE='riscv64-linux-gnu'
            TARGET_ARCH='riscv64'
            TARGET_MARCH='rv64imac'
            TARGET_MABI='lp64'
            TARGET_OS_FAMILY='linux-glibc'
            TARGET_SYSROOT_TYPE='riscv-build'
            ;;

        # -- RISC-V Linux targets (32-bit) ---------------------------------
        # ilp32d: 32-bit double-float ABI
        riscv32gc|riscv32gc-linux)
            TARGET_TRIPLE='riscv32-linux-gnu'
            TARGET_ARCH='riscv32'
            TARGET_MARCH='rv32imafdc'
            TARGET_MABI='ilp32d'
            TARGET_OS_FAMILY='linux-glibc'
            TARGET_SYSROOT_TYPE='riscv-build'
            ;;
        # ilp32: 32-bit soft-float ABI
        riscv32imac-linux)
            TARGET_TRIPLE='riscv32-linux-gnu'
            TARGET_ARCH='riscv32'
            TARGET_MARCH='rv32imac'
            TARGET_MABI='ilp32'
            TARGET_OS_FAMILY='linux-glibc'
            TARGET_SYSROOT_TYPE='riscv-build'
            ;;

        # -- RISC-V bare-metal targets ------------------------------------
        riscv32imac)
            TARGET_TRIPLE='riscv32-unknown-elf'
            TARGET_ARCH='riscv32'
            TARGET_MARCH='rv32imac'
            TARGET_MABI='ilp32'
            TARGET_OS_FAMILY='baremetal'
            TARGET_SYSROOT_TYPE='newlib'
            ;;
        riscv32imafc)
            TARGET_TRIPLE='riscv32-unknown-elf'
            TARGET_ARCH='riscv32'
            TARGET_MARCH='rv32imafc'
            TARGET_MABI='ilp32f'
            TARGET_OS_FAMILY='baremetal'
            TARGET_SYSROOT_TYPE='newlib'
            ;;
        riscv32imafdc)
            TARGET_TRIPLE='riscv32-unknown-elf'
            TARGET_ARCH='riscv32'
            TARGET_MARCH='rv32imafdc'
            TARGET_MABI='ilp32d'
            TARGET_OS_FAMILY='baremetal'
            TARGET_SYSROOT_TYPE='newlib'
            ;;
        riscv64imac)
            TARGET_TRIPLE='riscv64-unknown-elf'
            TARGET_ARCH='riscv64'
            TARGET_MARCH='rv64imac'
            TARGET_MABI='lp64'
            TARGET_OS_FAMILY='baremetal'
            TARGET_SYSROOT_TYPE='newlib'
            ;;
        riscv64gc-elf)
            TARGET_TRIPLE='riscv64-unknown-elf'
            TARGET_ARCH='riscv64'
            TARGET_MARCH='rv64gc'
            TARGET_MABI='lp64d'
            TARGET_OS_FAMILY='baremetal'
            TARGET_SYSROOT_TYPE='newlib'
            ;;

        # -- RISC-V catch-all: unsupported variant ------------------------
        riscv*)
            die "Unsupported RISC-V target: '$input'

Supported RISC-V targets:
  Linux 64-bit:        riscv64, riscv64gc     (rv64gc,     lp64d)
                       riscv64gcv, riscv64v   (rv64gcv,    lp64d + Vector)
                       riscv64imac-linux       (rv64imac,   lp64  soft-float)
  Linux 32-bit:        riscv32gc              (rv32imafdc, ilp32d)
                       riscv32imac-linux       (rv32imac,   ilp32 soft-float)
  Bare-metal (32-bit): riscv32imac, riscv32imafc, riscv32imafdc
  Bare-metal (64-bit): riscv64imac, riscv64gc-elf

To add support for a new variant, extend parse_target() in lib/target.sh."
            ;;

        # -- Unknown target -----------------------------------------------
        *)
            die "Unknown target: '$input'
Run '$(basename "${0:-setup_cross_clang.sh}") --list' for supported targets."
            ;;
    esac
}

# print_target_summary -- log the resolved target variables
print_target_summary() {
    log_step "triple:      $TARGET_TRIPLE"
    log_step "arch:        $TARGET_ARCH"
    log_step "march:       ${TARGET_MARCH:-(compiler default)}"
    if [ -n "$TARGET_MABI" ];      then log_step "mabi:        $TARGET_MABI"; fi
    if [ -n "$TARGET_MFPU" ];      then log_step "mfpu:        $TARGET_MFPU"; fi
    if [ -n "$TARGET_FLOAT_ABI" ]; then log_step "float-abi:   $TARGET_FLOAT_ABI"; fi
    log_step "os-family:   $TARGET_OS_FAMILY"
    log_step "sysroot-src: $TARGET_SYSROOT_TYPE"
    if [ -n "$TARGET_DEBIAN_ARCH" ]; then log_step "deb-arch:    $TARGET_DEBIAN_ARCH"; fi
}

# target_extra_cflags -- print the arch-specific flags to embed in wrappers
target_extra_cflags() {
    local flags=''
    if [ -n "$TARGET_MARCH" ];     then flags="$flags -march=$TARGET_MARCH"; fi
    if [ -n "$TARGET_MABI" ];      then flags="$flags -mabi=$TARGET_MABI"; fi
    if [ -n "$TARGET_MFPU" ];      then flags="$flags -mfpu=$TARGET_MFPU"; fi
    if [ -n "$TARGET_FLOAT_ABI" ]; then flags="$flags -mfloat-abi=$TARGET_FLOAT_ABI"; fi
    printf '%s' "${flags# }"
}
