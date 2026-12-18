#!/usr/bin/env bash
# Runs already-built tests (the products of build-for-testing, extracted to build/Products) on a
# Simulator that `boot-simulator.sh start` began booting earlier in the job. Extra arguments go to
# xcodebuild, for example `-only-testing:...`.
# Every log line is prefixed with the seconds since xcodebuild started, to show where time goes.
# Output: build/results/<name>/TestResults.xcresult and build/results/<name>/xcodebuild-test.log
# Usage: run-tests-without-building.sh <name> [xcodebuild argument...]
set -euo pipefail
cd "$(dirname "$0")/../.."
[ "$#" -ge 1 ] || { echo "usage: $0 <name> [xcodebuild argument...]" >&2; exit 64; }
name="$1"
shift
xctestruns=(build/Products/*.xctestrun)
[ "${#xctestruns[@]}" -eq 1 ] && [ -f "${xctestruns[0]}" ] \
  || { echo "::error::expected exactly one .xctestrun in build/Products, found: ${xctestruns[*]}"; exit 1; }
results="build/results/$name"
rm -rf "$results"
mkdir -p "$results"
UDID="$(scripts/ci/boot-simulator.sh wait)"
set -o pipefail
xcodebuild test-without-building \
  -xctestrun "${xctestruns[0]}" \
  -destination "id=$UDID" \
  -resultBundlePath "$results/TestResults.xcresult" \
  "$@" | perl -MTime::HiRes=time -pe 'BEGIN { $| = 1; $t = time } printf "[%5.0fs] ", time - $t' \
  | tee "$results/xcodebuild-test.log" | tail -n 60
