#!/usr/bin/env python3
"""Convert absolute symlinks inside a sysroot to relative ones.

Absolute symlinks break clang's --sysroot because the kernel resolves them
outside the sysroot boundary.  This script rewrites them so that every
symlink target is expressed relative to the symlink's own directory,
staying within the sysroot tree.
"""

import os
import sys


def fix_symlinks(sysroot: str) -> int:
    fixed = 0
    errors = 0
    sysroot = os.path.realpath(sysroot)

    for dirpath, _dirs, files in os.walk(sysroot, followlinks=False):
        for name in files:
            path = os.path.join(dirpath, name)
            if not os.path.islink(path):
                continue
            target = os.readlink(path)
            if not os.path.isabs(target):
                continue
            # Rewrite: make target relative from the link's directory
            # treating sysroot as the filesystem root
            new_target = os.path.relpath(
                os.path.join(sysroot, target.lstrip("/")),
                os.path.dirname(path),
            )
            try:
                os.unlink(path)
                os.symlink(new_target, path)
                fixed += 1
            except OSError as exc:
                print(f"  error fixing {path}: {exc}", file=sys.stderr)
                errors += 1

    if fixed:
        print(f"  fixed {fixed} absolute symlink(s)")
    return errors


if __name__ == "__main__":
    if len(sys.argv) != 2:
        print(f"usage: {sys.argv[0]} <sysroot>", file=sys.stderr)
        sys.exit(1)
    sys.exit(fix_symlinks(sys.argv[1]))
