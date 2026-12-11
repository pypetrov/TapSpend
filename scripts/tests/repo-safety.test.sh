#!/usr/bin/env bash
# Tests for scripts/repo-safety-check.sh using throwaway Git repositories.
# Each forbidden fixture must make the guard fail AND name the offending path.
set -uo pipefail

GUARD="$(cd "$(dirname "$0")/.." && pwd)/repo-safety-check.sh"
workdir="$(mktemp -d)"
trap 'rm -rf "$workdir"' EXIT

pass=0
fail=0

new_repo() {
  local dir
  dir="$(mktemp -d -p "$workdir")"
  git -C "$dir" init -q
  printf '# demo\n' > "$dir/README.md"
  git -C "$dir" add README.md
  echo "$dir"
}

run_guard() { # repo -> sets $out and $status
  out="$("$GUARD" --root "$1" 2>&1)"
  status=$?
}

expect_clean() { # description repo
  run_guard "$2"
  if [ "$status" -eq 0 ]; then pass=$((pass + 1)); else fail=$((fail + 1)); echo "FAIL (expected clean): $1"; echo "$out"; fi
}

expect_violation() { # description repo needle
  run_guard "$2"
  if [ "$status" -eq 1 ] && printf '%s' "$out" | grep -q -F -- "$3"; then
    pass=$((pass + 1))
  else
    fail=$((fail + 1))
    echo "FAIL (expected violation naming '$3'): $1 [exit $status]"
    echo "$out"
  fi
}

add_file() { # repo path content
  mkdir -p "$(dirname "$1/$2")"
  printf '%s\n' "${3:-x}" > "$1/$2"
  git -C "$1" add -f "$2"
}

# --- clean repositories -------------------------------------------------------------
repo="$(new_repo)"
expect_clean "plain repository" "$repo"

repo="$(new_repo)"
mkdir -p "$repo/.dev-env" "$repo/install-kit"
echo secret > "$repo/.dev-env/manifest.tsv"; echo x > "$repo/install-kit/TapSpend-unsigned.ipa"
expect_clean "untracked local state is ignored by the guard" "$repo"

# --- forbidden file names -----------------------------------------------------------
for path in \
  "build/TapSpend-unsigned.ipa" "profiles/dev.mobileprovision" "certs/dist.p12" \
  "certs/key.pem" "AuthKey_ABC123.p8" "data/expenses.sqlite" ".env" "config/.env.local" \
  "home/.ssh/id_ed25519" ".dev-env/manifest.tsv" "install-kit/xtool" \
  "Payload/TapSpend.app/Info.plist" ".config/xtool/data/token" "TapSpend.xcodeproj/project.pbxproj" \
  "exports/payments.csv" "Xcode_27.xip"
do
  repo="$(new_repo)"; add_file "$repo" "$path"
  expect_violation "forbidden path $path" "$repo" "FORBIDDEN $path"
done

repo="$(new_repo)"; add_file "$repo" "TapSpendTests/Fixtures/Demo/expenses.json" "{}"
expect_clean "marked demo fixtures are allowed" "$repo"

# --- forbidden content ----------------------------------------------------------------
key_header="-----BEGIN $(printf 'RSA')"" PRIVATE KEY-----"
repo="$(new_repo)"; add_file "$repo" "notes.txt" "$key_header"
expect_violation "private key content" "$repo" "FORBIDDEN notes.txt"

token="ghp_$(printf 'a%.0s' $(seq 1 36))"
repo="$(new_repo)"; add_file "$repo" "ci.txt" "token=$token"
expect_violation "GitHub token content" "$repo" "FORBIDDEN ci.txt"

repo="$(new_repo)"; add_file "$repo" "docs.md" "contact: someone@private-company.example.io"
expect_violation "personal email" "$repo" "FORBIDDEN docs.md"

repo="$(new_repo)"; add_file "$repo" "docs.md" "contact: someone@example.com and 1+x@users.noreply.github.com"
expect_clean "placeholder emails are allowed" "$repo"

