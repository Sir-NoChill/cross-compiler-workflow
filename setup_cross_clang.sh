#!/bin/bash
# setup_cross_clang.sh -- Set up a clang-based cross-compilation toolchain
#
# Usage:
#   setup_cross_clang.sh <target>           Set up toolchain for target
#   setup_cross_clang.sh install            Symlink bin/ wrappers into ~/.bin
#   setup_cross_clang.sh --list             List supported targets
#   setup_cross_clang.sh --help

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# -- Load .env if present ------------------------------------------------------
[ -f "$SCRIPT_DIR/.env" ] && . "$SCRIPT_DIR/.env"

# -- Defaults (can be overridden via .env or environment) ----------------------
: "${XCROSS_PREFIX:=$SCRIPT_DIR}"
: "${XCROSS_LLVM_PREFIX:=}"
: "${XCROSS_LLVM_MIN_VERSION:=16}"
: "${XCROSS_LLVM_DOWNLOAD_VERSION:=21.1.8}"
: "${XCROSS_DEBIAN_MIRROR:=http://ftp.debian.org/debian}"
: "${XCROSS_DEBIAN_PORTS_MIRROR:=http://ftp.ports.debian.org/debian-ports}"
: "${XCROSS_LLVM_MIRROR:=https://github.com/llvm/llvm-project/releases/download}"
: "${XCROSS_NEWLIB_VERSION:=4.4.0.20231231}"
: "${RISCV_GNU_TOOLCHAIN_PREFIX:=}"

# Variables populated by acquire_sysroot() -- pre-declare for set -u
: "${XCROSS_SYSROOT:=}"
: "${XCROSS_RISCV_GCC_PREFIX:=}"

export XCROSS_PREFIX XCROSS_LLVM_PREFIX XCROSS_LLVM_MIN_VERSION XCROSS_LLVM_DOWNLOAD_VERSION
export XCROSS_DEBIAN_MIRROR XCROSS_DEBIAN_PORTS_MIRROR
export XCROSS_LLVM_MIRROR XCROSS_NEWLIB_VERSION RISCV_GNU_TOOLCHAIN_PREFIX
export XCROSS_SYSROOT XCROSS_RISCV_GCC_PREFIX

# -- Source libraries ----------------------------------------------------------
. "$SCRIPT_DIR/lib/common.sh"
. "$SCRIPT_DIR/lib/target.sh"
. "$SCRIPT_DIR/lib/llvm.sh"
. "$SCRIPT_DIR/lib/sysroot.sh"
. "$SCRIPT_DIR/lib/wrappers.sh"
. "$SCRIPT_DIR/lib/cmake.sh"
. "$SCRIPT_DIR/lib/verify.sh"

# -- Usage ---------------------------------------------------------------------
usage() {
    cat <<EOF
usage: $(basename "$0") [options] <target>
       $(basename "$0") install [--copy]
       $(basename "$0") --list

Set up a clang-based cross-compilation toolchain for <target>.

TARGETS (x86-64):
  x86_64, x86_64v1      Baseline x86-64 (SSE2)
  x86_64v2              + SSE4.2, POPCNT
  x86_64v3              + AVX2, BMI1/2, FMA
  x86_64v4              + AVX-512

TARGETS (ARM application profile -- Linux):
  armv6                 ARMv6, soft float (armel)
  armv6hf               ARMv6, hard float (armhf)
  armv7                 ARMv7-A, NEON, hard float (armhf)
  armv8, aarch64        AArch64 baseline
  armv8.1 ... armv9.4   AArch64 with specific ISA version

TARGETS (ARM microcontroller -- bare-metal):
  armv6m                Cortex-M0/M0+
  armv7m                Cortex-M3
  armv7em               Cortex-M4/M7
  armv8m.main           Cortex-M33
  armv8.1m.main         Cortex-M55

TARGETS (RISC-V Linux):
  riscv64, riscv64gc    64-bit Linux, rv64gc, lp64d ABI
  riscv64gcv, riscv64v  64-bit Linux + Vector extension
  riscv64imac-linux     64-bit Linux, rv64imac, lp64 (soft-float)
  riscv32gc             32-bit Linux, rv32imafdc, ilp32d
  riscv32imac-linux     32-bit Linux, rv32imac, ilp32 (soft-float)

TARGETS (RISC-V bare-metal):
  riscv32imac           32-bit, rv32imac, ilp32
  riscv32imafc          32-bit, rv32imafc, ilp32f
  riscv32imafdc         32-bit, rv32imafdc, ilp32d
  riscv64imac           64-bit, rv64imac, lp64
  riscv64gc-elf         64-bit, rv64gc, lp64d (bare-metal)

OPTIONS:
  --prefix <dir>    Install prefix (default: directory of this script)
  --no-verify       Skip the compilation verification step
  --dry-run         Print what would be done without doing it
  -h, --help        Show this help

INSTALL:
  install [--copy]  Symlink (or copy with --copy) bin/ wrappers to ~/.bin

ENVIRONMENT:
  See .env.tmpl for all available variables.
  Copy .env.tmpl to .env and edit as needed.
EOF
}

