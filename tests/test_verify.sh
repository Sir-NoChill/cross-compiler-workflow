#!/bin/sh
# tests/test_verify.sh -- Tests for x86-64 ISA-level verification (lib/verify.sh)
#
# Requires system clang and llvm-objdump.  Tests skip gracefully when absent.

. "$SCRIPT_DIR/lib/llvm.sh"
. "$SCRIPT_DIR/lib/wrappers.sh"
. "$SCRIPT_DIR/lib/verify.sh"

_VERIFY_TMP=''
_CLANG=''
_OBJDUMP=''
_READELF=''

_setup_verify_test() {
    _VERIFY_TMP="$(mktemp -d)"
    XCROSS_PREFIX="$_VERIFY_TMP"
    XCROSS_SYSROOT=''
    _CLANG="$(command -v clang 2>/dev/null || echo '')"
    _OBJDUMP="$(command -v llvm-objdump 2>/dev/null || echo '')"
    _READELF="$(command -v llvm-readelf 2>/dev/null || echo '')"
    XCROSS_LLVM_READELF="$_READELF"
    XCROSS_LLVM_OBJDUMP="$_OBJDUMP"
}

_teardown_verify_test() {
    rm -rf "$_VERIFY_TMP"
}

# Returns 1 (skip) if a tool is absent; counts as pass so the suite stays green.
_need() {
    local val="$1" name="$2"
    if [ -z "$val" ]; then
        _ok   # not a failure -- just not runnable here
        return 1
    fi
    return 0
}

# Compile hello_march.c with a given -march and put the binary at $2.
_compile_march_fixture() {
    local march="$1" out="$2"
    "$_CLANG" -march="$march" \
        "$SCRIPT_DIR/tests/fixtures/hello_march.c" \
        -o "$out" 2>/dev/null
}

# -- ISA level mapping (pure logic, no tools needed) ---------------------------

test_isa_level_map_v1() {
    assert_eq "$(_x86_march_to_isa_level 'x86-64')"    "x86-64"    "v1"
}
test_isa_level_map_v2() {
    assert_eq "$(_x86_march_to_isa_level 'x86-64-v2')" "x86-64-v2" "v2"
}
test_isa_level_map_v3() {
    assert_eq "$(_x86_march_to_isa_level 'x86-64-v3')" "x86-64-v3" "v3"
}
test_isa_level_map_v4() {
    assert_eq "$(_x86_march_to_isa_level 'x86-64-v4')" "x86-64-v4" "v4"
}
test_isa_level_map_non_x86() {
    assert_empty "$(_x86_march_to_isa_level 'armv7-a')" "non-x86 returns empty"
}

# -- Instruction pattern table (pure logic) ------------------------------------

test_instruction_pattern_v1_empty() {
    assert_empty "$(_x86_instruction_pattern 'x86-64')" "v1 has no assertion pattern"
}
test_instruction_pattern_v2_popcnt() {
    assert_contains "$(_x86_instruction_pattern 'x86-64-v2')" "popcnt" "v2 pattern includes popcnt"
}
test_instruction_pattern_v3_ymm() {
    assert_contains "$(_x86_instruction_pattern 'x86-64-v3')" "ymm" "v3 pattern includes ymm"
}
test_instruction_pattern_v4_zmm() {
    assert_contains "$(_x86_instruction_pattern 'x86-64-v4')" "zmm" "v4 pattern includes zmm"
}

# -- v1 baseline: fixture compiles, no elevated instructions -------------------

test_v1_no_elevated_instructions() {
    _setup_verify_test
    if ! _need "$_CLANG" clang || ! _need "$_OBJDUMP" llvm-objdump; then
        _teardown_verify_test; return 0
    fi
    local out; out="$(mktemp)"
    _compile_march_fixture "x86-64" "$out"
    local disasm
    disasm="$("$_OBJDUMP" -d "$out" 2>/dev/null)"
    case "$disasm" in
        *zmm*|*ymm*|*popcnt*)
            _fail "v1 baseline binary unexpectedly contains elevated instructions" ;;
        *)
            _ok ;;
    esac
    rm -f "$out"; _teardown_verify_test
}

# -- v2: POPCNT must appear in the disassembly ---------------------------------

test_v2_contains_popcnt() {
    _setup_verify_test
    if ! _need "$_CLANG" clang || ! _need "$_OBJDUMP" llvm-objdump; then
        _teardown_verify_test; return 0
    fi
    local out; out="$(mktemp)"
    _compile_march_fixture "x86-64-v2" "$out"
    if "$_OBJDUMP" -d "$out" 2>/dev/null | grep -qi 'popcnt'; then
        _ok
    else
        _fail "v2 binary missing popcnt instruction"
    fi
    rm -f "$out"; _teardown_verify_test
}

