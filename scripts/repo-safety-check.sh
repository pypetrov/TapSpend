#!/usr/bin/env bash
# Public-repository safety guard (requirement 21).
#
# Inspects only files tracked by Git and fails, naming every offending path, if the
# repository contains credentials, signing material, device builds, local state,
# personal data, or if a workflow breaks the supply-chain rules.
#
#   scripts/repo-safety-check.sh [--root <directory>]
#
# Exit codes: 0 clean, 1 violations found, 2 usage error.
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
while [ "$#" -gt 0 ]; do
  case "$1" in
    --root)
      if [ -z "${2:-}" ] || [ ! -d "$2" ]; then
        echo "error: --root needs an existing directory" >&2
        exit 2
      fi
      ROOT="$(cd "$2" && pwd)"
      shift 2
      ;;
    -h|--help) sed -n '2,11p' "$0"; exit 0 ;;
    *) echo "unknown option: $1" >&2; exit 2 ;;
  esac
done

# Containers often run Git as a different user than the checkout's owner. Trust this
# one directory on the command line instead of relying on global configuration.
git_in_root() { git -c "safe.directory=$ROOT" -C "$ROOT" "$@"; }

if ! git_in_root rev-parse --git-dir >/dev/null 2>&1; then
  echo "error: $ROOT is not a Git repository" >&2
  exit 2
fi

violations=0
violation() { # path reason
  printf 'FORBIDDEN %s: %s\n' "$1" "$2" >&2
  violations=$((violations + 1))
}

mapfile -d '' tracked < <(git_in_root ls-files -z)

