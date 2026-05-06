#!/bin/sh
# lib/sysroot/debian.sh -- Download and unpack Debian multiarch packages
#
# Required packages for a working C/C++ cross-compilation sysroot:
#   libc6            glibc runtime (ld.so, libc.so.6, libm.so.6, ...)
#   libc6-dev        glibc headers, crt*.o, libc.a, linker stubs
#   linux-libc-dev   kernel headers (linux/errno.h, asm/*, ...)
#   libgcc-s1        libgcc_s.so.1 (C++ exception unwinder runtime)
#   libstdc++6       libstdc++.so.6 runtime
#   libgcc-N-dev     libgcc.a, libgcc_eh.a, libgcc_s.so stub  <- discovered
#   libstdc++-N-dev  C++ headers, libstdc++.a, libstdc++.so stub <- discovered
#
# All critical stubs land in usr/lib/gcc/<triple>/<ver>/ where clang's
# GCC-toolchain discovery finds them automatically via --sysroot.

_DEB_CORE_PACKAGES="libc6 libc6-dev linux-libc-dev libgcc-s1"
_DEB_CXX_PACKAGES="libstdc++6"

# -- Mirror / release selection ------------------------------------------------

_deb_mirror_and_release() {
    case "$1" in
        riscv64)
            _DEB_MIRROR="${XCROSS_DEBIAN_PORTS_MIRROR}"
            _DEB_RELEASE="unstable"
            _DEB_COMPONENT="main"
            ;;
        *)
            _DEB_MIRROR="${XCROSS_DEBIAN_MIRROR}"
            _DEB_RELEASE="bookworm"
            _DEB_COMPONENT="main"
            ;;
    esac
}

# -- Packages index ------------------------------------------------------------

_deb_fetch_packages_index() {
    local arch="$1" dest="$2"
    local url="$_DEB_MIRROR/dists/$_DEB_RELEASE/$_DEB_COMPONENT/binary-$arch/Packages.gz"
    local tmp_gz
    tmp_gz="$(mktemp)"
    log_step "Fetching Packages index for $arch..."
    download "$url" "$tmp_gz"
    gzip -dc "$tmp_gz" > "$dest" \
        || die "Failed to decompress Packages index from $url"
    rm -f "$tmp_gz"
}

# _deb_find_package_filename <packages_index> <package_name>
# Exact-match on the Package: field (handles names with + and other chars).
_deb_find_package_filename() {
    local idx="$1" pkg="$2"
    local result
    result="$(awk -v p="$pkg" '
        /^Package: / { cur = $2 }
        /^Filename: / && cur == p { print $2; found=1; exit }
        END { exit !found }
    ' "$idx")"
    if [ -z "$result" ]; then
        die "Package '$pkg' not found in Packages index (arch=$TARGET_DEBIAN_ARCH release=$_DEB_RELEASE)"
    fi
    printf '%s' "$result"
}

# _deb_find_versioned_pkg <packages_index> <prefix> <suffix>
# Finds the highest-versioned package matching <prefix>N<suffix>.
# Examples: libstdc++-N-dev, libgcc-N-dev
_deb_find_versioned_pkg() {
    local idx="$1" prefix="$2" suffix="$3"
    # Use literal string matching to avoid awk regex issues with + chars
    awk -v pre="$prefix" -v suf="$suffix" '
        /^Package: / {
            pkg = $2
            # Check prefix match
            if (substr(pkg, 1, length(pre)) != pre) next
            # Check suffix match
            if (substr(pkg, length(pkg) - length(suf) + 1) != suf) next
            # Extract the numeric version in the middle
            middle = substr(pkg, length(pre) + 1, length(pkg) - length(pre) - length(suf))
            if (middle+0 > max) { max = middle+0; best = pkg }
        }
        END { if (best) print best; else exit 1 }
    ' "$idx"
}

# -- Download and unpack -------------------------------------------------------

_deb_install_package() {
    local idx="$1" pkg="$2" sysroot_dir="$3"
    local filename url tmp_deb
    filename="$(_deb_find_package_filename "$idx" "$pkg")"
    url="$_DEB_MIRROR/$filename"
    # different mktemp on macos
    if [ "$(uname -s)" = "Darwin" ]; then
        tmp_deb="$(mktemp -t XXXXXXXX.deb)"
    else
        tmp_deb="$(mktemp --suffix=.deb)"
    fi
    log_step "Downloading $pkg"
    download "$url" "$tmp_deb"
    extract_deb "$tmp_deb" "$sysroot_dir"
    rm -f "$tmp_deb"
}

