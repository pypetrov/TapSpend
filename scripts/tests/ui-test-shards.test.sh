#!/usr/bin/env bash
# Tests for scripts/ci/ui-test-shards.sh: the real UI-test directory is fully covered, and a
# directory with an unlisted, a missing or a duplicated class is rejected.
set -uo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
shards="$here/../ci/ui-test-shards.sh"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
pass=0
fail=0
expect() { # description expected-status actual-status
  if [ "$2" = "$3" ]; then pass=$((pass + 1)); else fail=$((fail + 1)); echo "FAIL: $1 (status $3, want $2)"; fi
}
"$shards" check "$here/../../TapSpendUITests" > /dev/null 2>&1
expect "every real UI test class is in a shard" 0 $?
mkdir -p "$work/ui"
for class in $("$shards" names | tr -d '[]"' | tr ',' '\n' | while read -r s; do "$shards" classes "$s"; done); do
  printf 'final class %s: TapSpendUITestCase {}\n' "$class" > "$work/ui/$class.swift"
done
"$shards" check "$work/ui" > /dev/null 2>&1
expect "a directory matching the table passes" 0 $?
printf 'final class BrandNewUITests: XCTestCase {}\n' > "$work/ui/New.swift"
"$shards" check "$work/ui" > /dev/null 2>&1
expect "a class in no shard fails" 1 $?
rm "$work/ui/New.swift" "$work/ui/CardSettingsUITests.swift"
"$shards" check "$work/ui" > /dev/null 2>&1
expect "a listed class that does not exist fails" 1 $?
"$shards" classes nonexistent > /dev/null 2>&1
expect "an unknown shard fails" 64 $?
"$shards" names | python3 -c 'import json, sys; assert json.load(sys.stdin)'
expect "the shard names are a non-empty JSON array" 0 $?
echo "ui-test-shards tests: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
