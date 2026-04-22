#!/bin/sh
# tests/test_parse_target.sh -- Unit tests for parse_target() in lib/target.sh

# -- x86-64 -------------------------------------------------------------------

test_x86_64_bare() {
    parse_target "x86_64"
    assert_eq "$TARGET_TRIPLE"       "x86_64-linux-gnu"   "triple"
    assert_eq "$TARGET_ARCH"         "x86_64"             "arch"
    assert_eq "$TARGET_MARCH"        "x86-64"             "march"
    assert_eq "$TARGET_OS_FAMILY"    "linux-glibc"        "os_family"
    assert_eq "$TARGET_SYSROOT_TYPE" "debian"             "sysroot_type"
    assert_eq "$TARGET_DEBIAN_ARCH"  "amd64"              "debian_arch"
    assert_empty "$TARGET_MABI"      "mabi"
}

test_x86_64v1_alias() {
    parse_target "x86_64v1"
    assert_eq "$TARGET_MARCH" "x86-64" "march"
    assert_eq "$TARGET_TRIPLE" "x86_64-linux-gnu" "triple"
}

test_x86_64_dash_v1_alias() {
    parse_target "x86_64-v1"
    assert_eq "$TARGET_MARCH" "x86-64" "march"
}

test_x86_64v2() {
    parse_target "x86_64v2"
    assert_eq "$TARGET_TRIPLE" "x86_64-linux-gnu" "triple"
    assert_eq "$TARGET_MARCH"  "x86-64-v2"        "march"
    assert_eq "$TARGET_DEBIAN_ARCH" "amd64"        "debian_arch"
}

test_x86_64v2_dash() {
    parse_target "x86_64-v2"
    assert_eq "$TARGET_MARCH" "x86-64-v2" "march"
}

test_x86_64v3() {
    parse_target "x86_64v3"
    assert_eq "$TARGET_MARCH"  "x86-64-v3"  "march"
    assert_eq "$TARGET_OS_FAMILY" "linux-glibc" "os_family"
}

test_x86_64v4() {
    parse_target "x86_64v4"
    assert_eq "$TARGET_MARCH"  "x86-64-v4"  "march"
    assert_eq "$TARGET_TRIPLE" "x86_64-linux-gnu" "triple"
}

# -- ARM application profile ---------------------------------------------------

test_armv6_soft() {
    parse_target "armv6"
    assert_eq "$TARGET_TRIPLE"       "arm-linux-gnueabi" "triple"
    assert_eq "$TARGET_ARCH"         "arm"               "arch"
    assert_eq "$TARGET_MARCH"        "armv6"             "march"
    assert_eq "$TARGET_FLOAT_ABI"    "soft"              "float_abi"
    assert_eq "$TARGET_OS_FAMILY"    "linux-glibc"       "os_family"
    assert_eq "$TARGET_SYSROOT_TYPE" "debian"            "sysroot_type"
    assert_eq "$TARGET_DEBIAN_ARCH"  "armel"             "debian_arch"
    assert_empty "$TARGET_MFPU"      "mfpu"
}

test_armv6hf() {
    parse_target "armv6hf"
    assert_eq "$TARGET_TRIPLE"    "arm-linux-gnueabihf" "triple"
    assert_eq "$TARGET_MARCH"     "armv6"               "march"
    assert_eq "$TARGET_MFPU"      "vfpv2"               "mfpu"
    assert_eq "$TARGET_FLOAT_ABI" "hard"                "float_abi"
    assert_eq "$TARGET_DEBIAN_ARCH" "armhf"             "debian_arch"
}

test_armv7() {
    parse_target "armv7"
    assert_eq "$TARGET_TRIPLE"    "arm-linux-gnueabihf" "triple"
    assert_eq "$TARGET_MARCH"     "armv7-a"             "march"
    assert_eq "$TARGET_MFPU"      "neon-vfpv4"          "mfpu"
    assert_eq "$TARGET_FLOAT_ABI" "hard"                "float_abi"
    assert_eq "$TARGET_DEBIAN_ARCH" "armhf"             "debian_arch"
}

test_armv7hf_alias() {
    parse_target "armv7hf"
    assert_eq "$TARGET_TRIPLE"      "arm-linux-gnueabihf" "triple"
    assert_eq "$TARGET_MARCH"       "armv7-a"             "march"
    assert_eq "$TARGET_DEBIAN_ARCH" "armhf"               "debian_arch"
}

