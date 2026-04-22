#!/bin/sh
# lib/sysroot/riscv_build.sh -- Acquire a RISC-V Linux glibc sysroot
#
# The RISC-V Linux toolchain uses a *multilib* sysroot: a single sysroot
# directory contains ABI-specific subdirectories for each supported combination
# of width and float ABI:
#
#   sysroot/lib64/lp64d/   -> 64-bit double-float (rv64gc, rv64gcv)
#   sysroot/lib64/lp64/    -> 64-bit soft-float   (rv64imac)
#   sysroot/lib32/ilp32d/  -> 32-bit double-float (rv32gc)
#   sysroot/lib32/ilp32/   -> 32-bit soft-float   (rv32imac)
#
# The GCC runtime (libgcc, libstdc++) lives OUTSIDE the sysroot at the
# toolchain prefix level.  This is unlike ARM/x86 where the GCC dir is
# inside the sysroot.
#
# Strategy (in order):
#   1. Use RISCV_GNU_TOOLCHAIN_PREFIX if set and contains the expected layout.
#   2. Clone and build riscv-gnu-toolchain from source.
#
# After a successful acquisition, this function sets:
#   XCROSS_SYSROOT            -> <prefix>/sysroot  (the multilib sysroot)
#   XCROSS_RISCV_GCC_PREFIX   -> <prefix>          (for wrapper flag computation)
#
# Requires: TARGET_TRIPLE, TARGET_MABI set by parse_target().

_RISCV_GNU_TOOLCHAIN_REPO="https://github.com/riscv-collab/riscv-gnu-toolchain"

# _riscv_mabi_to_libdir <mabi>
# Prints the ABI-specific library subdirectory path within the multilib sysroot.
_riscv_mabi_to_libdir() {
    case "$1" in
        lp64d)  echo "lib64/lp64d" ;;
        lp64f)  echo "lib64/lp64f" ;;
        lp64)   echo "lib64/lp64" ;;
        ilp32d) echo "lib32/ilp32d" ;;
        ilp32f) echo "lib32/ilp32f" ;;
        ilp32)  echo "lib32/ilp32" ;;
        *)      echo "" ;;
    esac
}

