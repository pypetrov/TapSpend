#!/usr/bin/env bash
# Verifies from an existing .xcresult that the named test suite(s) really ran and all passed.
# Reads the result bundle a full `xcodebuild test` already produced, so nothing is re-run.
# A name filter that matches nothing is a failure, as is a suite with no test cases or any
# test case whose result is not "Passed" (including skipped ones).
#
# Usage: verify-test-suite.sh [--json FILE] <result-bundle> <label> <suite-name>...
#   --json FILE  read `xcresulttool get test-results tests` JSON from FILE (used by the tests)
# Writes the matched cases to $VERIFY_OUTPUT_JSON when set and a line to $GITHUB_STEP_SUMMARY.
set -euo pipefail

json_file=""
if [ "${1:-}" = "--json" ]; then
  json_file="${2:?--json needs a file}"
  shift 2
fi
[ "$#" -ge 3 ] || { echo "usage: $0 [--json FILE] <result-bundle> <label> <suite-name>..." >&2; exit 64; }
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

names_json="$(printf '%s\n' "$@" | jq -R . | jq -sc .)"
summary="$(jq -c --argjson names "$names_json" '
  [.. | objects | select(.nodeType? == "Test Suite" and ([.name] | inside($names)))] as $suites
  | ($suites
     | map([.. | objects | select(.nodeType? == "Test Case")])
     | add // []
     | unique_by(.nodeIdentifier // .name)) as $cases
  | { suites: ($suites | length),
      total: ($cases | length),
      passed: ($cases | map(select(.result == "Passed")) | length),
      notPassed: ($cases | map(select(.result != "Passed") | {name, result})) }
' "$json_file")"
[ -z "${VERIFY_OUTPUT_JSON:-}" ] || echo "$summary" > "$VERIFY_OUTPUT_JSON"

fail() { echo "::error::$label: $1"; exit 1; }
[ "$(jq '.suites' <<<"$summary")" -gt 0 ] || fail "suite not found in the results ($*); it did not run"
total="$(jq '.total' <<<"$summary")"
[ "$total" -gt 0 ] || fail "the suite ran zero tests"
if [ "$(jq '.notPassed | length' <<<"$summary")" -gt 0 ]; then
  jq -r '.notPassed[] | "  not passed: \(.name) = \(.result)"' <<<"$summary"
  fail "some tests did not pass"
fi
message="$label passed: $total tests in suite \"$*\" (verified from the full test run)"
echo "$message"
[ -z "${GITHUB_STEP_SUMMARY:-}" ] || echo "$message" >> "$GITHUB_STEP_SUMMARY"