repo="$(new_repo)"; add_file "$repo" "fixture.txt" "BG80BNBG96611020345678"
expect_violation "Bulgarian IBAN" "$repo" "FORBIDDEN fixture.txt"

repo="$(new_repo)"; add_file "$repo" "fixture.txt" "card 4111 1111 1111 1111"
expect_violation "payment card number" "$repo" "FORBIDDEN fixture.txt"

# --- workflow rules ---------------------------------------------------------------------
good_sha="3d3c42e5aac5ba805825da76410c181273ba90b1"
workflow() { # extra_lines...
  printf 'name: t\non:\n  push:\n    branches: [main]\n  workflow_dispatch:\njobs:\n  j:\n    runs-on: ubuntu-24.04\n    steps:\n      - uses: actions/checkout@%s\n' "$good_sha"
  printf '%s\n' "$@"
}

repo="$(new_repo)"; add_file "$repo" ".github/workflows/ok.yml" "$(workflow)"
expect_clean "well-formed workflow" "$repo"

repo="$(new_repo)"; add_file "$repo" ".github/workflows/bad.yml" "$(workflow '      - uses: actions/upload-artifact@v4')"
expect_violation "unpinned action" "$repo" "FORBIDDEN .github/workflows/bad.yml: action is not pinned"

repo="$(new_repo)"; add_file "$repo" ".github/workflows/bad.yml" "$(workflow '      - uses: actions/cache@abc123')"
expect_violation "short SHA" "$repo" "not pinned to a full commit SHA"

repo="$(new_repo)"; add_file "$repo" ".github/workflows/bad.yml" "$(workflow '      - run: echo ${{ secrets.MY_TOKEN }}')"
expect_violation "secret reference" "$repo" "references a repository secret"

repo="$(new_repo)"
add_file "$repo" ".github/workflows/bad.yml" "name: t
on:
  pull_request:
  push:
    branches: [main]
jobs:
  j:
    runs-on: ubuntu-24.04
    steps:
      - run: echo hi"
expect_violation "pull_request trigger" "$repo" "triggered by something other than push to main"

repo="$(new_repo)"
add_file "$repo" ".github/workflows/bad.yml" "name: t
on:
  schedule:
    - cron: '0 0 * * *'
jobs:
  j:
    runs-on: ubuntu-24.04
    steps:
      - run: echo hi"
expect_violation "schedule trigger" "$repo" "triggered by something other than push to main"

repo="$(new_repo)"; add_file "$repo" ".github/workflows/bad.yml" "$(workflow '    container:' '      image: swift:6.4.3-noble')"
# 'image:' must be indented under the job; reuse a minimal valid shape
add_file "$repo" ".github/workflows/bad.yml" "name: t
on: workflow_dispatch
jobs:
  j:
    runs-on: ubuntu-24.04
    container:
      image: swift:6.4.3-noble
    steps:
      - run: echo hi"
expect_violation "image without digest" "$repo" "container image is not pinned by digest"

repo="$(new_repo)"; add_file "$repo" ".github/workflows/bad.yml" "$(workflow '      - run: curl -fsSL -o tool.zip https://example.org/tool.zip')"
expect_violation "download without checksum" "$repo" "without verifying its SHA-256 checksum"

repo="$(new_repo)"; add_file "$repo" ".github/workflows/ok.yml" "$(workflow '      - run: curl -fsSL -o tool.zip https://example.org/tool.zip' '      - run: echo "abc  tool.zip" | shasum -a 256 -c -')"
expect_clean "checksum-verified download" "$repo"

# --- usage ------------------------------------------------------------------------------
"$GUARD" --root "$workdir/does-not-exist" >/dev/null 2>&1; [ $? -ne 0 ] && pass=$((pass + 1)) || { fail=$((fail + 1)); echo "FAIL: missing root should error"; }
plain="$(mktemp -d -p "$workdir")"
"$GUARD" --root "$plain" >/dev/null 2>&1; [ $? -eq 2 ] && pass=$((pass + 1)) || { fail=$((fail + 1)); echo "FAIL: non-repository should exit 2"; }

echo "repo-safety tests: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
