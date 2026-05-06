#!/bin/sh
# lib/wrappers.sh -- Generate thin wrapper scripts in $XCROSS_PREFIX/bin/

# _sq <string>  -- single-quote a string, escaping embedded single quotes
_sq() { printf "'%s'" "$(printf '%s' "$1" | sed "s/'/'\\\\''/g")"; }

# _emit_wrapper <out_path> <compiler_binary> <space_separated_flags>
# Writes an executable sh script that execs the compiler with the given
# flags followed by the user's "$@".  Flags are split on spaces; each
# flag must be a single word (no whitespace within a flag value).
_emit_wrapper() {
    local out="$1" compiler="$2" flags="$3"
    {
        printf '#!/bin/sh\n'
        printf '# xcross-wrapper: target=%s sysroot=%s llvm=%s\n' \
            "$TARGET_TRIPLE" "${XCROSS_SYSROOT:-}" "$compiler"
        printf 'exec %s' "$(_sq "$compiler")"
        for flag in $flags; do          # word-split on spaces -- each flag is one word
            printf ' %s' "$(_sq "$flag")"
        done
        printf ' "$@"\n'
    } > "$out"
    chmod +x "$out"
}

# _find_gcc_dir <sysroot> <triple>
# Prints the path to the GCC version directory inside the sysroot,
# e.g. <sysroot>/usr/lib/gcc/arm-linux-gnueabihf/12/
_find_gcc_dir() {
    local sysroot="$1" triple="$2"
    local d
    for d in \
        "$sysroot/usr/lib/gcc/$triple" \
        "$sysroot/usr/lib/gcc-cross/$triple" \
        "$sysroot/lib/gcc/$triple"
    do
        if [ -d "$d" ]; then
            # Pick the highest version directory available
            find "$d" -mindepth 1 -maxdepth 1 -type d 2>/dev/null \
                | sort -rV 2>/dev/null || find "$d" -mindepth 1 -maxdepth 1 -type d 2>/dev/null \
                | sort -r \
                | head -1
            return
        fi
    done
}

# _riscv_mabi_to_libdir <mabi>
# Maps a RISC-V ABI name to the multilib subdirectory (e.g. lp64d -> lib64/lp64d).
# Defined here so it is available to wrappers.sh without sourcing riscv_build.sh.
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