test_armv8_baseline() {
    parse_target "armv8"
    assert_eq "$TARGET_TRIPLE"       "aarch64-linux-gnu" "triple"
    assert_eq "$TARGET_ARCH"         "aarch64"           "arch"
    assert_empty "$TARGET_MARCH"     "march (should be empty/default)"
    assert_eq "$TARGET_OS_FAMILY"    "linux-glibc"       "os_family"
    assert_eq "$TARGET_DEBIAN_ARCH"  "arm64"             "debian_arch"
}

test_aarch64_alias() {
    parse_target "aarch64"
    assert_eq "$TARGET_TRIPLE"      "aarch64-linux-gnu" "triple"
    assert_eq "$TARGET_ARCH"        "aarch64"           "arch"
    assert_eq "$TARGET_DEBIAN_ARCH" "arm64"             "debian_arch"
    assert_empty "$TARGET_MARCH"    "march"
}

test_armv8_1() {
    parse_target "armv8.1"
    assert_eq "$TARGET_TRIPLE" "aarch64-linux-gnu" "triple"
    assert_eq "$TARGET_MARCH"  "armv8.1-a"         "march"
}

test_armv8_5() {
    parse_target "armv8.5"
    assert_eq "$TARGET_MARCH" "armv8.5-a" "march"
}

test_armv9() {
    parse_target "armv9"
    assert_eq "$TARGET_TRIPLE" "aarch64-linux-gnu" "triple"
    assert_eq "$TARGET_MARCH"  "armv9-a"           "march"
}

test_armv9_2() {
    parse_target "armv9.2"
    assert_eq "$TARGET_MARCH" "armv9.2-a" "march"
}

# -- ARM bare-metal (Cortex-M) -------------------------------------------------

test_armv6m() {
    parse_target "armv6m"
    assert_eq "$TARGET_TRIPLE"       "arm-none-eabi" "triple"
    assert_eq "$TARGET_ARCH"         "arm"           "arch"
    assert_eq "$TARGET_MARCH"        "armv6-m"       "march"
    assert_eq "$TARGET_OS_FAMILY"    "baremetal"     "os_family"
    assert_eq "$TARGET_SYSROOT_TYPE" "newlib"        "sysroot_type"
    assert_empty "$TARGET_DEBIAN_ARCH" "debian_arch (should be empty)"
    assert_empty "$TARGET_MABI"      "mabi"
}

test_armv7m() {
    parse_target "armv7m"
    assert_eq "$TARGET_TRIPLE"  "arm-none-eabi" "triple"
    assert_eq "$TARGET_MARCH"   "armv7-m"       "march"
    assert_eq "$TARGET_OS_FAMILY" "baremetal"   "os_family"
}

test_armv7em() {
    parse_target "armv7em"
    assert_eq "$TARGET_TRIPLE" "arm-none-eabi" "triple"
    assert_eq "$TARGET_MARCH"  "armv7e-m+fp"  "march"
    assert_eq "$TARGET_OS_FAMILY" "baremetal" "os_family"
    assert_eq "$TARGET_SYSROOT_TYPE" "newlib" "sysroot_type"
}

test_armv8m_main() {
    parse_target "armv8m.main"
    assert_eq "$TARGET_MARCH" "armv8-m.main" "march"
    assert_eq "$TARGET_OS_FAMILY" "baremetal" "os_family"
}

test_armv8_1m_main() {
    parse_target "armv8.1m.main"
    assert_eq "$TARGET_MARCH"  "armv8.1-m.main+mve" "march"
    assert_eq "$TARGET_TRIPLE" "arm-none-eabi"       "triple"
}

# -- RISC-V Linux --------------------------------------------------------------

test_riscv64_bare() {
    parse_target "riscv64"
    assert_eq "$TARGET_TRIPLE"       "riscv64-linux-gnu" "triple"
    assert_eq "$TARGET_ARCH"         "riscv64"           "arch"
    assert_eq "$TARGET_MARCH"        "rv64gc"            "march"
    assert_eq "$TARGET_MABI"         "lp64d"             "mabi"
    assert_eq "$TARGET_OS_FAMILY"    "linux-glibc"       "os_family"
    assert_eq "$TARGET_SYSROOT_TYPE" "riscv-build"       "sysroot_type"
    assert_empty "$TARGET_DEBIAN_ARCH" "debian_arch"
}

