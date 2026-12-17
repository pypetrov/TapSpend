#!/usr/bin/env bash
# Proves cached SwiftPM checkouts are exactly what Package.resolved pins, so a stale or
# tampered dependency cache cannot produce a passing build on unpinned code.
# Each pinned package must be checked out at the pinned revision with no local changes.
#
# Usage: verify-package-pins.sh <checkouts-dir> [Package.resolved]
set -euo pipefail
checkouts="${1:?usage: $0 <checkouts-dir> [Package.resolved]}"
resolved="${2:-$(dirname "$0")/../../Package.resolved}"
command -v jq >/dev/null || { echo "::error::jq is required to read $resolved"; exit 69; }

count=0
while IFS=$'\t' read -r identity revision; do
  dir="$checkouts/$identity"
  [ -d "$dir" ] || { echo "::error::Pinned package $identity is not checked out in $checkouts"; exit 1; }
  actual="$(git -C "$dir" rev-parse HEAD)"
  [ "$actual" = "$revision" ] \
    || { echo "::error::$identity is at $actual but Package.resolved pins $revision"; exit 1; }
  [ -z "$(git -C "$dir" status --porcelain)" ] \
    || { echo "::error::$identity has local modifications"; exit 1; }
  count=$((count + 1))
done < <(jq -r '.pins[] | [.identity, .state.revision] | @tsv' "$resolved")
[ "$count" -gt 0 ] || { echo "::error::No pins found in $resolved"; exit 1; }
echo "Verified $count pinned package(s) in $checkouts"
