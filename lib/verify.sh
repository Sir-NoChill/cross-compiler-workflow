#!/bin/sh
# lib/verify.sh -- Compile test programs for the target and inspect the output

# -- ELF machine type ----------------------------------------------------------

_elf_machine() {
    case "$1" in
        x86_64)  echo "Advanced Micro Devices X86-64" ;;
        aarch64) echo "AArch64" ;;
        arm)     echo "ARM" ;;
        riscv32) echo "RISC-V" ;;
        riscv64) echo "RISC-V" ;;
        *)       echo "" ;;
    esac
}

_verify_elf_machine() {
    local binary="$1"
    if [ -z "${XCROSS_LLVM_READELF:-}" ] || [ ! -x "$XCROSS_LLVM_READELF" ]; then
        return 0
    fi
    local machine_line expected
    machine_line="$("$XCROSS_LLVM_READELF" -h "$binary" 2>/dev/null | grep 'Machine:')"
    expected="$(_elf_machine "$TARGET_ARCH")"
    if [ -z "$expected" ]; then
        log_step "ELF Machine: $machine_line"
        return 0
    fi
    case "$machine_line" in
        *"$expected"*)
            log_ok "ELF machine type: $machine_line" ;;
        *)
            log_warn "Unexpected ELF machine: got '$machine_line', expected '$expected'"
            return 1
            ;;
    esac
}

# -- x86-64 ISA level checks ---------------------------------------------------

_x86_march_to_isa_level() {
    case "$1" in
        x86-64)    echo "x86-64" ;;
        x86-64-v2) echo "x86-64-v2" ;;
        x86-64-v3) echo "x86-64-v3" ;;
        x86-64-v4) echo "x86-64-v4" ;;
        *)         echo "" ;;
    esac
}

_x86_instruction_pattern() {
    case "$1" in
        x86-64-v4) echo "zmm|vpxord|evex" ;;
        x86-64-v3) echo "ymm|vpxor[[:space:]]|vpaddq" ;;
        x86-64-v2) echo "popcnt|crc32|pcmp" ;;
        x86-64)    echo "" ;;
        *)         echo "" ;;
    esac
}

_verify_x86_instructions() {
    local binary="$1" march="$2"
    local pattern
    pattern="$(_x86_instruction_pattern "$march")"
    if [ -z "$pattern" ]; then return 0; fi
    if [ -z "${XCROSS_LLVM_OBJDUMP:-}" ] || [ ! -x "$XCROSS_LLVM_OBJDUMP" ]; then
        log_warn "llvm-objdump not available; skipping ISA instruction check"
        return 0
    fi
    if "$XCROSS_LLVM_OBJDUMP" -d "$binary" 2>/dev/null | grep -qiE "$pattern"; then
        log_ok "ISA instruction check: found /$pattern/ for $march"
    else
        log_warn "ISA instruction check FAILED: no /$pattern/ found for $march"
        return 1
    fi
}

_verify_x86_isa_note() {
    local binary="$1" march="$2"
    if [ -z "${XCROSS_LLVM_READELF:-}" ] || [ ! -x "$XCROSS_LLVM_READELF" ]; then return 0; fi
    local expected_level
    expected_level="$(_x86_march_to_isa_level "$march")"
    [ -z "$expected_level" ] && return 0
    local notes
    notes="$("$XCROSS_LLVM_READELF" -n "$binary" 2>/dev/null)"
    case "$notes" in
        *"$expected_level"*)
            log_ok "GNU property ISA note: $expected_level" ;;
        *)
            log_step "GNU property note: baseline (informational -- LLVM 22 does not update this note)" ;;
    esac
}

_verify_x86_march() {
    local target_slug="$1" march="$2"
    local wrapper="$XCROSS_PREFIX/bin/clang-$target_slug"
    local fixture="$SCRIPT_DIR/tests/fixtures/hello_march.c"
    local out
    out="$(mktemp)"
    log_step "Compiling hello_march.c for $march (ISA-level check)..."
    if ! "$wrapper" "$fixture" -o "$out" 2>/dev/null; then
        rm -f "$out"
        log_warn "hello_march.c did not compile for $march; skipping ISA check"
        return 0
    fi
    _verify_x86_instructions "$out" "$march"
    _verify_x86_isa_note      "$out" "$march"
    rm -f "$out"
}

# -- QEMU runner ---------------------------------------------------------------