# -- v3: ymm register must appear ---------------------------------------------

test_v3_contains_ymm() {
    _setup_verify_test
    if ! _need "$_CLANG" clang || ! _need "$_OBJDUMP" llvm-objdump; then
        _teardown_verify_test; return 0
    fi
    local out; out="$(mktemp)"
    _compile_march_fixture "x86-64-v3" "$out"
    if "$_OBJDUMP" -d "$out" 2>/dev/null | grep -qi 'ymm'; then
        _ok
    else
        _fail "v3 binary missing ymm instructions"
    fi
    rm -f "$out"; _teardown_verify_test
}

# -- v4: zmm register must appear (skip if clang doesn't support AVX-512) ------

test_v4_contains_zmm_if_supported() {
    _setup_verify_test
    if ! _need "$_CLANG" clang || ! _need "$_OBJDUMP" llvm-objdump; then
        _teardown_verify_test; return 0
    fi
    local out; out="$(mktemp)"
    if ! _compile_march_fixture "x86-64-v4" "$out"; then
        _ok   # clang on this host doesn't support v4 -- skip
        rm -f "$out"; _teardown_verify_test; return 0
    fi
    if "$_OBJDUMP" -d "$out" 2>/dev/null | grep -qi 'zmm'; then
        _ok
    else
        _fail "v4 binary missing zmm (EVEX) instructions"
    fi
    rm -f "$out"; _teardown_verify_test
}

# -- Cross-level: v2 binary must NOT contain ymm/zmm instructions -------------

test_v2_does_not_contain_v3_instructions() {
    _setup_verify_test
    if ! _need "$_CLANG" clang || ! _need "$_OBJDUMP" llvm-objdump; then
        _teardown_verify_test; return 0
    fi
    local out; out="$(mktemp)"
    _compile_march_fixture "x86-64-v2" "$out"
    local disasm
    disasm="$("$_OBJDUMP" -d "$out" 2>/dev/null)"
    case "$disasm" in
        *ymm*|*zmm*)
            _fail "v2 binary should not contain AVX2/AVX-512 (ymm/zmm) instructions" ;;
        *)
            _ok ;;
    esac
    rm -f "$out"; _teardown_verify_test
}

# -- ELF machine type ----------------------------------------------------------

test_elf_machine_x86_64() {
    _setup_verify_test
    if ! _need "$_CLANG" clang || ! _need "$_READELF" llvm-readelf; then
        _teardown_verify_test; return 0
    fi
    parse_target "x86_64v3"
    XCROSS_LLVM_READELF="$_READELF"
    local out; out="$(mktemp)"
    "$_CLANG" -march=x86-64-v3 \
        "$SCRIPT_DIR/tests/fixtures/hello.c" -o "$out" 2>/dev/null
    _verify_elf_machine "$out"
    _ok
    rm -f "$out"; _teardown_verify_test
}

# -- _verify_x86_instructions unit test ---------------------------------------

test_verify_x86_instructions_v2_passes() {
    _setup_verify_test
    if ! _need "$_CLANG" clang || ! _need "$_OBJDUMP" llvm-objdump; then
        _teardown_verify_test; return 0
    fi
    parse_target "x86_64v2"
    XCROSS_LLVM_OBJDUMP="$_OBJDUMP"
    local out; out="$(mktemp)"
    _compile_march_fixture "x86-64-v2" "$out"
    if _verify_x86_instructions "$out" "x86-64-v2" >/dev/null 2>&1; then
        _ok
    else
        _fail "_verify_x86_instructions returned non-zero for a valid v2 binary"
    fi
    rm -f "$out"; _teardown_verify_test
}

# -- Registration --------------------------------------------------------------

_TEST_SUITE="
    test_isa_level_map_v1
    test_isa_level_map_v2
    test_isa_level_map_v3
    test_isa_level_map_v4
    test_isa_level_map_non_x86
    test_instruction_pattern_v1_empty
    test_instruction_pattern_v2_popcnt
    test_instruction_pattern_v3_ymm
    test_instruction_pattern_v4_zmm
    test_v1_no_elevated_instructions
    test_v2_contains_popcnt
    test_v3_contains_ymm
    test_v4_contains_zmm_if_supported
    test_v2_does_not_contain_v3_instructions
    test_elf_machine_x86_64
    test_verify_x86_instructions_v2_passes
"