# _build_compiler_flags -- print the space-separated flag string for clang wrappers
_build_compiler_flags() {
    local flags="--target=$TARGET_TRIPLE"

    if [ -n "${XCROSS_SYSROOT:-}" ]; then
        flags="$flags --sysroot=$XCROSS_SYSROOT"

        if [ "$TARGET_OS_FAMILY" = "linux-glibc" ]; then
            if [ "$TARGET_SYSROOT_TYPE" = "riscv-build" ] && \
               [ -n "${XCROSS_RISCV_GCC_PREFIX:-}" ]; then
                # RISC-V multilib layout:
                #   $prefix/lib/gcc/riscv64-unknown-linux-gnu/<ver>/<abi_dir>/
                #       contains libgcc.a, libgcc_eh.a, crtbegin*.o, crtend*.o
                #   $prefix/riscv64-unknown-linux-gnu/<abi_dir>/
                #       contains libstdc++.so, libstdc++.a
                #   $prefix/sysroot/<abi_dir>/
                #       contains libc.so.6, ld.so, crt1.o
                #   $prefix/sysroot/usr/<abi_dir>/
                #       contains libc.a and linker scripts
                #
                # We need -B (for crt*.o) and multiple -L flags because
                # --gcc-toolchain alone does not add the ABI subdirs.
                flags="$flags --gcc-toolchain=$XCROSS_RISCV_GCC_PREFIX"

                local abi_dir gcc_ver_root gcc_abi_dir
                abi_dir="$(_riscv_mabi_to_libdir "$TARGET_MABI")"

                # Find the GCC version directory under $prefix/lib/gcc/<triple>/
                gcc_ver_root="$XCROSS_RISCV_GCC_PREFIX/lib/gcc/riscv64-unknown-linux-gnu"
                if [ -d "$gcc_ver_root" ] && [ -n "$abi_dir" ]; then
                    # Pick the highest-numbered version directory
                    local ver_dir
                    ver_dir="$(find "$gcc_ver_root" -mindepth 1 -maxdepth 1 -type d 2>/dev/null \
                        | sort -rV | head -1)"
                    if [ -n "$ver_dir" ]; then
                        gcc_abi_dir="$ver_dir/$abi_dir"
                        if [ -d "$gcc_abi_dir" ]; then
                            flags="$flags -B$gcc_abi_dir"
                            flags="$flags -L$gcc_abi_dir"
                        fi
                    fi
                fi

                if [ -n "$abi_dir" ]; then
                    # Cross-triple lib dir (where libstdc++ lives)
                    local cross_triple_lib="$XCROSS_RISCV_GCC_PREFIX/riscv64-unknown-linux-gnu/$abi_dir"
                    if [ -d "$cross_triple_lib" ]; then
                        flags="$flags -L$cross_triple_lib"
                    fi
                    # Sysroot ABI subdirs
                    flags="$flags -L$XCROSS_SYSROOT/$abi_dir"
                    flags="$flags -L$XCROSS_SYSROOT/usr/$abi_dir"
                fi
            else
                # Standard Debian sysroot (ARM, x86): GCC dir is inside the sysroot
                local gcc_dir
                gcc_dir="$(_find_gcc_dir "$XCROSS_SYSROOT" "$TARGET_TRIPLE" | head -1)"
                if [ -n "$gcc_dir" ]; then
                    flags="$flags -B$gcc_dir -L$gcc_dir"
                fi
            fi
        fi
    fi

    if [ -n "${XCROSS_LLD:-}" ]; then flags="$flags -fuse-ld=lld"; fi

    if [ -n "$TARGET_MARCH" ];     then flags="$flags -march=$TARGET_MARCH"; fi
    if [ -n "$TARGET_MABI" ];      then flags="$flags -mabi=$TARGET_MABI"; fi
    if [ -n "$TARGET_MFPU" ];      then flags="$flags -mfpu=$TARGET_MFPU"; fi
    if [ -n "$TARGET_FLOAT_ABI" ]; then flags="$flags -mfloat-abi=$TARGET_FLOAT_ABI"; fi

    printf '%s' "$flags"
}

# generate_wrappers <target_slug>
# Creates clang-<slug>, clang++-<slug>, <slug>-ld, <slug>-ar, etc. in
# $XCROSS_PREFIX/bin/.
generate_wrappers() {
    local bin_dir="$XCROSS_PREFIX/bin"
    mkdir -p "$bin_dir"
    local target_slug="${1:-$TARGET_TRIPLE}"

    local cflags
    cflags="$(_build_compiler_flags)"

    local linker_path
    if [ -n "${XCROSS_LLD:-}" ]; then
        linker_path="$XCROSS_LLD"
    fi

    _emit_wrapper "$bin_dir/clang-$target_slug"   "$XCROSS_CLANG"   "$cflags"
    log_step "wrote clang-$target_slug"

    _emit_wrapper "$bin_dir/clang++-$target_slug" "$XCROSS_CLANGXX" "$cflags"
    log_step "wrote clang++-$target_slug"

    # lld wrapper -- sysroot still needed so lld finds libs in the right place
    if [ -n "${XCROSS_LLD:-}" ]; then
        local ld_flags=""
        if [ -n "${XCROSS_SYSROOT:-}" ]; then ld_flags="--sysroot=$XCROSS_SYSROOT"; fi
        _emit_wrapper "$bin_dir/$target_slug-ld" "$XCROSS_LLD" "$ld_flags"
        log_step "wrote $target_slug-ld"
    fi

    # Binutils-compatible wrappers
    for pair in \
        "ar:${XCROSS_LLVM_AR:-}" \
        "ranlib:${XCROSS_LLVM_RANLIB:-}" \
        "objcopy:${XCROSS_LLVM_OBJCOPY:-}" \
        "objdump:${XCROSS_LLVM_OBJDUMP:-}" \
        "strip:${XCROSS_LLVM_STRIP:-}" \
        "readelf:${XCROSS_LLVM_READELF:-}"
    do
        local tool="${pair%%:*}"
        local binary="${pair#*:}"
        if [ -z "$binary" ]; then continue; fi
        _emit_wrapper "$bin_dir/$target_slug-$tool" "$binary" ""
        log_step "wrote $target_slug-$tool"
    done
}
