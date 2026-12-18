#!/usr/bin/env bash
# Builds the app and its unit and UI test bundles for the Simulator once, then packs the products
# (including the .xctestrun file) into build/test-products.tar so test jobs can run them with
# `test-without-building` (see run-tests-without-building.sh).
set -euo pipefail
cd "$(dirname "$0")/.."/..
mkdir -p build
UDID="$(scripts/ci/pick-simulator.sh)"
set -o pipefail
xcodebuild build-for-testing \
  -project TapSpend.xcodeproj \
  -scheme TapSpend \
  -destination "platform=iOS Simulator,id=$UDID" \
  -derivedDataPath build/DerivedData \
  CODE_SIGNING_ALLOWED=NO | tee build/xcodebuild-build-for-testing.log | tail -n 40
# tar keeps the executable bits and symlinks that the artifact zip would drop.
tar -cf build/test-products.tar -C build/DerivedData/Build Products
ls -l build/test-products.tar
