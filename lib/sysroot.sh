#!/bin/sh
# lib/sysroot.sh -- Dispatches sysroot acquisition to the right module.
# Requires: TARGET_* variables set by parse_target(), XCROSS_PREFIX set.
#
# After acquire_sysroot returns:
#   XCROSS_SYSROOT              path to the sysroot directory
#   XCROSS_RISCV_GCC_PREFIX     (RISC-V only) GCC toolchain prefix above sysroot

acquire_sysroot() {
    local marker_dir="$XCROSS_PREFIX/sysroots/$TARGET_TRIPLE"
    XCROSS_SYSROOT=""
    XCROSS_RISCV_GCC_PREFIX=""

    # -- Fast path: Debian sysroot already downloaded ----------------------
    if [ "$TARGET_SYSROOT_TYPE" = "debian" ]; then
        if [ -d "$marker_dir/usr/include" ] && \
           [ -n "$(ls "$marker_dir/usr/include" 2>/dev/null)" ]; then
            log_ok "Sysroot already present at $marker_dir"
            XCROSS_SYSROOT="$marker_dir"
            return 0
        fi
    fi

    # -- Fast path: RISC-V marker file present -----------------------------
    if [ "$TARGET_SYSROOT_TYPE" = "riscv-build" ]; then
        if [ -f "$marker_dir/.riscv_prefix" ]; then
            . "$SCRIPT_DIR/lib/sysroot/riscv_build.sh"
            sysroot_riscv_build "$marker_dir"
            return 0
        fi
    fi

    # -- Acquire -----------------------------------------------------------
    mkdir -p "$marker_dir"

    case "$TARGET_SYSROOT_TYPE" in
        debian)
            . "$SCRIPT_DIR/lib/sysroot/debian.sh"
            sysroot_debian "$marker_dir"
            XCROSS_SYSROOT="$marker_dir"
            ;;
        newlib)
            . "$SCRIPT_DIR/lib/sysroot/newlib.sh"
            sysroot_newlib "$marker_dir"
            XCROSS_SYSROOT="$marker_dir"
            ;;
        riscv-build)
            . "$SCRIPT_DIR/lib/sysroot/riscv_build.sh"
            # sysroot_riscv_build sets XCROSS_SYSROOT and XCROSS_RISCV_GCC_PREFIX
            sysroot_riscv_build "$marker_dir"
            ;;
        *)
            die "Unknown sysroot type: '$TARGET_SYSROOT_TYPE'"
            ;;
    esac

    log_ok "Sysroot ready at $XCROSS_SYSROOT"
}
