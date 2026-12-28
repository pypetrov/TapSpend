#!/usr/bin/env bash
# Tests for scripts/ci/check-text-roles.sh on throwaway app folders.
set -uo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
script="$here/../ci/check-text-roles.sh"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
pass=0; fail=0
expect() { if [ "$2" = "$3" ]; then pass=$((pass + 1)); else fail=$((fail + 1)); echo "FAIL: $1 (got '$2', want '$3')"; fi; }
run() { "$script" "$work/app" "$work/allow.txt" > "$work/out" 2>&1; echo $?; }

mkdir -p "$work/app/Style" "$work/app/Home"
printf '# comment\nHome/Icon.swift:.font(.system(size: 56))\n' > "$work/allow.txt"
printf 'Text("a").textRole(.rowTitle)\nLabel("b", systemImage: "x").font(TextRole.rowDetail.font)\n' > "$work/app/Home/Good.swift"
printf 'let f = Font.system(.body).bold()\nText("a").font(.headline)\n' > "$work/app/Style/TextRole.swift"
printf 'Image(systemName: "x").font(.system(size: 56))\n' > "$work/app/Home/Icon.swift"
expect "roles, role fonts, Style/ and allowed pictures pass" "$(run)" "0"

printf 'Text("a").font(.headline)\n' > "$work/app/Home/Bad.swift"
expect "a direct text style fails" "$(run)" "1"
expect "the error names the file and line" "$(grep -c 'Home/Bad.swift:1:' "$work/out")" "1"
rm "$work/app/Home/Bad.swift"

for snippet in 'Text("a").fontWeight(.bold)' 'Text("a").bold()' 'Text("a").font(.system(size: 12))'; do
    printf '%s\n' "$snippet" > "$work/app/Home/Bad.swift"
    expect "flags: $snippet" "$(run)" "1"
done
rm "$work/app/Home/Bad.swift"

printf 'Image(systemName: "y").font(.system(size: 40))\n' > "$work/app/Home/Icon.swift"
expect "an allow-list entry covers only its own text" "$(run)" "1"

"$script" "$work/missing" "$work/allow.txt" > /dev/null 2>&1
expect "a missing app folder is an error" "$?" "2"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