# _qemu_binary <target_triple>  -- prints the qemu-<arch>-static binary name
_qemu_binary() {
    case "$1" in
        arm-linux-gnueabihf|arm-linux-gnueabi) echo "qemu-arm-static" ;;
        aarch64-linux-gnu)                      echo "qemu-aarch64-static" ;;
        x86_64-linux-gnu)                       echo "qemu-x86_64-static" ;;
        riscv64-linux-gnu)                      echo "qemu-riscv64-static" ;;
        riscv32-linux-gnu)                      echo "qemu-riscv32-static" ;;
        *)                                       echo "" ;;
    esac
}

# _qemu_cpu_flags <triple> <march>
# Returns extra QEMU -cpu flags needed for ISA extensions.
# For RISC-V Vector, QEMU needs explicit opt-in via -cpu rv64,v=true.
_qemu_cpu_flags() {
    local triple="$1" march="$2"
    case "$triple:$march" in
        riscv64-linux-gnu:*v*) echo "-cpu rv64,v=true,vlen=128" ;;
        riscv32-linux-gnu:*v*) echo "-cpu rv32,v=true,vlen=128" ;;
        *) echo "" ;;
    esac
}

# _riscv_ld_name <mabi>  -- name of the RISC-V dynamic linker for an ABI
_riscv_ld_name() {
    case "$1" in
        lp64d)  echo "ld-linux-riscv64-lp64d.so.1" ;;
        lp64f)  echo "ld-linux-riscv64-lp64f.so.1" ;;
        lp64)   echo "ld-linux-riscv64-lp64.so.1" ;;
        ilp32d) echo "ld-linux-riscv32-ilp32d.so.1" ;;
        ilp32f) echo "ld-linux-riscv32-ilp32f.so.1" ;;
        ilp32)  echo "ld-linux-riscv32-ilp32.so.1" ;;
        *)      echo "" ;;
    esac
}

