#!/bin/sh
# tests/test_wrappers.sh -- Tests for wrapper generation (lib/wrappers.sh)
# These tests do NOT require network access or a real sysroot.

. "$SCRIPT_DIR/lib/llvm.sh"
. "$SCRIPT_DIR/lib/wrappers.sh"

_WRAPPER_TMP=''

_setup_wrapper_test() {
    _WRAPPER_TMP="$(mktemp -d)"
    # Override XCROSS_PREFIX to a temp dir for this test
    XCROSS_PREFIX="$_WRAPPER_TMP"
    # Use real system clang paths (if available) or stubs
    if command -v clang >/dev/null 2>&1; then
        XCROSS_CLANG="$(command -v clang)"
        XCROSS_CLANGXX="$(command -v clang++ 2>/dev/null || echo "$XCROSS_CLANG++")"
        XCROSS_LLD="$(command -v ld.lld 2>/dev/null || echo '')"
        XCROSS_LLVM_AR="$(command -v llvm-ar 2>/dev/null || echo '')"
        XCROSS_LLVM_RANLIB="$(command -v llvm-ranlib 2>/dev/null || echo '')"
        XCROSS_LLVM_OBJCOPY="$(command -v llvm-objcopy 2>/dev/null || echo '')"
        XCROSS_LLVM_OBJDUMP="$(command -v llvm-objdump 2>/dev/null || echo '')"
        XCROSS_LLVM_STRIP="$(command -v llvm-strip 2>/dev/null || echo '')"
        XCROSS_LLVM_READELF="$(command -v llvm-readelf 2>/dev/null || echo '')"
    else
        XCROSS_CLANG='/usr/bin/clang'
        XCROSS_CLANGXX='/usr/bin/clang++'
        XCROSS_LLD='/usr/bin/ld.lld'
        XCROSS_LLVM_AR='/usr/bin/llvm-ar'
        XCROSS_LLVM_RANLIB='/usr/bin/llvm-ranlib'
        XCROSS_LLVM_OBJCOPY='/usr/bin/llvm-objcopy'
        XCROSS_LLVM_OBJDUMP='/usr/bin/llvm-objdump'
        XCROSS_LLVM_STRIP='/usr/bin/llvm-strip'
        XCROSS_LLVM_READELF='/usr/bin/llvm-readelf'
    fi
    XCROSS_SYSROOT=''  # no sysroot for wrapper content tests
}

_teardown_wrapper_test() {
    rm -rf "$_WRAPPER_TMP"
}

# -- Wrapper file existence and executability ----------------------------------

test_wrapper_clang_created() {
    _setup_wrapper_test
    parse_target "x86_64v3"
    XCROSS_SYSROOT="$_WRAPPER_TMP/sysroots/x86_64-linux-gnu"
    generate_wrappers "x86_64v3"
    assert_file_exists   "$_WRAPPER_TMP/bin/clang-x86_64v3"   "clang wrapper exists"
    assert_executable    "$_WRAPPER_TMP/bin/clang-x86_64v3"   "clang wrapper executable"
    assert_file_exists   "$_WRAPPER_TMP/bin/clang++-x86_64v3" "clang++ wrapper exists"
    assert_executable    "$_WRAPPER_TMP/bin/clang++-x86_64v3" "clang++ wrapper executable"
    _teardown_wrapper_test
}

test_wrapper_ld_created_when_lld_available() {
    _setup_wrapper_test
    parse_target "aarch64"
    XCROSS_LLD="$(command -v ld.lld 2>/dev/null || echo '/usr/bin/ld.lld')"
    XCROSS_SYSROOT=''
    generate_wrappers "aarch64"
    assert_file_exists "$_WRAPPER_TMP/bin/aarch64-ld" "ld wrapper exists"
    _teardown_wrapper_test
}

# -- Wrapper content: correct flags embedded -----------------------------------

test_wrapper_contains_target_flag() {
    _setup_wrapper_test
    parse_target "armv7"
    XCROSS_SYSROOT="$_WRAPPER_TMP/sysroots/arm-linux-gnueabihf"
    generate_wrappers "armv7"
    local content
    content="$(cat "$_WRAPPER_TMP/bin/clang-armv7")"
    assert_contains "$content" "--target=arm-linux-gnueabihf" "target flag"
    _teardown_wrapper_test
}

test_wrapper_contains_march() {
    _setup_wrapper_test
    parse_target "x86_64v4"
    XCROSS_SYSROOT=''
    generate_wrappers "x86_64v4"
    local content
    content="$(cat "$_WRAPPER_TMP/bin/clang-x86_64v4")"
    assert_contains "$content" "-march=x86-64-v4" "march flag"
    _teardown_wrapper_test
}

