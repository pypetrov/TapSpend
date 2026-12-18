#!/usr/bin/env bash
# Tests for scripts/ci/export-screenshots.sh with a stand-in `xcrun` that writes an exported-
# attachments folder the way `xcresulttool export attachments` does (UUID file names + manifest).
set -uo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
script="$here/../ci/export-screenshots.sh"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/bin" "$work/Results.xcresult"
cat > "$work/bin/xcrun" <<'FAKE'
#!/usr/bin/env bash
out=""
while [ "$#" -gt 0 ]; do [ "$1" = "--output-path" ] && out="$2"; shift; done
printf 'png-a' > "$out/AAAA.png"
printf 'png-b' > "$out/BBBB.png"
printf 'png-c' > "$out/CCCC.png"
printf 'plist' > "$out/DDDD"
cat > "$out/manifest.json" <<'JSON'
[{"testIdentifier":"T/testTour()","attachments":[
 {"exportedFileName":"AAAA.png","suggestedHumanReadableName":"dark-axl_settings_0_11111111-2222-3333-4444-555555555555.png"},
 {"exportedFileName":"BBBB.png","suggestedHumanReadableName":"dark-axl_settings_1_66666666-7777-8888-9999-000000000000.png"},
 {"exportedFileName":"CCCC.png","isAssociatedWithFailure":true,"suggestedHumanReadableName":"picker-did-not-close_2_AAAAAAAA-7777-8888-9999-000000000000.png"},
 {"exportedFileName":"DDDD","suggestedHumanReadableName":"UI Snapshot 2026-12-18 at 10.10.28 PM"}]}]
JSON
FAKE
chmod +x "$work/bin/xcrun"
pass=0; fail=0
expect() { if [ "$2" = "$3" ]; then pass=$((pass + 1)); else fail=$((fail + 1)); echo "FAIL: $1 (got '$2', want '$3')"; fi; }
PATH="$work/bin:$PATH" "$script" "$work/Results.xcresult" "$work/out" > /dev/null
expect "first attachment gets its plain name" "$(cat "$work/out/dark-axl_settings.png" 2>/dev/null)" "png-a"
expect "a repeated name gets a counter" "$(cat "$work/out/dark-axl_settings-2.png" 2>/dev/null)" "png-b"
expect "a failure attachment is prefixed" "$(cat "$work/out/failure-picker-did-not-close.png" 2>/dev/null)" "png-c"
expect "a name with dots in a time keeps its whole name" "$(cat "$work/out/UI-Snapshot-2026-12-18-at-10.10.28-PM" 2>/dev/null)" "plist"
PATH="$work/bin:$PATH" "$script" "$work/missing.xcresult" "$work/out2" > /dev/null
expect "a missing bundle is not an error" "$?" "0"
"$script" onlyone > /dev/null 2>&1
expect "wrong arguments fail" "$?" "2"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