# -- Symlink and linker-script fixup ------------------------------------------

_deb_fix_symlinks() {
    local sysroot="$1"
    if command -v python3 >/dev/null 2>&1; then
        python3 "$SCRIPT_DIR/lib/fix_symlinks.py" "$sysroot"
        return 0
    fi
    # Shell fallback: convert absolute symlinks to relative ones
    find "$sysroot" -type l | while IFS= read -r link; do
        local tgt
        tgt="$(readlink "$link")"
        case "$tgt" in /*) ;; *) continue ;; esac
        local link_dir subpath depth rel_prefix
        link_dir="$(dirname "$link")"
        subpath="${link_dir#$sysroot}"
        depth=$(printf '%s' "$subpath" | tr -dc '/' | wc -c)
        rel_prefix=''
        while [ "$depth" -gt 0 ]; do
            rel_prefix="../$rel_prefix"
            depth=$((depth - 1))
        done
        ln -sf "${rel_prefix}${tgt#/}" "$link"
    done
}

# -- Sysroot validation --------------------------------------------------------

_deb_verify_sysroot() {
    local sysroot="$1"
    local triple="$TARGET_TRIPLE"
    local failures=0

    for path in \
        "usr/include/stdio.h" \
        "usr/include/c++/$(ls "$sysroot/usr/include/c++/" 2>/dev/null | tail -1)/vector" \
        "usr/lib/$triple/crt1.o" \
        "usr/lib/$triple/crti.o"
    do
        if [ ! -f "$sysroot/$path" ]; then
            log_warn "Sysroot missing: $path"
            failures=$((failures + 1))
        fi
    done

    # Check dynamic linker is present (needed for QEMU -L or --library-path tests)
    if ! find "$sysroot/lib" -name 'ld-linux*.so*' -o -name 'ld-*.so*' 2>/dev/null | grep -q .; then
        log_warn "No dynamic linker found in $sysroot/lib/"
        failures=$((failures + 1))
    fi

    if [ "$failures" -eq 0 ]; then
        log_ok "Sysroot structure verified (triple: $triple)"
    else
        log_warn "$failures sysroot check(s) failed -- compilation may encounter issues"
    fi
}

# -- Main entry point ----------------------------------------------------------

sysroot_debian() {
    local sysroot_dir="$1"
    local arch="$TARGET_DEBIAN_ARCH"

    require_cmd ar "binutils (ar is needed to unpack .deb archives)"
    require_one_of "decompressing .deb data payloads" tar

    _deb_mirror_and_release "$arch"

    local idx
    idx="$(mktemp)"
    _deb_fetch_packages_index "$arch" "$idx"

    # Core C runtime and headers
    log_step "Installing C runtime and headers..."
    for pkg in $_DEB_CORE_PACKAGES; do
        _deb_install_package "$idx" "$pkg" "$sysroot_dir"
    done

    # C++ runtime
    log_step "Installing C++ runtime..."
    for pkg in $_DEB_CXX_PACKAGES; do
        _deb_install_package "$idx" "$pkg" "$sysroot_dir"
    done

    # libgcc-N-dev: provides libgcc.a, libgcc_eh.a, libgcc_s.so stub
    # These land in usr/lib/gcc/<triple>/<ver>/ -- exactly where clang looks
    local libgcc_dev
    libgcc_dev="$(_deb_find_versioned_pkg "$idx" "libgcc-" "-dev")" || true
    if [ -n "$libgcc_dev" ]; then
        log_step "Installing $libgcc_dev (GCC runtime dev: libgcc.a, libgcc_s.so stub)..."
        _deb_install_package "$idx" "$libgcc_dev" "$sysroot_dir"
    else
        log_warn "libgcc-N-dev not found in Packages index; C++ linking may fail"
    fi

    # libstdc++-N-dev: C++ headers + libstdc++.a + libstdc++.so stub
    local libstdcxx_dev
    libstdcxx_dev="$(_deb_find_versioned_pkg "$idx" "libstdc++-" "-dev")" || true
    if [ -n "$libstdcxx_dev" ]; then
        log_step "Installing $libstdcxx_dev (C++ headers and static library)..."
        _deb_install_package "$idx" "$libstdcxx_dev" "$sysroot_dir"
    else
        log_warn "libstdc++-N-dev not found; C++ headers unavailable"
    fi

    rm -f "$idx"

    log_step "Fixing absolute symlinks in sysroot..."
    _deb_fix_symlinks "$sysroot_dir"

    log_step "Verifying sysroot structure..."
    _deb_verify_sysroot "$sysroot_dir"
}
