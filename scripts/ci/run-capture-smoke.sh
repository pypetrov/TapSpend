#!/usr/bin/env bash
# Runs only the capture smoke suite (task 6.6) against the build the full test step produced,
# and fails unless the suite really executed and passed. A filter that matches nothing makes
# xcodebuild succeed, so the log is checked for the suite's own result line.
# Used only on the macOS CI runner. Output: build/capture-smoke.log, build/CaptureSmoke.xcresult.
set -euo pipefail

readonly SUITE_ID="TapSpendTests/CaptureSmokeTests"
readonly SUITE_NAME="Capture smoke"
readonly LOG="build/capture-smoke.log"

cd "$(dirname "$0")/../.."
mkdir -p build
rm -rf build/CaptureSmoke.xcresult

udid="$(scripts/ci/pick-simulator.sh)"
xcodebuild test-without-building \
  -project TapSpend.xcodeproj \
  -scheme TapSpend \
  -destination "platform=iOS Simulator,id=$udid" \
  -derivedDataPath build/DerivedData \
  -resultBundlePath build/CaptureSmoke.xcresult \
  -only-testing:"$SUITE_ID" \
  CODE_SIGNING_ALLOWED=NO 2>&1 | tee "$LOG" | tail -n 40

# xcodebuild passed (pipefail). Now prove the suite ran: its pass line and a nonzero test count.
grep -Fq "✔ Suite \"$SUITE_NAME\" passed" "$LOG" \
  || { echo "::error::Suite \"$SUITE_NAME\" did not run or did not pass"; exit 1; }
tests="$(sed -nE 's/^✔ Test run with ([0-9]+) tests?.*/\1/p' "$LOG" | tail -n 1)"
[ "${tests:-0}" -gt 0 ] \
  || { echo "::error::The smoke run reported no executed tests"; exit 1; }

message="Capture smoke test passed: $tests tests in suite \"$SUITE_NAME\""
echo "$message"
[ -z "${GITHUB_STEP_SUMMARY:-}" ] || echo "$message" >> "$GITHUB_STEP_SUMMARY"
