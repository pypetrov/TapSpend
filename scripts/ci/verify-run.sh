#!/usr/bin/env bash
# Verifies from a result bundle that a test run really ran: at least one test, every test
# passed (skipped counts as not passed), and each named suite (test class) ran at least one
# test. Catches a shard or `-only-testing` filter that silently matched nothing.
#
# Usage: verify-run.sh [--json FILE] <result-bundle> <label> [required-suite...]
#   --json FILE  read `xcresulttool get test-results tests` JSON from FILE (used by the tests)
set -euo pipefail
json_file=""
if [ "${1:-}" = "--json" ]; then
  json_file="${2:?--json needs a file}"
  shift 2
fi
[ "$#" -ge 2 ] || { echo "usage: $0 [--json FILE] <result-bundle> <label> [required-suite...]" >&2; exit 64; }
bundle="$1"
label="$2"
shift 2
command -v jq >/dev/null || { echo "::error::jq is required to read test results"; exit 69; }
if [ -z "$json_file" ]; then
  [ -d "$bundle" ] || { echo "::error::Result bundle not found: $bundle"; exit 1; }
  json_file="$(mktemp)"
  trap 'rm -f "$json_file"' EXIT
  xcrun xcresulttool get test-results tests --path "$bundle" > "$json_file"
fi
fail() { echo "::error::$label: $1"; exit 1; }
cases="$(jq '[.. | objects | select(.nodeType? == "Test Case")] | unique_by(.nodeIdentifier // .name)' "$json_file")"
total="$(jq 'length' <<<"$cases")"
[ "$total" -gt 0 ] || fail "ran zero tests"
if [ "$(jq 'map(select(.result != "Passed")) | length' <<<"$cases")" -gt 0 ]; then
  jq -r '.[] | select(.result != "Passed") | "  not passed: \(.name) = \(.result)"' <<<"$cases"
  fail "some tests did not pass"
fi
for suite in "$@"; do
  count="$(jq --arg s "$suite" '[.. | objects | select(.nodeType? == "Test Suite" and .name == $s)
      | .. | objects | select(.nodeType? == "Test Case")] | length' "$json_file")"
  [ "$count" -gt 0 ] || fail "suite $suite ran no tests"
done
message="$label passed: $total tests"
[ "$#" -eq 0 ] || message="$message in $# suites ($*)"
echo "$message"
[ -z "${GITHUB_STEP_SUMMARY:-}" ] || echo "$message" >> "$GITHUB_STEP_SUMMARY"
