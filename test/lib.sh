# Tiny TAP-style helpers shared by the test files.
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
pass=0 fail=0 skip=0
ok()      { pass=$((pass + 1)); printf 'ok %d - %s\n' $((pass + fail + skip)) "$1"; }
not_ok()  { fail=$((fail + 1)); printf 'not ok %d - %s\n' $((pass + fail + skip)) "$1"; [ -n "${2-}" ] && printf '#   %s\n' "$2"; return 0; }
skipped() { skip=$((skip + 1)); printf 'ok %d - %s # SKIP %s\n' $((pass + fail + skip)) "$1" "$2"; }
check()   { if [ "$2" = "$3" ]; then ok "$1"; else not_ok "$1" "expected $(printf %q "$2"), got $(printf %q "$3")"; fi; }
check_rc() { if [ "$2" -eq "$3" ]; then ok "$1"; else not_ok "$1" "expected exit $2, got $3"; fi; }
has()     { case $3 in *"$2"*) ok "$1" ;; *) not_ok "$1" "$(printf %q "$3") lacks $(printf %q "$2")" ;; esac; }
finish()  { printf '# %s: %d passed, %d failed, %d skipped\n' "$(basename "$0")" "$pass" "$fail" "$skip"; [ "$fail" -eq 0 ]; }
# Run ac; AC_BASH=/bin/bash runs it under another bash (macOS 3.2 in CI).
ac() { if [ -n "${AC_BASH-}" ]; then "$AC_BASH" "$ROOT/bin/ac" "$@"; else "$ROOT/bin/ac" "$@"; fi; }
TAB=$'\t'
