#!/usr/bin/env bash
# Task 8.8: proves the capture-to-category journey suite (injected valid, invalid, duplicate and
# missing-card captures through the picker, Skip, Inbox, Discard, Undo and the manual fallback) ran and
# passed inside the full simulator test run, by reading that run's result bundle.
# Usage: verify-capture-journey.sh [result-bundle]   (default build/results/unit/TestResults.xcresult)
# Output: build/capture-journey-results.json (kept in the unit-test results artifact).
set -euo pipefail
cd "$(dirname "$0")/../.."
mkdir -p build
# The suite is "Capture to category journey" (its @Suite display name) in
# TapSpendTests/CaptureToCategoryJourneyTests.swift.
VERIFY_OUTPUT_JSON=build/capture-journey-results.json \
  scripts/ci/verify-test-suite.sh "${1:-build/results/unit/TestResults.xcresult}" "Capture journey test" \
  "Capture to category journey" "CaptureToCategoryJourneyTests"
