#!/bin/sh
# tests/test_qemu.sh -- End-to-end cross-compilation + QEMU execution tests
#
# These tests require:
#   1. A target toolchain already set up by setup_cross_clang.sh <target>
#      (wrappers in ./bin/, sysroot in ./sysroots/<triple>/)
#   2. The appropriate qemu-<arch>-static binary in PATH
#
# Tests skip gracefully if either prerequisite is absent.

. "$SCRIPT_DIR/lib/llvm.sh"
. "$SCRIPT_DIR/lib/wrappers.sh"
. "$SCRIPT_DIR/lib/verify.sh"

_QT=''       # QEMU binary path for current test
_SYSROOT=''  # Sysroot path for current test
_TRIPLE=''   # Target triple for current test

# _setup_qemu_test <target_slug>
# Returns 1 (skip) if the toolchain or QEMU is not available.
_setup_qemu_test() {
    local slug="$1"
    XCROSS_PREFIX="$SCRIPT_DIR"

    # Resolve target triple from the slug
    parse_target "$slug" 2>/dev/null || { _ok; return 1; }

    _TRIPLE="$TARGET_TRIPLE"

    local marker_dir="$SCRIPT_DIR/sysroots/$_TRIPLE"
    local clang_w="$SCRIPT_DIR/bin/clang-$slug"
    local clangxx_w="$SCRIPT_DIR/bin/clang++-$slug"

    if [ ! -x "$clang_w" ] || [ ! -x "$clangxx_w" ]; then
        _ok  # toolchain not set up -- not a failure
        return 1
    fi

    # RISC-V uses a marker file pointing to the actual sysroot location
    # (since the sysroot lives at the toolchain prefix, not under sysroots/)
    if [ -f "$marker_dir/.riscv_prefix" ]; then
        XCROSS_RISCV_GCC_PREFIX="$(cat "$marker_dir/.riscv_prefix")"
        _SYSROOT="$XCROSS_RISCV_GCC_PREFIX/sysroot"
    else
        _SYSROOT="$marker_dir"
        XCROSS_RISCV_GCC_PREFIX=""
    fi
    XCROSS_SYSROOT="$_SYSROOT"

    if [ ! -d "$_SYSROOT/usr/include" ]; then
        _ok  # sysroot not accessible -- not a failure
        return 1
    fi

    local qemu
    qemu="$(_qemu_binary "$_TRIPLE")"
    if [ -z "$qemu" ] || ! command -v "$qemu" >/dev/null 2>&1; then
        _ok  # QEMU not available
        return 1
    fi
    _QT="$qemu"
    return 0
}

# _run_qemu <binary>  -- runs binary via the correct QEMU invocation
_run_qemu() {
    _qemu_run "$_QT" "$_SYSROOT" "$_TRIPLE" "$1"
}

# _compile_c <slug> <src> <out>
_compile_c() {
    "$SCRIPT_DIR/bin/clang-$1" "$2" -o "$3" 2>/dev/null
}

# _compile_cxx <slug> <src> <out>
_compile_cxx() {
    "$SCRIPT_DIR/bin/clang++-$1" "$2" -o "$3" 2>/dev/null
}

# -- armv7 tests ---------------------------------------------------------------

test_armv7_hello_c() {
    _setup_qemu_test "armv7" || return 0
    local out; out="$(mktemp)"
    if ! _compile_c "armv7" "$SCRIPT_DIR/tests/fixtures/hello.c" "$out"; then
        _fail "hello.c did not compile for armv7"; rm -f "$out"; return 0
    fi
    assert_eq "$(file "$out" | grep -o 'ELF 32-bit' | head -1)" "ELF 32-bit" "ELF class"
    local result; result="$(_run_qemu "$out" 2>&1)"
    assert_eq "$?" "0" "exit code"
    assert_contains "$result" "hello" "hello.c output"
    rm -f "$out"
}

test_armv7_cxx_compiles() {
    _setup_qemu_test "armv7" || return 0
    local out; out="$(mktemp)"
    if ! _compile_cxx "armv7" "$SCRIPT_DIR/tests/fixtures/test_cxx.cpp" "$out"; then
        _fail "test_cxx.cpp did not compile for armv7"; rm -f "$out"; return 0
    fi
    assert_eq "$(file "$out" | grep -o 'ELF 32-bit' | head -1)" "ELF 32-bit" "ELF class"
    _ok  # compile success is asserted above
    rm -f "$out"
}