test_wrapper_contains_sysroot() {
    _setup_wrapper_test
    parse_target "aarch64"
    XCROSS_SYSROOT="/fake/sysroot/aarch64-linux-gnu"
    generate_wrappers "aarch64"
    local content
    content="$(cat "$_WRAPPER_TMP/bin/clang-aarch64")"
    assert_contains "$content" "--sysroot=/fake/sysroot/aarch64-linux-gnu" "sysroot flag"
    _teardown_wrapper_test
}

test_wrapper_arm_contains_float_flags() {
    _setup_wrapper_test
    parse_target "armv7"
    XCROSS_SYSROOT=''
    generate_wrappers "armv7"
    local content
    content="$(cat "$_WRAPPER_TMP/bin/clang-armv7")"
    assert_contains "$content" "-mfpu=neon-vfpv4"   "mfpu flag"
    assert_contains "$content" "-mfloat-abi=hard"   "float-abi flag"
    _teardown_wrapper_test
}

test_wrapper_riscv_contains_mabi() {
    _setup_wrapper_test
    parse_target "riscv32imac"
    XCROSS_SYSROOT=''
    generate_wrappers "riscv32imac"
    local content
    content="$(cat "$_WRAPPER_TMP/bin/clang-riscv32imac")"
    assert_contains "$content" "-march=rv32imac" "riscv march"
    assert_contains "$content" "-mabi=ilp32"     "riscv mabi"
    _teardown_wrapper_test
}

test_wrapper_aarch64_no_extra_flags() {
    _setup_wrapper_test
    parse_target "aarch64"
    XCROSS_SYSROOT=''
    XCROSS_LLD=''  # suppress lld flag for this test
    generate_wrappers "aarch64"
    local content
    content="$(cat "$_WRAPPER_TMP/bin/clang-aarch64")"
    # Bare aarch64 should not have -march or -mfpu in the wrapper
    case "$content" in
        *-march=*) _fail "unexpected -march in bare aarch64 wrapper" ;;
        *)         _ok ;;
    esac
    case "$content" in
        *-mfpu=*)  _fail "unexpected -mfpu in bare aarch64 wrapper" ;;
        *)         _ok ;;
    esac
    _teardown_wrapper_test
}

test_wrapper_header_comment() {
    _setup_wrapper_test
    parse_target "armv8.1"
    XCROSS_SYSROOT=''
    generate_wrappers "armv8.1"
    local first_line
    first_line="$(head -2 "$_WRAPPER_TMP/bin/clang-armv8.1" | tail -1)"
    assert_contains "$first_line" "xcross-wrapper:" "header comment present"
    assert_contains "$first_line" "target=aarch64-linux-gnu" "target in header"
    _teardown_wrapper_test
}

# -- CMake toolchain file ------------------------------------------------------

. "$SCRIPT_DIR/lib/cmake.sh"

test_cmake_file_created() {
    _setup_wrapper_test
    parse_target "x86_64v3"
    XCROSS_SYSROOT="/fake/sysroot"
    generate_cmake_toolchain "x86_64v3"
    assert_file_exists "$_WRAPPER_TMP/cmake/x86_64v3.cmake" "cmake file created"
    _teardown_wrapper_test
}

test_cmake_contains_triple() {
    _setup_wrapper_test
    parse_target "armv7"
    XCROSS_SYSROOT="/fake/sysroot"
    generate_cmake_toolchain "armv7"
    local content
    content="$(cat "$_WRAPPER_TMP/cmake/armv7.cmake")"
    assert_contains "$content" "arm-linux-gnueabihf" "triple in cmake file"
    assert_contains "$content" "CMAKE_SYSTEM_NAME Linux" "system name"
    _teardown_wrapper_test
}

test_cmake_baremetal_uses_generic() {
    _setup_wrapper_test
    parse_target "armv7em"
    XCROSS_SYSROOT=''
    generate_cmake_toolchain "armv7em"
    local content
    content="$(cat "$_WRAPPER_TMP/cmake/armv7em.cmake")"
    assert_contains "$content" "CMAKE_SYSTEM_NAME Generic" "Generic for baremetal"
    _teardown_wrapper_test
}

# -- Registration --------------------------------------------------------------

_TEST_SUITE="
    test_wrapper_clang_created
    test_wrapper_ld_created_when_lld_available
    test_wrapper_contains_target_flag
    test_wrapper_contains_march
    test_wrapper_contains_sysroot
    test_wrapper_arm_contains_float_flags
    test_wrapper_riscv_contains_mabi
    test_wrapper_aarch64_no_extra_flags
    test_wrapper_header_comment
    test_cmake_file_created
    test_cmake_contains_triple
    test_cmake_baremetal_uses_generic
"
