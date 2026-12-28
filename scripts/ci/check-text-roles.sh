#!/usr/bin/env bash
# Fails when app code styles text without a Text_Role (requirement 37.1 and 37.17): a direct `.font(.<style>`,
# `.fontWeight(`, `.bold()` or a fixed `.system(size:` outside TapSpendApp/Style/. `.font(TextRole.….font)` is
# the allowed way to give a control or a symbol a role's font.
# Usage: check-text-roles.sh [app-folder] [allow-list]
# The allow-list holds `path:pattern` lines for SF Symbol pictures whose size is not text; `#` starts a comment.
set -euo pipefail
root="$(cd "$(dirname "$0")/../.." && pwd)"
app="${1:-$root/TapSpendApp}"
allow="${2:-$root/scripts/ci/text-role-allowlist.txt}"
[ -d "$app" ] || { echo "error: no app folder at $app" >&2; exit 2; }
[ -f "$allow" ] || { echo "error: no allow-list at $allow" >&2; exit 2; }

pattern='\.font\(\.|\.fontWeight\(|\.bold\(\)|\.system\(size:'
found=0
while IFS= read -r hit; do
    file="${hit%%:*}"
    rest="${hit#*:}"
    line="${rest#*:}"
    relative="${file#"$app"/}"
    allowed=0
    while IFS= read -r entry; do
        case "$entry" in ''|'#'*) continue ;; esac
        path="${entry%%:*}"
        text="${entry#*:}"
        if [ "$relative" = "$path" ] && [[ "$line" == *"$text"* ]]; then allowed=1; break; fi
    done < "$allow"
    if [ "$allowed" -eq 0 ]; then
        echo "error: $relative:${rest%%:*}: style text with .textRole(_:) instead:${line}"
        found=$((found + 1))
    fi
done < <(grep -rnE --include='*.swift' "$pattern" "$app" | grep -v "^$app/Style/" || true)

if [ "$found" -gt 0 ]; then
    echo "$found text style(s) outside TapSpendApp/Style/ (see design: Text roles)"
    exit 1
fi
echo "Every text uses a Text_Role"
