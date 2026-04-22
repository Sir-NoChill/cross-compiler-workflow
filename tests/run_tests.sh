#!/bin/sh
# tests/run_tests.sh -- Test runner
#
# Usage: sh tests/run_tests.sh [test_file_pattern]
# Each test_*.sh file exposes a _TEST_SUITE variable listing its test functions.

set -e

TESTS_DIR="$(cd "$(dirname "$0")" && pwd)"
SCRIPT_DIR="$(cd "$TESTS_DIR/.." && pwd)"

# -- Test framework -----------------------------------------------------------

_pass=0
_fail=0
_current_test=''

_ok() {
    _pass=$(( _pass + 1 ))
}

_fail() {
    _fail=$(( _fail + 1 ))
    printf '  FAIL  [%s]  %s\n' "$_current_test" "$*" >&2
}

# assert_eq <got> <expected> [label]
assert_eq() {
    if [ "$1" = "$2" ]; then
        _ok
    else
        _fail "${3:+$3: }got='$1'  expected='$2'"
    fi
}

# assert_empty <value> [label]
assert_empty() {
    if [ -z "$1" ]; then
        _ok
    else
        _fail "${2:+$2: }expected empty, got='$1'"
    fi
}

# assert_nonempty <value> [label]
assert_nonempty() {
    if [ -n "$1" ]; then
        _ok
    else
        _fail "${2:+$2: }expected non-empty value"
    fi
}

# assert_file_exists <path> [label]
assert_file_exists() {
    if [ -f "$1" ]; then
        _ok
    else
        _fail "${2:+$2: }file not found: $1"
    fi
}

# assert_executable <path> [label]
assert_executable() {
    if [ -x "$1" ]; then
        _ok
    else
        _fail "${2:+$2: }not executable: $1"
    fi
}

# assert_contains <string> <substring> [label]
assert_contains() {
    case "$1" in
        *"$2"*) _ok ;;
        *) _fail "${3:+$3: }'$1' does not contain '$2'" ;;
    esac
}

# assert_exits_nonzero <command...>  -- passes if the command exits with non-zero status
assert_exits_nonzero() {
    if ( "$@" ) 2>/dev/null; then
        _fail "expected non-zero exit from: $*"
    else
        _ok
    fi
}

# run_test <function_name>
# Captures stdout from the test body so log_step/log_info noise doesn't
# intermix with the result line. Stderr (FAIL messages) still surfaces.
run_test() {
    _current_test="$1"
    printf '  %-40s' "$1"
    "$1" >/dev/null
    printf '\n'
}

# -- Source libraries (without executing) ------------------------------------

# Override die() in test context: record failure without exiting the runner
die() {
    _fail "die() called: $*"
    # Exit the subshell that called us so the test stops cleanly
    exit 1
}

. "$SCRIPT_DIR/lib/common.sh"
# Re-override die() after common.sh redefines it
die() {
    printf 'die: %s\n' "$*" >&2
    exit 1
}
. "$SCRIPT_DIR/lib/target.sh"

# -- Load and run test suites -------------------------------------------------

_pattern="${1:-test_*.sh}"

for _f in "$TESTS_DIR"/$_pattern; do
    [ -f "$_f" ] || continue
    _suite_name="$(basename "$_f" .sh)"
    printf '\n%s\n' "$_suite_name"
    printf '%0.s-' $(seq 1 40); printf '\n'

    # Each test file must define _TEST_SUITE listing its test function names
    _TEST_SUITE=''
    . "$_f"

    if [ -z "$_TEST_SUITE" ]; then
        printf '  (no _TEST_SUITE defined in %s)\n' "$_f"
        continue
    fi

    for _fn in $_TEST_SUITE; do
        run_test "$_fn"
    done
done

# -- Summary ------------------------------------------------------------------

printf '\n'
printf '%d passed, %d failed\n' "$_pass" "$_fail"
[ "$_fail" -eq 0 ]