test_riscv64gc_alias() {
    parse_target "riscv64gc"
    assert_eq "$TARGET_TRIPLE" "riscv64-linux-gnu" "triple"
    assert_eq "$TARGET_MARCH"  "rv64gc"            "march"
    assert_eq "$TARGET_MABI"   "lp64d"             "mabi"
}

test_riscv64gcv() {
    parse_target "riscv64gcv"
    assert_eq "$TARGET_MARCH" "rv64gcv" "march"
    assert_eq "$TARGET_MABI"  "lp64d"  "mabi"
    assert_eq "$TARGET_SYSROOT_TYPE" "riscv-build" "sysroot_type"
}

test_riscv64v_alias() {
    parse_target "riscv64v"
    assert_eq "$TARGET_MARCH" "rv64gcv" "march"
}

test_riscv64imac_linux() {
    parse_target "riscv64imac-linux"
    assert_eq "$TARGET_TRIPLE"       "riscv64-linux-gnu" "triple"
    assert_eq "$TARGET_ARCH"         "riscv64"           "arch"
    assert_eq "$TARGET_MARCH"        "rv64imac"          "march"
    assert_eq "$TARGET_MABI"         "lp64"              "mabi"
    assert_eq "$TARGET_OS_FAMILY"    "linux-glibc"       "os_family"
    assert_eq "$TARGET_SYSROOT_TYPE" "riscv-build"       "sysroot_type"
}

test_riscv32gc() {
    parse_target "riscv32gc"
    assert_eq "$TARGET_TRIPLE"       "riscv32-linux-gnu" "triple"
    assert_eq "$TARGET_ARCH"         "riscv32"           "arch"
    assert_eq "$TARGET_MARCH"        "rv32imafdc"        "march"
    assert_eq "$TARGET_MABI"         "ilp32d"            "mabi"
    assert_eq "$TARGET_OS_FAMILY"    "linux-glibc"       "os_family"
    assert_eq "$TARGET_SYSROOT_TYPE" "riscv-build"       "sysroot_type"
}

test_riscv32gc_alias() {
    parse_target "riscv32gc-linux"
    assert_eq "$TARGET_TRIPLE" "riscv32-linux-gnu" "triple"
    assert_eq "$TARGET_MARCH"  "rv32imafdc"        "march"
    assert_eq "$TARGET_MABI"   "ilp32d"            "mabi"
}

test_riscv32imac_linux() {
    parse_target "riscv32imac-linux"
    assert_eq "$TARGET_TRIPLE"       "riscv32-linux-gnu" "triple"
    assert_eq "$TARGET_ARCH"         "riscv32"           "arch"
    assert_eq "$TARGET_MARCH"        "rv32imac"          "march"
    assert_eq "$TARGET_MABI"         "ilp32"             "mabi"
    assert_eq "$TARGET_OS_FAMILY"    "linux-glibc"       "os_family"
    assert_eq "$TARGET_SYSROOT_TYPE" "riscv-build"       "sysroot_type"
}

# -- RISC-V bare-metal ---------------------------------------------------------

test_riscv32imac() {
    parse_target "riscv32imac"
    assert_eq "$TARGET_TRIPLE"       "riscv32-unknown-elf" "triple"
    assert_eq "$TARGET_ARCH"         "riscv32"             "arch"
    assert_eq "$TARGET_MARCH"        "rv32imac"            "march"
    assert_eq "$TARGET_MABI"         "ilp32"               "mabi"
    assert_eq "$TARGET_OS_FAMILY"    "baremetal"           "os_family"
    assert_eq "$TARGET_SYSROOT_TYPE" "newlib"              "sysroot_type"
}

test_riscv32imafc() {
    parse_target "riscv32imafc"
    assert_eq "$TARGET_TRIPLE" "riscv32-unknown-elf" "triple"
    assert_eq "$TARGET_MARCH"  "rv32imafc"           "march"
    assert_eq "$TARGET_MABI"   "ilp32f"              "mabi"
}

test_riscv32imafdc() {
    parse_target "riscv32imafdc"
    assert_eq "$TARGET_MARCH" "rv32imafdc" "march"
    assert_eq "$TARGET_MABI"  "ilp32d"    "mabi"
}