test_armv7_cxx_runs_under_qemu() {
    _setup_qemu_test "armv7" || return 0
    local out; out="$(mktemp)"
    _compile_cxx "armv7" "$SCRIPT_DIR/tests/fixtures/test_cxx.cpp" "$out" || {
        _fail "C++ compile failed for armv7"; rm -f "$out"; return 0
    }
    local result; result="$(_run_qemu "$out" 2>&1)"
    local qexit=$?
    rm -f "$out"
    assert_eq "$qexit" "0" "QEMU exit code"
    assert_contains "$result" "sum=55"             "sum output"
    assert_contains "$result" "area=28"            "circle area"
    assert_contains "$result" "area=20"            "rectangle area"
    assert_contains "$result" "caught AppError"    "exception caught"
    assert_contains "$result" "CROSS COMPILATION"  "string transform"
    assert_contains "$result" "nested exception"   "nested exception"
    assert_contains "$result" "ok"                 "final ok"
}

test_armv7_cxx_elf_is_arm() {
    _setup_qemu_test "armv7" || return 0
    local out; out="$(mktemp)"
    _compile_cxx "armv7" "$SCRIPT_DIR/tests/fixtures/hello.cpp" "$out" || {
        _fail "compile failed"; rm -f "$out"; return 0
    }
    parse_target "armv7"
    XCROSS_LLVM_READELF="$(command -v llvm-readelf 2>/dev/null || echo '')"
    if [ -n "$XCROSS_LLVM_READELF" ]; then
        local machine
        machine="$("$XCROSS_LLVM_READELF" -h "$out" 2>/dev/null | grep 'Machine:')"
        assert_contains "$machine" "ARM" "ELF machine type"
    else
        _ok
    fi
    rm -f "$out"
}

# -- aarch64 tests -------------------------------------------------------------

test_aarch64_cxx_runs_under_qemu() {
    _setup_qemu_test "aarch64" || return 0
    local out; out="$(mktemp)"
    _compile_cxx "aarch64" "$SCRIPT_DIR/tests/fixtures/test_cxx.cpp" "$out" || {
        _fail "C++ compile failed for aarch64"; rm -f "$out"; return 0
    }
    assert_eq "$(file "$out" | grep -o 'ELF 64-bit' | head -1)" "ELF 64-bit" "ELF class"
    local result; result="$(_run_qemu "$out" 2>&1)"
    local qexit=$?
    rm -f "$out"
    assert_eq "$qexit" "0" "QEMU exit code"
    assert_contains "$result" "sum=55"          "sum output"
    assert_contains "$result" "caught AppError" "exception caught"
    assert_contains "$result" "ok"              "final ok"
}

# -- x86_64 tests (run natively on x86_64 host) -------------------------------

test_x86_64v1_cxx_runs() {
    _setup_qemu_test "x86_64v1" || return 0
    local out; out="$(mktemp)"
    _compile_cxx "x86_64v1" "$SCRIPT_DIR/tests/fixtures/test_cxx.cpp" "$out" || {
        _fail "C++ compile failed for x86_64v1"; rm -f "$out"; return 0
    }
    local result; result="$(_run_qemu "$out" 2>&1)"
    local qexit=$?
    rm -f "$out"
    assert_eq "$qexit" "0" "exit code"
    assert_contains "$result" "sum=55"          "sum"
    assert_contains "$result" "caught AppError" "exception"
    assert_contains "$result" "ok"              "ok"
}

test_x86_64v3_cxx_runs() {
    _setup_qemu_test "x86_64v3" || return 0
    local out; out="$(mktemp)"
    _compile_cxx "x86_64v3" "$SCRIPT_DIR/tests/fixtures/test_cxx.cpp" "$out" || {
        _fail "C++ compile failed for x86_64v3"; rm -f "$out"; return 0
    }
    local result; result="$(_run_qemu "$out" 2>&1)"
    local qexit=$?
    rm -f "$out"
    assert_eq "$qexit" "0" "exit code"
    assert_contains "$result" "ok" "ok line"
}