# _riscv_libpath <sysroot> <gcc_prefix> <mabi>
# Build a : separated library search path for the multilib RISC-V sysroot.
_riscv_libpath() {
    local sysroot="$1" gcc_prefix="$2" mabi="$3"
    local abi_dir
    case "$mabi" in
        lp64d)  abi_dir="lib64/lp64d" ;;
        lp64f)  abi_dir="lib64/lp64f" ;;
        lp64)   abi_dir="lib64/lp64" ;;
        ilp32d) abi_dir="lib32/ilp32d" ;;
        ilp32f) abi_dir="lib32/ilp32f" ;;
        ilp32)  abi_dir="lib32/ilp32" ;;
        *)      return 1 ;;
    esac

    local path="$sysroot/$abi_dir:$sysroot/usr/$abi_dir"

    # Add cross-triple lib dir (contains libstdc++.so.6)
    if [ -n "$gcc_prefix" ]; then
        local cross_lib="$gcc_prefix/riscv64-unknown-linux-gnu"
        case "$abi_dir" in
            lib64/*) path="$path:$cross_lib/$abi_dir" ;;
            lib32/*) path="$path:$cross_lib/$abi_dir" ;;
        esac
    fi

    printf '%s' "$path"
}

# _dynamic_linker_path <sysroot> <triple>
# Finds the ELF interpreter inside the sysroot.
# For RISC-V multilib, the linker is selected by TARGET_MABI.
_dynamic_linker_path() {
    local sysroot="$1" triple="$2"

    # RISC-V multilib: try the ABI-specific linker first
    case "$triple" in
        riscv64-linux-gnu|riscv32-linux-gnu)
            local ld_name
            ld_name="$(_riscv_ld_name "${TARGET_MABI:-}")"
            if [ -n "$ld_name" ]; then
                local ld_path="$sysroot/lib/$ld_name"
                if [ -e "$ld_path" ]; then
                    printf '%s' "$ld_path"
                    return 0
                fi
            fi
            ;;
    esac

    # Generic fallback: find any ld-linux*.so* in lib/
    local found
    found="$(find "$sysroot/lib" \( -name 'ld-linux*.so*' -o -name 'ld-*.so*' \) \
             ! -type l 2>/dev/null | head -1)"
    if [ -n "$found" ]; then
        printf '%s' "$found"
    fi
}

# _qemu_run <qemu_bin> <sysroot> <triple> <binary> [args...]
# Runs a cross-compiled binary under QEMU.
# Uses explicit ld.so invocation with --library-path (more reliable than -L).
_qemu_run() {
    local qemu_bin="$1" sysroot="$2" triple="$3" binary="$4"
    shift 4

    # Native x86_64: just run directly
    case "$triple" in
        x86_64-linux-gnu)
            "$binary" "$@"
            return $?
            ;;
    esac

    local ld_path lib_path cpu_flags
    ld_path="$(_dynamic_linker_path "$sysroot" "$triple")"
    cpu_flags="$(_qemu_cpu_flags "$triple" "${TARGET_MARCH:-}")"

    if [ -z "$ld_path" ] || [ ! -e "$ld_path" ]; then
        log_warn "Dynamic linker not found in sysroot; trying QEMU -L flag..."
        # shellcheck disable=SC2086
        "$qemu_bin" $cpu_flags -L "$sysroot" "$binary" "$@"
        return $?
    fi

    # Build library search path
    case "$triple" in
        riscv64-linux-gnu|riscv32-linux-gnu)
            lib_path="$(_riscv_libpath "$sysroot" "${XCROSS_RISCV_GCC_PREFIX:-}" "${TARGET_MABI:-}")"
            ;;
        *)
            lib_path="$sysroot/lib/$triple:$sysroot/usr/lib/$triple"
            ;;
    esac

    # shellcheck disable=SC2086
    "$qemu_bin" $cpu_flags "$ld_path" --library-path "$lib_path" "$binary" "$@"
}

# -- Main entry point ----------------------------------------------------------

verify_toolchain() {
    local target_slug="$1"
    target_slug="${target_slug:-$TARGET_TRIPLE}"

    local clang_wrapper="$XCROSS_PREFIX/bin/clang-$target_slug"
    local clangxx_wrapper="$XCROSS_PREFIX/bin/clang++-$target_slug"
    if [ ! -x "$clang_wrapper" ]; then
        log_warn "Wrapper not found; skipping verification: $clang_wrapper"
        return 0
    fi

    # 1. Compile hello.c -- basic C sanity check
    local hello_c="$SCRIPT_DIR/tests/fixtures/hello.c"
    local out_c
    out_c="$(mktemp)"
    log_step "Compiling hello.c..."
    if ! "$clang_wrapper" "$hello_c" -o "$out_c" 2>&1; then
        rm -f "$out_c"
        die "C compilation failed for $target_slug"
    fi
    _verify_elf_machine "$out_c"
    rm -f "$out_c"

    # 2. x86-64 ISA level check
    if [ "$TARGET_ARCH" = "x86_64" ] && [ -n "$TARGET_MARCH" ]; then
        _verify_x86_march "$target_slug" "$TARGET_MARCH"
    fi

    # 3. QEMU C++ test (requires sysroot + QEMU)
    if [ "$TARGET_OS_FAMILY" != "linux-glibc" ]; then
        log_ok "Verification passed for $target_slug (no QEMU test for $TARGET_OS_FAMILY)"
        return 0
    fi

    local qemu_bin
    qemu_bin="$(_qemu_binary "$TARGET_TRIPLE")"
    if [ -z "$qemu_bin" ] || ! command -v "$qemu_bin" >/dev/null 2>&1; then
        log_warn "QEMU not available ($qemu_bin); skipping runtime C++ test"
        log_ok "Verification passed for $target_slug (static checks only)"
        return 0
    fi

    local test_cxx="$SCRIPT_DIR/tests/fixtures/test_cxx.cpp"
    local out_cxx
    out_cxx="$(mktemp)"
    log_step "Compiling tests/fixtures/test_cxx.cpp for $TARGET_TRIPLE..."
    if ! "$clangxx_wrapper" "$test_cxx" -o "$out_cxx" 2>&1; then
        rm -f "$out_cxx"
        die "C++ compilation failed for $target_slug"
    fi
    log_ok "C++ compile succeeded ($(file "$out_cxx" | grep -o 'ELF.*linked[^,]*'))"

    log_step "Running under $qemu_bin..."
    local qemu_output
    qemu_output="$(_qemu_run "$qemu_bin" "$XCROSS_SYSROOT" "$TARGET_TRIPLE" "$out_cxx" 2>&1)"
    local qemu_exit=$?
    rm -f "$out_cxx"

    if [ "$qemu_exit" -ne 0 ]; then
        log_warn "QEMU exited with $qemu_exit"
        log_step "Output: $qemu_output"
        die "C++ runtime test failed for $target_slug"
    fi

    # Check expected output lines
    local missing=0
    for expected in "sum=55" "area=28" "area=20" "caught AppError" "CROSS COMPILATION" "ok"; do
        case "$qemu_output" in
            *"$expected"*) ;;
            *) log_warn "Missing expected output: '$expected'"; missing=$((missing+1)) ;;
        esac
    done

    if [ "$missing" -gt 0 ]; then
        log_step "Actual output:"
        printf '%s\n' "$qemu_output" | while IFS= read -r line; do log_step "  $line"; done
        die "C++ output validation failed ($missing missing lines)"
    fi

    log_ok "QEMU C++ test passed (all output assertions matched)"
    log_ok "Verification passed for $target_slug"
}