# --- 1. Forbidden file names and locations -----------------------------------------
name_rules=(
  '\.(ipa|xcarchive|mobileprovision|provisionprofile)$ :: device build or provisioning profile'
  '\.(p12|pfx|cer|crt|certSigningRequest|pem|key|p8|jks|keystore)$ :: certificate or private key'
  '\.(sqlite|sqlite-wal|sqlite-shm|db|sqlite3)$ :: database file'
  '\.(keychain|keychain-db)$ :: keychain'
  '(^|/)\.env(\..*)?$ :: environment file with possible secrets'
  '(^|/)id_(rsa|dsa|ecdsa|ed25519)(\.pub)?$ :: SSH key'
  '(^|/)\.dev-env(/|$) :: local development manifest'
  '(^|/)install-kit(/|$) :: Install Kit contents'
  '(^|/)[^/]+\.app(/|$) :: built app bundle'
  '(^|/)\.config/xtool(/|$) :: xtool Apple login data'
  '\.xtoolsdk$ :: Apple SDK bundle'
  '(^|/)Xcode[^/]*\.xip$ :: Apple Xcode archive'
  '\.xcodeproj(/|$) :: generated Xcode project'
)
for path in "${tracked[@]}"; do
  for rule in "${name_rules[@]}"; do
    pattern="${rule%% :: *}"
    reason="${rule#* :: }"
    if printf '%s' "$path" | grep -q -i -E -e "$pattern"; then
      violation "$path" "$reason"
    fi
  done
  # Personal expense data may only appear as clearly marked demo fixtures.
  if printf '%s' "$path" | grep -q -i -E '(^|/)(expenses?|transactions?|payments?)[^/]*\.(csv|json|xlsx?)$'; then
    case "$path" in
      */Fixtures/Demo/*|Fixtures/Demo/*) ;;
      *) violation "$path" "possible personal expense data outside Fixtures/Demo" ;;
    esac
  fi
done

# --- 2. Secrets and personal data inside file contents ------------------------------
# The guard and its tests necessarily contain the patterns they look for.
scan_files=()
for path in "${tracked[@]}"; do
  case "$path" in
    scripts/repo-safety-check.sh|scripts/tests/*) continue ;;
  esac
  [ -f "$ROOT/$path" ] && scan_files+=("$path")
done

content_rules=(
  '-----BEGIN [A-Z ]*PRIVATE KEY----- :: private key'
  'gh[pousr]_[A-Za-z0-9]{36,} :: GitHub token'
  'github_pat_[A-Za-z0-9_]{20,} :: GitHub token'
  'AKIA[0-9A-Z]{16} :: AWS access key'
  '\bBG[0-9]{2}[A-Z]{4}[0-9A-Z]{14}\b :: Bulgarian IBAN'
  '\b[0-9]{4}[ -][0-9]{4}[ -][0-9]{4}[ -][0-9]{4}\b :: payment card number'
)
if [ "${#scan_files[@]}" -gt 0 ]; then
  for rule in "${content_rules[@]}"; do
    pattern="${rule%% :: *}"
    reason="${rule#* :: }"
    while IFS= read -r hit; do
      [ -n "$hit" ] && violation "$hit" "contains a $reason"
    done < <(cd "$ROOT" && grep -I -l -E -e "$pattern" -- "${scan_files[@]}" 2>/dev/null)
  done

  # Email addresses identify a person; only placeholders and no-reply addresses are fine.
  email_re='[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}'
  while IFS= read -r line; do
    [ -z "$line" ] && continue
    violation "${line%%:*}" "contains an email address (${line#*:})"
  done < <(cd "$ROOT" && grep -I -H -o -E -e "$email_re" -- "${scan_files[@]}" 2>/dev/null \
            | grep -v -i -E '@(example\.(com|org|net)|users\.noreply\.github\.com|noreply\.github\.com)$' \
            | sort -u)
fi

# --- 3. Workflow rules ---------------------------------------------------------------
workflows=()
for path in "${tracked[@]}"; do
  case "$path" in
    .github/workflows/*.yml|.github/workflows/*.yaml) workflows+=("$path") ;;
  esac
done

for wf in "${workflows[@]}"; do
  file="$ROOT/$wf"

  # Every third-party action is pinned to a full 40-character commit SHA (21.6).
  while IFS= read -r line; do
    ref="$(printf '%s' "$line" | sed -E 's/^[[:space:]-]*uses:[[:space:]]*//; s/[[:space:]]*#.*$//')"
    case "$ref" in ./*|docker://*) continue ;; esac
    sha="${ref#*@}"
    if [ "$ref" = "$sha" ] || ! printf '%s' "$sha" | grep -q -E '^[0-9a-f]{40}$'; then
      violation "$wf" "action is not pinned to a full commit SHA: $ref"
    fi
  done < <(grep -E '^[[:space:]-]*uses:' "$file")

  # Container images are pinned by digest (21.6).
  while IFS= read -r line; do
    image="$(printf '%s' "$line" | sed -E 's/^[[:space:]-]*image:[[:space:]]*//; s/[[:space:]]*#.*$//')"
    if ! printf '%s' "$image" | grep -q '@sha256:[0-9a-f]\{64\}'; then
      violation "$wf" "container image is not pinned by digest: $image"
    fi
  done < <(grep -E '^[[:space:]]+image:' "$file")

  # No repository secrets (21.3).
  if grep -q -E '\$\{\{[[:space:]]*secrets\.' "$file"; then
    violation "$wf" "references a repository secret"
  fi

  # Only pushes to main and manual starts may trigger workflows (21.2).
  if grep -q -E '^[[:space:]]*(pull_request|pull_request_target|schedule|workflow_run|issue_comment|issues|release|repository_dispatch|workflow_call):' "$file"; then
    violation "$wf" "triggered by something other than push to main or workflow_dispatch"
  fi

  # Anything downloaded must be checksum-verified in the same workflow (21.6).
  if grep -q -E '(^|[^A-Za-z-])(curl|wget)[[:space:]]' "$file"; then
    if ! grep -q -E '(shasum -a 256 -c|sha256sum -c|sha256sum --check)' "$file"; then
      violation "$wf" "downloads a file without verifying its SHA-256 checksum"
    fi
  fi
done

# --- Result --------------------------------------------------------------------------
if [ "$violations" -gt 0 ]; then
  echo "repo safety: $violations violation(s) found" >&2
  exit 1
fi
echo "repo safety: ok (${#tracked[@]} tracked files, ${#workflows[@]} workflows checked)"
