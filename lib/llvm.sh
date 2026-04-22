#!/bin/sh
# lib/llvm.sh -- LLVM/clang detection and installation
#
# After detect_llvm succeeds, these variables are set:
#   XCROSS_CLANG       path to clang binary
#   XCROSS_CLANGXX     path to clang++ binary
#   XCROSS_LLD         path to ld.lld binary
#   XCROSS_LLVM_AR     path to llvm-ar
#   XCROSS_LLVM_RANLIB path to llvm-ranlib
#   XCROSS_LLVM_OBJCOPY path to llvm-objcopy
#   XCROSS_LLVM_OBJDUMP path to llvm-objdump
#   XCROSS_LLVM_STRIP   path to llvm-strip
#   XCROSS_LLVM_READELF path to llvm-readelf

# _llvm_tool_path <bin_dir> <tool> [versioned_suffix]
# Looks for the tool in bin_dir, trying bare name then name-VERSION
_llvm_tool_path() {
    local bin_dir="$1" tool="$2" ver="${3:-}"
    if [ -x "$bin_dir/$tool" ];         then printf '%s/%s' "$bin_dir" "$tool"; return 0; fi
    if [ -n "$ver" ] && [ -x "$bin_dir/$tool-$ver" ]; then
        printf '%s/%s-%s' "$bin_dir" "$tool" "$ver"; return 0
    fi
    return 1
}

# _probe_llvm_prefix <prefix>
# Sets XCROSS_CLANG etc. if a usable LLVM install is found at prefix/bin/
_probe_llvm_prefix() {
    local prefix="$1"
    local bin="$prefix/bin"
    [ -d "$bin" ] || return 1

    local clang
    clang="$(_llvm_tool_path "$bin" clang)" || return 1
    local ver
    ver="$(clang_major_version "$clang")"
    version_ge "${ver:-0}" "$XCROSS_LLVM_MIN_VERSION" || return 1

    XCROSS_CLANG="$clang"
    XCROSS_CLANGXX="$(_llvm_tool_path "$bin" clang++ "$ver"     2>/dev/null || echo "${clang}++")"
    XCROSS_LLD="$(     _llvm_tool_path "$bin" ld.lld             2>/dev/null || \
                       _llvm_tool_path "$bin" lld                2>/dev/null || echo '')"
    XCROSS_LLVM_AR="$(      _llvm_tool_path "$bin" llvm-ar      "$ver" 2>/dev/null || echo '')"
    XCROSS_LLVM_RANLIB="$(  _llvm_tool_path "$bin" llvm-ranlib  "$ver" 2>/dev/null || echo '')"
    XCROSS_LLVM_OBJCOPY="$( _llvm_tool_path "$bin" llvm-objcopy "$ver" 2>/dev/null || echo '')"
    XCROSS_LLVM_OBJDUMP="$( _llvm_tool_path "$bin" llvm-objdump "$ver" 2>/dev/null || echo '')"
    XCROSS_LLVM_STRIP="$(   _llvm_tool_path "$bin" llvm-strip   "$ver" 2>/dev/null || echo '')"
    XCROSS_LLVM_READELF="$( _llvm_tool_path "$bin" llvm-readelf "$ver" 2>/dev/null || echo '')"
    XCROSS_LLVM_VERSION="$ver"
    return 0
}

# _install_llvm -- try to install clang via the system package manager
_install_llvm() {
    local major="${XCROSS_LLVM_DOWNLOAD_VERSION%%.*}"
    local pm
    pm="$(detect_package_manager)"
    log_info "Attempting to install LLVM $major via $pm..."

    case "$pm" in
        apt)
            if apt-cache show "clang-$major" >/dev/null 2>&1; then
                sudo apt-get install -y "clang-$major" "lld-$major" "llvm-$major" \
                    || die "apt-get install failed. Try: sudo apt-get install clang-$major lld-$major llvm-$major"
            else
                die "clang-$major not found in apt repos.
Add the LLVM apt repository first:
  https://apt.llvm.org/
Then re-run, or set XCROSS_LLVM_PREFIX to an existing install."
            fi
            ;;
        pacman)
            sudo pacman -S --noconfirm clang lld llvm \
                || die "pacman install failed. Try: sudo pacman -S clang lld llvm"
            ;;
        dnf)
            sudo dnf install -y "clang" "lld" "llvm" \
                || die "dnf install failed. Try: sudo dnf install clang lld llvm"
            ;;
        brew)
            brew install llvm \
                || die "brew install llvm failed"
            ;;
        *)
            die "Cannot auto-install LLVM on this system.
Please install clang >= $XCROSS_LLVM_MIN_VERSION, lld, and llvm tools, then:
  export XCROSS_LLVM_PREFIX=/path/to/llvm
  or ensure clang is in your PATH."
            ;;
    esac
}

# detect_llvm -- locate a suitable LLVM installation and set XCROSS_* variables
detect_llvm() {
    # 1. Explicit prefix from env
    if [ -n "$XCROSS_LLVM_PREFIX" ]; then
        if _probe_llvm_prefix "$XCROSS_LLVM_PREFIX"; then
            log_ok "Using LLVM $XCROSS_LLVM_VERSION from $XCROSS_LLVM_PREFIX"
            return 0
        fi
        die "XCROSS_LLVM_PREFIX='$XCROSS_LLVM_PREFIX' does not contain clang >= $XCROSS_LLVM_MIN_VERSION"
    fi

    # 2. clang in PATH
    if command -v clang >/dev/null 2>&1; then
        local path_prefix
        path_prefix="$(dirname "$(command -v clang)")/.."
        if _probe_llvm_prefix "$path_prefix"; then
            log_ok "Using system clang $XCROSS_LLVM_VERSION ($(command -v clang))"
            _check_lld
            return 0
        fi
        log_warn "System clang too old (need >= $XCROSS_LLVM_MIN_VERSION); looking for alternative..."
    fi

    # 3. Versioned clang-XX binaries in PATH (e.g. clang-18, clang-21)
    local v
    for v in 22 21 20 19 18 17 16; do
        if command -v "clang-$v" >/dev/null 2>&1; then
            local path_prefix
            path_prefix="$(dirname "$(command -v "clang-$v")")/.."
            if _probe_llvm_prefix "$path_prefix"; then
                log_ok "Using clang-$v from PATH"
                _check_lld
                return 0
            fi
        fi
    done

    # 4. Try to install
    log_warn "No suitable clang found; attempting installation..."
    _install_llvm

    # 5. Retry detection after install
    if command -v clang >/dev/null 2>&1; then
        local path_prefix
        path_prefix="$(dirname "$(command -v clang)")/.."
        if _probe_llvm_prefix "$path_prefix"; then
            log_ok "Using installed clang $XCROSS_LLVM_VERSION"
            _check_lld
            return 0
        fi
    fi

    die "Could not locate a suitable LLVM installation after install attempt."
}

# _check_lld -- warn if lld is missing (non-fatal; linker falls back to system ld)
_check_lld() {
    if [ -z "${XCROSS_LLD:-}" ]; then
        log_warn "ld.lld not found; wrappers will use system linker (may fail for cross targets)"
    fi
}
