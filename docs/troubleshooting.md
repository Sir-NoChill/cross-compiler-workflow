# Troubleshooting

## Linker errors

### `cannot open crtbeginS.o` / `unable to find library -lgcc`

The GCC runtime directory was not found inside the sysroot.

**Cause:** `libgcc-N-dev` was not downloaded, or the GCC version directory path
does not match the expected pattern `usr/lib/gcc/<triple>/<ver>/`.

**Fix:**
```sh
# Check what's in the GCC dir inside the sysroot
ls sysroots/arm-linux-gnueabihf/usr/lib/gcc/

# If empty, the package wasn't downloaded. Delete the sysroot and re-run:
rm -rf sysroots/arm-linux-gnueabihf
./setup_cross_clang.sh armv7
```

**Diagnosis:** run the wrapper with `-v` to see the full linker command:
```sh
clang-armv7 hello.c -o hello -v 2>&1 | grep '^\s*".*ld'
```
Check that the `-L` path in the command exists and contains `libgcc.a`.

---

### `unable to find library -lstdc++`

**Cause:** `libstdc++-N-dev` is missing or the `libstdc++.so` stub is not in the
GCC version directory.

**Fix:** Same as above -- delete and re-run to re-download the packages.

```sh
# Verify the stub is present
ls sysroots/arm-linux-gnueabihf/usr/lib/gcc/arm-linux-gnueabihf/12/libstdc++.so
```

---

### `fatal error: 'linux/errno.h' file not found`

**Cause:** `linux-libc-dev` was not downloaded.

**Fix:**
```sh
ls sysroots/arm-linux-gnueabihf/usr/include/linux/
# If missing, re-run:
rm -rf sysroots/arm-linux-gnueabihf && ./setup_cross_clang.sh armv7
```

---

### `cannot open Scrt1.o` / `cannot open crt1.o`

**Cause:** `libc6-dev` was not downloaded or extracted.

**Fix:** Delete sysroot and re-run.

---

## Header errors

### `'bits/wordsize.h' file not found`

**Cause:** The wrong sysroot is being used for the target architecture.  For
example, using an ARM sysroot for an x86_64 target.

Each target triple gets its own sysroot directory under `sysroots/`.  If you
set `XCROSS_PREFIX` to a path that already contains a sysroot from a different
target, headers will be wrong.

**Fix:** Ensure each target has its own sysroot directory.

---

### `'c++config.h' file not found`

**Cause:** The architecture-specific C++ config header is missing.  This lives at
`usr/include/<triple>/c++/<ver>/bits/c++config.h` and comes from `libstdc++-N-dev`.

**Fix:** Delete sysroot and re-run.

---

## QEMU errors

### `wrong ELF class: ELFCLASS64`

A 32-bit cross-compiled binary is being run without QEMU, or QEMU is finding a
64-bit library instead of the target's 32-bit one.

**Fix:** Always use the explicit `ld.so --library-path` invocation:

```sh
SYSROOT="sysroots/arm-linux-gnueabihf"
qemu-arm-static \
  "$SYSROOT/lib/arm-linux-gnueabihf/ld-linux-armhf.so.3" \
  --library-path "$SYSROOT/lib/arm-linux-gnueabihf:$SYSROOT/usr/lib/arm-linux-gnueabihf" \
  ./binary
```

Do **not** use `qemu-arm-static -L $SYSROOT ./binary` -- this form is unreliable
on hosts where `/lib` is a symlink to `/usr/lib` (Arch Linux, NixOS, etc.).

---

### `No such file or directory` running QEMU

The dynamic linker path inside the ELF interpreter section does not exist in the
sysroot.

**Diagnosis:**
```sh
llvm-readelf -l ./binary | grep interpreter
# e.g.: [Requesting program interpreter: /lib/ld-linux-armhf.so.3]

# Check it exists in the sysroot:
ls -la sysroots/arm-linux-gnueabihf/lib/ld-linux-armhf.so.3
```

If the symlink is broken:
```sh
# Re-run symlink fix
python3 lib/fix_symlinks.py sysroots/arm-linux-gnueabihf
```

---

### QEMU: `Illegal instruction`

The binary was compiled for a higher microarchitecture level than the QEMU version
supports, or for a RISC-V extension not enabled in QEMU.

For x86-64: `qemu-x86_64` does not emulate AVX-512.  Use `-march=x86-64-v3`
or lower, or test on real hardware.

For RISC-V: use `qemu-riscv64 -cpu rv64,v=true` for Vector-enabled binaries.

---

## clang errors

### `unsupported argument 'armv7-a' to option '-march='`

**Cause:** The wrapper was generated with a bug where multiple flags were merged
into one quoted argument.

**Fix:** Delete the wrappers and regenerate:
```sh
rm bin/clang-armv7 bin/clang++-armv7
./setup_cross_clang.sh armv7 --no-verify
```

Check the wrapper content looks correct:
```sh
cat bin/clang-armv7
# Each flag should be separately single-quoted:
# exec '/usr/bin/clang' '--target=arm-linux-gnueabihf' '--sysroot=...' '-march=armv7-a' ...
```

---

### `clang: error: no such file or directory: ' --sysroot=...'` (space in path)

Same root cause as above -- wrapper generation bug.  Delete and regenerate.

---

## Sysroot download errors

### `Package 'libgcc-s1' not found in Packages index`

**Cause:** Either the Debian mirror is down, or the package name has changed
between Debian releases.

**Fix:**
```sh
# Try an alternative mirror in .env:
echo 'XCROSS_DEBIAN_MIRROR=http://debian.mirror.example.com/debian' >> .env

# Or verify the package exists manually:
curl -s "http://ftp.debian.org/debian/dists/bookworm/main/binary-armhf/Packages.gz" \
  | zcat | grep '^Package: libgcc'
```

---

### Download timeout / slow mirror

```sh
# Use a geographically closer mirror in .env:
XCROSS_DEBIAN_MIRROR=http://ftp.us.debian.org/debian    # US
XCROSS_DEBIAN_MIRROR=http://ftp.de.debian.org/debian    # Germany
XCROSS_DEBIAN_MIRROR=http://ftp.jp.debian.org/debian    # Japan
```

---

## Space issues

### `No space left on device` during sysroot download

The Debian sysroot packages can be up to ~300 MB per target.  Ensure you have at
least 500 MB free in the project directory.

For RISC-V Linux, ensure ~10 GB free before running (see the
[RISC-V guide](riscv.md)).

---

## Debugging the script

```sh
# See exactly what clang passes to the linker
clang-armv7 hello.c -v 2>&1

# See what the wrapper contains
cat bin/clang-armv7

# Dry-run (no downloads)
./setup_cross_clang.sh --dry-run armv7

# Run a specific test suite
bash tests/run_tests.sh test_parse_target.sh

# Verify a specific toolchain manually
XCROSS_PREFIX=. XCROSS_SYSROOT=sysroots/arm-linux-gnueabihf \
XCROSS_LLVM_READELF=$(command -v llvm-readelf) \
bash -c '. lib/common.sh; . lib/target.sh; . lib/verify.sh; \
  parse_target armv7; verify_toolchain armv7'
```