_list_targets() {
    printf 'x86-64:          x86_64  x86_64v1  x86_64v2  x86_64v3  x86_64v4\n'
    printf 'ARM Linux:       armv6  armv6hf  armv7  armv8  aarch64\n'
    printf '                 armv8.1 armv8.2 armv8.3 armv8.4 armv8.5\n'
    printf '                 armv8.6 armv8.7 armv8.8 armv8.9\n'
    printf '                 armv9 armv9.1 armv9.2 armv9.3 armv9.4\n'
    printf 'ARM bare-metal:  armv6m  armv7m  armv7em  armv8m.main  armv8.1m.main\n'
    printf 'RISC-V Linux:    riscv64  riscv64gc  riscv64gcv  riscv64v\n'
    printf '                 riscv64imac-linux  riscv32gc  riscv32imac-linux\n'
    printf 'RISC-V BM:       riscv32imac  riscv32imafc  riscv32imafdc\n'
    printf '                 riscv64imac  riscv64gc-elf\n'
}

# -- Install command -----------------------------------------------------------
cmd_install() {
    local do_copy=0
    [ "${1:-}" = "--copy" ] && do_copy=1

    local bin_dir="$XCROSS_PREFIX/bin"
    if [ ! -d "$bin_dir" ] || [ -z "$(ls -A "$bin_dir" 2>/dev/null)" ]; then
        die "No wrappers found in $bin_dir. Run setup_cross_clang.sh <target> first."
    fi

    local dest_dir="${HOME}/.bin"
    mkdir -p "$dest_dir"

    local installed=0
    for wrapper in "$bin_dir"/*; do
        [ -f "$wrapper" ] || continue
        local name
        name="$(basename "$wrapper")"
        if [ "$do_copy" = 1 ]; then
            cp "$wrapper" "$dest_dir/$name"
        else
            ln -sf "$wrapper" "$dest_dir/$name"
        fi
        installed=$(( installed + 1 ))
    done

    log_ok "Installed $installed wrapper(s) to $dest_dir"
    case ":${PATH}:" in
        *":$dest_dir:"*) ;;
        *) log_warn "$dest_dir is not in PATH. Add it:  export PATH=\"$dest_dir:\$PATH\"" ;;
    esac
}

# -- Argument parsing ----------------------------------------------------------
TARGET=''
OPT_NO_VERIFY=0
OPT_DRY_RUN=0

while [ $# -gt 0 ]; do
    case "$1" in
        -h|--help)   usage; exit 0 ;;
        --list)      _list_targets; exit 0 ;;
        --no-verify) OPT_NO_VERIFY=1; shift ;;
        --dry-run)   OPT_DRY_RUN=1;   shift ;;
        --prefix)    XCROSS_PREFIX="$2"; shift 2 ;;
        install)     shift; cmd_install "$@"; exit $? ;;
        -*)          die "Unknown option: $1. Use --help for usage." ;;
        *)
            [ -n "$TARGET" ] && die "Too many arguments: extra '$1'"
            TARGET="$1"; shift
            ;;
    esac
done

if [ -z "$TARGET" ]; then
    usage
    exit 1
fi

# -- Main flow -----------------------------------------------------------------
log_info "Setting up cross-compiler for: $TARGET"

if [ "$OPT_DRY_RUN" = 1 ]; then
    log_warn "Dry-run mode: showing resolved target only"
    parse_target "$TARGET"
    print_target_summary
    printf '\nWould write to: %s\n' "$XCROSS_PREFIX"
    exit 0
fi

parse_target "$TARGET"
log_info "Resolved target:"
print_target_summary

mkdir -p "$XCROSS_PREFIX/bin" "$XCROSS_PREFIX/sysroots" "$XCROSS_PREFIX/cmake"

log_info "Checking for LLVM/clang..."
detect_llvm

log_info "Acquiring sysroot for $TARGET_TRIPLE..."
acquire_sysroot

log_info "Generating wrappers..."
generate_wrappers "$TARGET"

log_info "Generating CMake toolchain file..."
generate_cmake_toolchain "$TARGET"

if [ "$OPT_NO_VERIFY" = 0 ]; then
    log_info "Verifying toolchain..."
    verify_toolchain "$TARGET"
fi

printf '\n'
log_ok "Cross-compiler for '$TARGET' is ready."
log_ok "  clang wrapper: $XCROSS_PREFIX/bin/clang-$TARGET"
log_ok "  cmake file:    $XCROSS_PREFIX/cmake/$TARGET.cmake"
printf '\n'
printf 'Add to PATH:\n'
printf '  export PATH="%s/bin:$PATH"\n\n' "$XCROSS_PREFIX"
printf 'Or install to ~/.bin:\n'
printf '  %s install\n' "$0"
