#!/usr/bin/env bash
# Task 6.6: proves the Wallet-field capture smoke suite ran and passed inside the full
# simulator test run, by reading that run's result bundle (no second simulator launch).
# Usage: verify-capture-smoke.sh [result-bundle]   (default build/results/unit/TestResults.xcresult)
# Output: build/capture-smoke-results.json (kept in the unit-test results artifact).
set -euo pipefail
cd "$(dirname "$0")/../.."
mkdir -p build
# The suite is "Capture smoke" (its @Suite display name) in TapSpendTests/CaptureSmokeTests.swift.
VERIFY_OUTPUT_JSON=build/capture-smoke-results.json \
  scripts/ci/verify-test-suite.sh "${1:-build/results/unit/TestResults.xcresult}" "Capture smoke test" \
  "Capture smoke" "CaptureSmokeTests"
