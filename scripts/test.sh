#!/bin/zsh
# Runs the test suite with coverage and fails when ApartaVoiceCore's line coverage drops below MIN_COVERAGE.
# APARTA_INTEGRATION=1 also runs the tests that need real speech models on this Mac (Apple, Parakeet, Apple Intelligence).
set -euo pipefail
cd "$(dirname "$0")/.."
MIN_COVERAGE="${MIN_COVERAGE:-85}"
swift test --enable-code-coverage -Xswiftc -warnings-as-errors "$@"
BIN="$(swift build --show-bin-path)"
coverage() {
  xcrun llvm-cov report "$BIN/ApartaVoicePackageTests.xctest/Contents/MacOS/ApartaVoicePackageTests" \
    -instr-profile "$BIN/codecov/default.profdata" -ignore-filename-regex="$1"
}
# The limit applies to the logic in ApartaVoiceCore. The app target is mostly views and system access,
# so its numbers are printed for information only.
REPORT="$(coverage '(\.build|Tests|Vendor|Sources/ApartaVoice)/')"
print -r -- "$REPORT"
print "\nApp (nur zur Information):"
coverage '(\.build|Tests|Vendor|Sources/ApartaVoiceCore)/'
# TOTAL row: regions, missed, cover, functions, missed, cover, lines, missed, cover.
COVERED="$(print -r -- "$REPORT" | awk '$1 == "TOTAL" { sub("%", "", $10); print $10 }')"
if [[ -n "${GITHUB_STEP_SUMMARY:-}" ]]; then
  { print '### Testabdeckung ApartaVoiceCore'; print '```'; print -r -- "$REPORT"; print '```'; } >> "$GITHUB_STEP_SUMMARY"
fi
if (( COVERED < MIN_COVERAGE )); then
  print "Zeilenabdeckung ${COVERED} % liegt unter ${MIN_COVERAGE} %" >&2
  exit 1
fi
print "Zeilenabdeckung ${COVERED} % (Minimum ${MIN_COVERAGE} %)"
