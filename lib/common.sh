#!/bin/sh
# lib/common.sh -- Shared utilities: logging, error handling, download

# Colour support (disabled when stdout is not a terminal)
if [ -t 1 ] && [ -t 2 ]; then
    _C_RESET='\033[0m'
    _C_BOLD='\033[1m'
    _C_RED='\033[0;31m'
    _C_GREEN='\033[0;32m'
    _C_YELLOW='\033[1;33m'
    _C_BLUE='\033[0;34m'
else
    _C_RESET='' _C_BOLD='' _C_RED='' _C_GREEN='' _C_YELLOW='' _C_BLUE=''
fi

log_info() { printf "${_C_BLUE}==> ${_C_BOLD}%s${_C_RESET}\n" "$*"; }
log_ok()   { printf "${_C_GREEN}  ok${_C_RESET} %s\n" "$*"; }
log_warn() { printf "${_C_YELLOW}warn${_C_RESET} %s\n" "$*" >&2; }
log_step() { printf "     %s\n" "$*"; }

die() {
    printf "${_C_RED}error:${_C_RESET} %s\n" "$*" >&2
    exit 1
}

# require_cmd <cmd> [description]
require_cmd() {
    command -v "$1" >/dev/null 2>&1 || \
        die "${2:-Required command} not found: $1"
}

# require_one_of <description> <cmd1> [cmd2 ...]
require_one_of() {
    local desc="$1"; shift
    for cmd in "$@"; do
        if command -v "$cmd" >/dev/null 2>&1; then return 0; fi
    done
    die "None of [$(echo "$@" | tr ' ' '/')] found; needed for: $desc"
}

# download <url> <dest>
download() {
    local url="$1" dest="$2"
    if command -v curl >/dev/null 2>&1; then
        curl -fsSL --progress-bar -o "$dest" "$url" || die "Download failed: $url"
    elif command -v wget >/dev/null 2>&1; then
        wget -q --show-progress -O "$dest" "$url" || die "Download failed: $url"
    else
        die "Neither curl nor wget found; cannot download files"
    fi
}

# extract_deb <deb_path> <dest_dir>
# Unpacks a Debian .deb archive's data payload into dest_dir
extract_deb() {
    local deb="$1" dest="$2"
    require_cmd ar "binutils (for .deb extraction)"
    local tmp_dir
    tmp_dir="$(mktemp -d)"
    (cd "$tmp_dir" && ar x "$deb") || die "Failed to extract .deb: $deb"
    local data_tar
    data_tar="$(ls "$tmp_dir"/data.tar.* 2>/dev/null | head -1)"
    if [ -z "$data_tar" ]; then die "No data.tar.* found in $deb"; fi
    tar -xf "$data_tar" -C "$dest" 2>/dev/null || \
        tar --no-same-owner -xf "$data_tar" -C "$dest" || \
        die "Failed to extract $data_tar into $dest"
    rm -rf "$tmp_dir"
}

# clang_major_version <clang_binary>
clang_major_version() {
    "$1" --version 2>/dev/null \
        | awk '/clang version/ { split($3, v, "."); print v[1]+0; exit } \
               /Apple clang version/ { split($4, v, "."); print v[1]+0; exit } \
               /Homebrew clang version/ { split($4, v, "."); print v[1]+0; exit
             }'
}

# version_ge <version> <minimum>  -- true if version >= minimum (major only)
version_ge() { [ "$(( $1 ))" -ge "$(( $2 ))" ]; }

# detect_package_manager -- prints apt | pacman | dnf | brew | unknown
detect_package_manager() {
    if   command -v apt-get >/dev/null 2>&1; then echo apt
    elif command -v pacman  >/dev/null 2>&1; then echo pacman
    elif command -v dnf     >/dev/null 2>&1; then echo dnf
    elif command -v brew    >/dev/null 2>&1; then echo brew
    else echo unknown
    fi
}