# _riscv_mabi_to_ld <mabi>
# Prints the filename of the dynamic linker for the given ABI.
_riscv_mabi_to_ld() {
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

# _validate_riscv_prefix <prefix>
# Returns 0 if the prefix looks like a working riscv-gnu-toolchain install.
_validate_riscv_prefix() {
    local prefix="$1"
    local sysroot="$prefix/sysroot"
    local abi_dir
    abi_dir="$(_riscv_mabi_to_libdir "$TARGET_MABI")"

    # Must have a sysroot with C headers and ABI-specific libc
    [ -d "$sysroot/usr/include" ] || return 1
    [ -d "$sysroot/$abi_dir" ]    || return 1
    # Must have a libc.so.6 for this ABI
    [ -f "$sysroot/$abi_dir/libc.so.6" ] || return 1
    # Must have a GCC runtime dir
    local gcc_dir
    gcc_dir="$(find "$prefix/lib/gcc" -mindepth 3 -maxdepth 3 -type d 2>/dev/null | head -1)"
    [ -n "$gcc_dir" ] || return 1
    return 0
}

# _use_riscv_prefix <prefix> <marker_dir>
# Records the prefix and sets the global XCROSS_* variables.
_use_riscv_prefix() {
    local prefix="$1" marker_dir="$2"
    XCROSS_SYSROOT="$prefix/sysroot"
    XCROSS_RISCV_GCC_PREFIX="$prefix"
    # Write a marker so future runs skip the discovery phase
    mkdir -p "$marker_dir"
    printf '%s\n' "$prefix" > "$marker_dir/.riscv_prefix"
    log_ok "RISC-V sysroot: $XCROSS_SYSROOT"
    log_ok "RISC-V GCC prefix: $XCROSS_RISCV_GCC_PREFIX"
}

# _build_riscv_gnu_toolchain <install_prefix>
# Clones riscv-gnu-toolchain and builds the Linux (glibc) multilib target.
_build_riscv_gnu_toolchain() {
    local prefix="$1"
    require_cmd git   "git (to clone riscv-gnu-toolchain)"
    require_cmd make  "GNU make"
    require_cmd gcc   "host GCC"
    require_cmd bison "bison"
    require_cmd flex  "flex"

    local src_dir="$XCROSS_PREFIX/src/riscv-gnu-toolchain"
    if [ ! -d "$src_dir/.git" ]; then
        log_step "Cloning riscv-gnu-toolchain (shallow)..."
        git clone --depth=1 "$_RISCV_GNU_TOOLCHAIN_REPO" "$src_dir" \
            || die "Failed to clone riscv-gnu-toolchain"
    else
        log_step "Using existing source at $src_dir"
    fi

    log_step "Configuring for multilib Linux build..."
    mkdir -p "$prefix"
    (
        cd "$src_dir" || exit 1
        ./configure \
            --prefix="$prefix" \
            --with-arch="$TARGET_MARCH" \
            --with-abi="$TARGET_MABI" \
            --enable-multilib \
            || exit 1
        log_step "Building (this takes 20-60 minutes)..."
        make linux -j"$(nproc 2>/dev/null || echo 4)" || exit 1
    ) || die "riscv-gnu-toolchain build failed"
}

# sysroot_riscv_build <marker_dir>
# Main entry point.  Sets XCROSS_SYSROOT and XCROSS_RISCV_GCC_PREFIX.
sysroot_riscv_build() {
    local marker_dir="$1"

    # Re-use a previously recorded prefix
    if [ -f "$marker_dir/.riscv_prefix" ]; then
        local cached_prefix
        cached_prefix="$(cat "$marker_dir/.riscv_prefix")"
        if _validate_riscv_prefix "$cached_prefix"; then
            XCROSS_SYSROOT="$cached_prefix/sysroot"
            XCROSS_RISCV_GCC_PREFIX="$cached_prefix"
            log_ok "Reusing RISC-V toolchain from $cached_prefix"
            return 0
        fi
        log_warn "Cached prefix $cached_prefix no longer valid; re-discovering..."
    fi

    # 1. User-specified prefix
    if [ -n "${RISCV_GNU_TOOLCHAIN_PREFIX:-}" ]; then
        log_step "Checking RISCV_GNU_TOOLCHAIN_PREFIX=$RISCV_GNU_TOOLCHAIN_PREFIX"
        if _validate_riscv_prefix "$RISCV_GNU_TOOLCHAIN_PREFIX"; then
            _use_riscv_prefix "$RISCV_GNU_TOOLCHAIN_PREFIX" "$marker_dir"
            return 0
        fi
        log_warn "RISCV_GNU_TOOLCHAIN_PREFIX set but not valid for ABI '$TARGET_MABI'; building from source"
    fi

    # 2. Search well-known paths
    for candidate in \
        "$HOME/Code/Compilers/GCC/riscv-multilib-linux-install" \
        "$HOME/riscv-gnu-toolchain" \
        "/opt/riscv" \
        "/usr/local/riscv"
    do
        if _validate_riscv_prefix "$candidate"; then
            log_step "Found RISC-V toolchain at $candidate"
            _use_riscv_prefix "$candidate" "$marker_dir"
            return 0
        fi
    done

    # 3. Build from source
    local built_prefix="$XCROSS_PREFIX/toolchains/riscv-gnu-linux"
    log_info "No existing RISC-V toolchain found; building from source..."
    log_warn "This requires ~10 GB disk and 20-60 minutes."
    _build_riscv_gnu_toolchain "$built_prefix"
    _validate_riscv_prefix "$built_prefix" \
        || die "Built RISC-V toolchain at $built_prefix is not valid"
    _use_riscv_prefix "$built_prefix" "$marker_dir"
}