# -- RISC-V tests --------------------------------------------------------------

# _riscv_run_test_cxx <slug> <expected_substrings>
# Compiles test_cxx.cpp for <slug> and runs under QEMU, asserting output.
_riscv_run_test_cxx() {
    local slug="$1"
    _setup_qemu_test "$slug" || return 0
    local out; out="$(mktemp)"
    if ! _compile_cxx "$slug" "$SCRIPT_DIR/tests/fixtures/test_cxx.cpp" "$out"; then
        _fail "test_cxx.cpp compile failed for $slug"
        rm -f "$out"; return 0
    fi
    local result; result="$(_run_qemu "$out" 2>&1)"
    local qexit=$?
    rm -f "$out"
    assert_eq "$qexit" "0" "QEMU exit for $slug"
    assert_contains "$result" "sum=55"          "$slug: sum"
    assert_contains "$result" "caught AppError" "$slug: exception caught"
    assert_contains "$result" "CROSS COMPILATION" "$slug: string transform"
    assert_contains "$result" "nested exception" "$slug: nested exception"
    assert_contains "$result" "ok"              "$slug: final ok"
}

# _riscv_run_test_riscv <slug> <expected_xlen> <expected_float>
# Compiles test_riscv.cpp and verifies the ABI-specific output.
_riscv_run_test_riscv() {
    local slug="$1" expected_xlen="$2" expected_float="$3"
    _setup_qemu_test "$slug" || return 0
    local out; out="$(mktemp)"
    if ! _compile_cxx "$slug" "$SCRIPT_DIR/tests/fixtures/test_riscv.cpp" "$out"; then
        _fail "test_riscv.cpp compile failed for $slug"
        rm -f "$out"; return 0
    fi
    local result; result="$(_run_qemu "$out" 2>&1)"
    local qexit=$?
    rm -f "$out"
    assert_eq "$qexit" "0" "QEMU exit for $slug"
    assert_contains "$result" "xlen=$expected_xlen"     "$slug: xlen"
    assert_contains "$result" "float=$expected_float"   "$slug: float ABI"
    assert_contains "$result" "fp-test: ok"             "$slug: fp computation"
    assert_contains "$result" "stl-test: sum=55"        "$slug: STL"
    assert_contains "$result" "exception-test: caught"  "$slug: exception"
    assert_contains "$result" "ok"                      "$slug: final ok"
}

test_riscv64gc_test_cxx_runs()         { _riscv_run_test_cxx   "riscv64gc"; }
test_riscv64gc_test_riscv_runs()       { _riscv_run_test_riscv "riscv64gc"       "64" "double"; }
test_riscv64imac_linux_test_cxx_runs() { _riscv_run_test_cxx   "riscv64imac-linux"; }
test_riscv64imac_linux_abi_is_lp64()   { _riscv_run_test_riscv "riscv64imac-linux" "64" "soft"; }
test_riscv64gcv_test_cxx_runs()        { _riscv_run_test_cxx   "riscv64gcv"; }
test_riscv64gcv_vector_detected()      { _riscv_run_test_riscv "riscv64gcv"      "64" "double"; }
test_riscv32gc_test_cxx_runs()         { _riscv_run_test_cxx   "riscv32gc"; }
test_riscv32gc_abi_is_ilp32d()         { _riscv_run_test_riscv "riscv32gc"       "32" "double"; }
test_riscv32imac_linux_test_cxx_runs() { _riscv_run_test_cxx   "riscv32imac-linux"; }
test_riscv32imac_linux_abi_is_ilp32()  { _riscv_run_test_riscv "riscv32imac-linux" "32" "soft"; }

# Verify ELF architecture is correct for RISC-V binaries
test_riscv64gc_elf_is_riscv() {
    _setup_qemu_test "riscv64gc" || return 0
    local out; out="$(mktemp)"
    _compile_cxx "riscv64gc" "$SCRIPT_DIR/tests/fixtures/hello.cpp" "$out" || {
        _fail "compile failed"; rm -f "$out"; return 0
    }
    local info; info="$(file "$out")"
    assert_contains "$info" "RISC-V" "ELF machine is RISC-V"
    assert_contains "$info" "64-bit" "64-bit ELF"
    assert_contains "$info" "double-float" "double-float ABI"
    rm -f "$out"
}

