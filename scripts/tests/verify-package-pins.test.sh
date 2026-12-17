#!/usr/bin/env bash
# Tests for scripts/ci/verify-package-pins.sh using a throwaway checkout. Needs jq and git.
set -uo pipefail
verify="$(cd "$(dirname "$0")/../ci" && pwd)/verify-package-pins.sh"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
pass=0
fail=0
mkdir -p "$work/checkouts/dep"
git -C "$work/checkouts/dep" init -q
git -C "$work/checkouts/dep" -c user.name=t -c user.email=t@example.com commit -q --allow-empty -m one
rev="$(git -C "$work/checkouts/dep" rev-parse HEAD)"
pins() { printf '{"pins":[{"identity":"dep","state":{"revision":"%s"}}]}' "$1" > "$work/Package.resolved"; }
expect() { # description expected(ok|bad)
  local out status
  out="$("$verify" "$work/checkouts" "$work/Package.resolved" 2>&1)"; status=$?
  if { [ "$2" = ok ] && [ "$status" -eq 0 ]; } || { [ "$2" = bad ] && [ "$status" -ne 0 ]; }; then
    pass=$((pass + 1))
  else
    fail=$((fail + 1)); echo "FAIL: $1 (status $status)"; echo "$out"
  fi
}
pins "$rev";                             expect "checkout at the pinned revision" ok
pins "0000000000000000000000000000000000000000"; expect "checkout at another revision" bad
pins "$rev"; echo x > "$work/checkouts/dep/stray"; expect "checkout with local changes" bad
rm "$work/checkouts/dep/stray"
mv "$work/checkouts/dep" "$work/checkouts/other"; expect "pinned package missing from the cache" bad
echo "verify-package-pins tests: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
