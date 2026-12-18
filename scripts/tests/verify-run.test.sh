#!/usr/bin/env bash
# Tests for scripts/ci/verify-run.sh with canned `xcresulttool get test-results tests` JSON.
# Needs jq. A run with no tests, a failed or skipped test, or an empty required suite must fail.
set -uo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
verify="$here/../ci/verify-run.sh"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
pass=0
fail=0
suite() { # name result -> a suite with one test case
  printf '{"nodeType":"Test Suite","name":"%s","children":[{"nodeType":"Test Case","name":"t()","nodeIdentifier":"%s/t()","result":"%s"}]}' "$1" "$1" "$2"
}
printf '{"testNodes":[%s,%s]}' "$(suite A Passed)" "$(suite B Passed)" > "$work/pass.json"
printf '{"testNodes":[%s,%s]}' "$(suite A Passed)" "$(suite B Skipped)" > "$work/skipped.json"
printf '{"testNodes":[%s]}' "$(suite A Failed)" > "$work/failed.json"
printf '{"testNodes":[{"nodeType":"Test Suite","name":"A","children":[]}]}' > "$work/empty.json"
check() { # description expected-status fixture required-suite...
  local description="$1" expected="$2" fixture="$3"
  shift 3
  local out status
  out="$("$verify" --json "$work/$fixture" unused.xcresult "Run" "$@" 2>&1)"
  status=$?
  if { [ "$expected" = ok ] && [ "$status" -eq 0 ]; } || { [ "$expected" = bad ] && [ "$status" -ne 0 ]; }; then
    pass=$((pass + 1))
  else
    fail=$((fail + 1)); echo "FAIL: $description (status $status)"; echo "$out"
  fi
}
check "all tests passed"                 ok  pass.json
check "required suites that ran"         ok  pass.json A B
check "a required suite that is missing" bad pass.json A C
check "a skipped test"                   bad skipped.json
check "a failed test"                    bad failed.json
check "a run with zero tests"            bad empty.json
mkdir -p "$work/src"
printf '@Test func a() {}\n@Test func b() {}\n' > "$work/src/T.swift"
printf '{"testNodes":[%s,%s]}' "$(suite A Passed)" "$(suite B Passed)" > "$work/two.json"
printf '{"testNodes":[%s]}' "$(suite A Passed)" > "$work/one.json"
check_source() { # description expected-status fixture
  local out status
  out="$("$verify" --json "$work/$3" --expect-source "$work/src" unused.xcresult "Run" 2>&1)"
  status=$?
  if { [ "$2" = ok ] && [ "$status" -eq 0 ]; } || { [ "$2" = bad ] && [ "$status" -ne 0 ]; }; then
    pass=$((pass + 1))
  else
    fail=$((fail + 1)); echo "FAIL: $1 (status $status)"; echo "$out"
  fi
}
check_source "every declared test reported"   ok  two.json
check_source "fewer tests than declared"      bad one.json
echo "verify-run tests: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
