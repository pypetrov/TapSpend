#!/usr/bin/env bash
# Tests for scripts/ci/verify-test-suite.sh using canned `xcresulttool get test-results tests` JSON.
# Needs jq. A suite that is missing, empty, failed or skipped must fail the check.
set -uo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
verify="$here/../ci/verify-test-suite.sh"
pass=0
fail=0
check() { # description expected-status fixture suite-name...
  local description="$1" expected="$2" fixture="$3"
  shift 3
  local out status
  out="$("$verify" --json "$here/fixtures/$fixture" unused.xcresult "Smoke" "$@" 2>&1)"
  status=$?
  if { [ "$expected" = ok ] && [ "$status" -eq 0 ]; } || { [ "$expected" = bad ] && [ "$status" -ne 0 ]; }; then
    pass=$((pass + 1))
  else
    fail=$((fail + 1)); echo "FAIL: $description (status $status)"; echo "$out"
  fi
}
check "all smoke tests passed"           ok  xcresult-smoke-pass.json    "Capture smoke"
check "matches any listed suite name"    ok  xcresult-smoke-pass.json    "Nope" "Capture smoke"
check "ignores failures in other suites" ok  xcresult-smoke-pass.json    "Capture smoke"
check "a failed smoke test"              bad xcresult-smoke-failed.json  "Capture smoke"
check "a skipped smoke test"             bad xcresult-smoke-skipped.json "Capture smoke"
check "a suite with zero tests"          bad xcresult-smoke-empty.json   "Capture smoke"
check "a suite that did not run"         bad xcresult-smoke-missing.json "Capture smoke"
check "an unknown suite name"            bad xcresult-smoke-pass.json    "No such suite"
out="$(VERIFY_OUTPUT_JSON="$(mktemp)" "$verify" --json "$here/fixtures/xcresult-smoke-pass.json" x Smoke "Capture smoke" 2>&1)"
case "$out" in *"2 tests"*) pass=$((pass + 1)) ;; *) fail=$((fail + 1)); echo "FAIL: test count not reported: $out" ;; esac
echo "verify-test-suite tests: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