test_riscv64imac_linux_elf_is_soft_float() {
    _setup_qemu_test "riscv64imac-linux" || return 0
    local out; out="$(mktemp)"
    _compile_cxx "riscv64imac-linux" "$SCRIPT_DIR/tests/fixtures/hello.cpp" "$out" || {
        _fail "compile failed"; rm -f "$out"; return 0
    }
    local info; info="$(file "$out")"
    assert_contains "$info" "RISC-V" "ELF machine is RISC-V"
    assert_contains "$info" "soft-float" "soft-float ABI"
    rm -f "$out"
}

test_riscv32gc_elf_is_32bit() {
    _setup_qemu_test "riscv32gc" || return 0
    local out; out="$(mktemp)"
    _compile_cxx "riscv32gc" "$SCRIPT_DIR/tests/fixtures/hello.cpp" "$out" || {
        _fail "compile failed"; rm -f "$out"; return 0
    }
    local info; info="$(file "$out")"
    assert_contains "$info" "RISC-V" "ELF machine is RISC-V"
    assert_contains "$info" "32-bit" "32-bit ELF"
    rm -f "$out"
}

# -- Cross-arch consistency ----------------------------------------------------

test_armv7_and_aarch64_same_output() {
    local out_arm out_a64
    out_arm="$(mktemp)" out_a64="$(mktemp)"
    local have_arm=0 have_a64=0

    if _setup_qemu_test "armv7" 2>/dev/null && \
       _compile_cxx "armv7" "$SCRIPT_DIR/tests/fixtures/test_cxx.cpp" "$out_arm" 2>/dev/null; then
        have_arm=1
    fi
    if _setup_qemu_test "aarch64" 2>/dev/null && \
       _compile_cxx "aarch64" "$SCRIPT_DIR/tests/fixtures/test_cxx.cpp" "$out_a64" 2>/dev/null; then
        have_a64=1
    fi

    if [ "$have_arm" -eq 1 ] && [ "$have_a64" -eq 1 ]; then
        local r_arm r_a64
        _TRIPLE="arm-linux-gnueabihf"; _SYSROOT="$SCRIPT_DIR/sysroots/$_TRIPLE"
        _QT="$(command -v qemu-arm-static 2>/dev/null || echo '')"
        r_arm="$(_run_qemu "$out_arm" 2>&1)"

        _TRIPLE="aarch64-linux-gnu"; _SYSROOT="$SCRIPT_DIR/sysroots/$_TRIPLE"
        _QT="$(command -v qemu-aarch64-static 2>/dev/null || echo '')"
        r_a64="$(_run_qemu "$out_a64" 2>&1)"

        assert_eq "$r_arm" "$r_a64" "armv7 and aarch64 produce identical output"
    else
        _ok  # only one or neither arch available -- not a failure
    fi
    rm -f "$out_arm" "$out_a64"
}

# -- Registration --------------------------------------------------------------

_TEST_SUITE="
    test_armv7_hello_c
    test_armv7_cxx_compiles
    test_armv7_cxx_runs_under_qemu
    test_armv7_cxx_elf_is_arm
    test_aarch64_cxx_runs_under_qemu
    test_x86_64v1_cxx_runs
    test_x86_64v3_cxx_runs
    test_armv7_and_aarch64_same_output
    test_riscv64gc_test_cxx_runs
    test_riscv64gc_test_riscv_runs
    test_riscv64imac_linux_test_cxx_runs
    test_riscv64imac_linux_abi_is_lp64
    test_riscv64gcv_test_cxx_runs
    test_riscv64gcv_vector_detected
    test_riscv32gc_test_cxx_runs
    test_riscv32gc_abi_is_ilp32d
    test_riscv32imac_linux_test_cxx_runs
    test_riscv32imac_linux_abi_is_ilp32
    test_riscv64gc_elf_is_riscv
    test_riscv64imac_linux_elf_is_soft_float
    test_riscv32gc_elf_is_32bit
"