test_riscv64imac() {
    parse_target "riscv64imac"
    assert_eq "$TARGET_TRIPLE" "riscv64-unknown-elf" "triple"
    assert_eq "$TARGET_MARCH"  "rv64imac"            "march"
    assert_eq "$TARGET_MABI"   "lp64"                "mabi"
    assert_eq "$TARGET_OS_FAMILY" "baremetal"        "os_family"
}

test_riscv64gc_elf() {
    parse_target "riscv64gc-elf"
    assert_eq "$TARGET_TRIPLE" "riscv64-unknown-elf" "triple"
    assert_eq "$TARGET_MARCH"  "rv64gc"              "march"
    assert_eq "$TARGET_MABI"   "lp64d"               "mabi"
    assert_eq "$TARGET_OS_FAMILY" "baremetal"        "os_family"
}

# -- target_extra_cflags -------------------------------------------------------

test_cflags_x86_64v3() {
    parse_target "x86_64v3"
    assert_eq "$(target_extra_cflags)" "-march=x86-64-v3" "cflags"
}

test_cflags_armv7() {
    parse_target "armv7"
    local flags
    flags="$(target_extra_cflags)"
    assert_contains "$flags" "-march=armv7-a"       "march in cflags"
    assert_contains "$flags" "-mfpu=neon-vfpv4"     "mfpu in cflags"
    assert_contains "$flags" "-mfloat-abi=hard"     "float-abi in cflags"
}

test_cflags_riscv32imac() {
    parse_target "riscv32imac"
    local flags
    flags="$(target_extra_cflags)"
    assert_contains "$flags" "-march=rv32imac" "march in cflags"
    assert_contains "$flags" "-mabi=ilp32"     "mabi in cflags"
}

test_cflags_aarch64_empty() {
    parse_target "aarch64"
    # aarch64 baseline has no extra flags
    assert_empty "$(target_extra_cflags)" "cflags should be empty for bare aarch64"
}

# -- Error cases ---------------------------------------------------------------

test_error_unsupported_riscv() {
    # riscv32i is not in the supported list; parse_target should exit non-zero
    assert_exits_nonzero sh -c \
        ". '$SCRIPT_DIR/lib/common.sh'; . '$SCRIPT_DIR/lib/target.sh'; parse_target riscv32i"
}

test_error_riscv_custom_ext() {
    assert_exits_nonzero sh -c \
        ". '$SCRIPT_DIR/lib/common.sh'; . '$SCRIPT_DIR/lib/target.sh'; parse_target riscv64imafdc_zba"
}

test_error_unknown_target() {
    assert_exits_nonzero sh -c \
        ". '$SCRIPT_DIR/lib/common.sh'; . '$SCRIPT_DIR/lib/target.sh'; parse_target mips64el"
}

test_error_empty_target() {
    assert_exits_nonzero sh -c \
        ". '$SCRIPT_DIR/lib/common.sh'; . '$SCRIPT_DIR/lib/target.sh'; parse_target ''"
}

# -- Registration --------------------------------------------------------------

_TEST_SUITE="
    test_x86_64_bare
    test_x86_64v1_alias
    test_x86_64_dash_v1_alias
    test_x86_64v2
    test_x86_64v2_dash
    test_x86_64v3
    test_x86_64v4
    test_armv6_soft
    test_armv6hf
    test_armv7
    test_armv7hf_alias
    test_armv8_baseline
    test_aarch64_alias
    test_armv8_1
    test_armv8_5
    test_armv9
    test_armv9_2
    test_armv6m
    test_armv7m
    test_armv7em
    test_armv8m_main
    test_armv8_1m_main
    test_riscv64_bare
    test_riscv64gc_alias
    test_riscv64gcv
    test_riscv64v_alias
    test_riscv64imac_linux
    test_riscv32gc
    test_riscv32gc_alias
    test_riscv32imac_linux
    test_riscv32imac
    test_riscv32imafc
    test_riscv32imafdc
    test_riscv64imac
    test_riscv64gc_elf
    test_cflags_x86_64v3
    test_cflags_armv7
    test_cflags_riscv32imac
    test_cflags_aarch64_empty
    test_error_unsupported_riscv
    test_error_riscv_custom_ext
    test_error_unknown_target
    test_error_empty_target
"
