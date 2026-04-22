#!/bin/sh
# lib/sysroot/newlib.sh -- Build newlib for a bare-metal target
#
# Requires: TARGET_TRIPLE, TARGET_MARCH, TARGET_MABI, TARGET_FLOAT_ABI set.
# Requires: XCROSS_CLANG, XCROSS_LLVM_AR, XCROSS_LLVM_RANLIB set by detect_llvm().

_NEWLIB_VERSION="${XCROSS_NEWLIB_VERSION:-4.4.0.20231231}"
_NEWLIB_URL="https://sourceware.org/pub/newlib/newlib-${_NEWLIB_VERSION}.tar.gz"

sysroot_newlib() {
    local sysroot_dir="$1"
    require_cmd make  "GNU make (for building newlib)"
    require_cmd gcc   "host GCC (for building newlib's build tools)"

    local build_dir
    build_dir="$(mktemp -d)"
    local src_dir="$build_dir/newlib-${_NEWLIB_VERSION}"
    local tarball="$build_dir/newlib.tar.gz"

    log_step "Downloading newlib ${_NEWLIB_VERSION}..."
    download "$_NEWLIB_URL" "$tarball"
    tar -xzf "$tarball" -C "$build_dir"
    rm -f "$tarball"

    # Build flags that mirror what we'll pass to clang
    local extra_cflags
    extra_cflags="$(target_extra_cflags)"

    log_step "Configuring newlib for $TARGET_TRIPLE..."
    mkdir -p "$build_dir/build"
    (
        cd "$build_dir/build" || exit 1
        CC_FOR_TARGET="$XCROSS_CLANG --target=$TARGET_TRIPLE $extra_cflags" \
        AR_FOR_TARGET="$XCROSS_LLVM_AR" \
        RANLIB_FOR_TARGET="$XCROSS_LLVM_RANLIB" \
        "$src_dir/configure" \
            --target="$TARGET_TRIPLE" \
            --prefix="$sysroot_dir" \
            --disable-newlib-supplied-syscalls \
            --enable-newlib-reent-small \
            --disable-newlib-fvwrite-in-streamio \
            --disable-newlib-wide-orient \
            --disable-newlib-io-float \
            --enable-lite-exit \
            --enable-newlib-global-atexit \
            --disable-nls
    ) || die "newlib configure failed"

    log_step "Building newlib (this may take a few minutes)..."
    make -C "$build_dir/build" -j"$(nproc 2>/dev/null || echo 4)" \
        || die "newlib build failed"

    log_step "Installing newlib to $sysroot_dir..."
    make -C "$build_dir/build" install \
        || die "newlib install failed"

    rm -rf "$build_dir"
}
