#!/usr/bin/env bash
# Signs the unsigned TapSpend build with your saved free Apple ID (via xtool) and
# installs it on your iPhone over USB (requirements 19.2 to 19.5).
#
#   scripts/install-on-iphone.sh                   download the latest CI build with gh
#   scripts/install-on-iphone.sh --run-id 123      download the build of one CI run
#   scripts/install-on-iphone.sh --ipa FILE        use a local IPA (FILE.sha256 must sit beside it)
#   scripts/install-on-iphone.sh --debug --run-id 123   install the Debug build of a manual CI run that was started with
#                                                  "debugDeviceBuild" (it accepts the -demoData launch argument)
#   scripts/install-on-iphone.sh --dry-run         run every check, install nothing
#
# Before installing it verifies, in order: the IPA exists, its SHA-256 matches the
# .sha256 file published by CI, its bundle ID is the source ID from
# Config/Signing.xcconfig, xtool is an allow-listed build with a saved login, usbmuxd
# is running, exactly one unlocked, trusted iPhone with iOS 26 or newer is connected,
# and xtool's anisette server answers. The anisette check runs `xtool ds anisette`
# once, with a timeout and no Apple ID sign-in; if it fails the script stops and never
# retries, so a broken server cannot cause half-finished sign-ins at Apple. The IPA is
# installed unmodified, so the same xtool login always yields the same effective
# bundle ID and iOS keeps the app's data.
#
# xtool is identified only by the SHA-256 of its file, never by `--version` (the fixed
# build reports "unversioned-dirty"). The script takes the first allow-listed file
# present in install-kit/ (list below, most preferred first). Without one it uses an
# `xtool` on PATH, but only if that file's checksum is allow-listed too.
# TAPSPEND_XTOOL=FILE picks a file explicitly; it must also be allow-listed.
#
# The preferred build is the official xtool 1.26.0 release, which contains upstream commit
# b0b9e66 (PR #539): it replaces the broken built-in anisette server with
# https://ani.sidestore.io; set XTL_OMNISETTE_URL=URL to use another server. The self-built
# 1.25.1+b0b9e66 stays allow-listed as a fallback until 1.26.0 has installed the app once.
# To rebuild that fallback (needs Docker and about 6-7 GB of temporary space, which you remove
# yourself afterwards):
#   git clone https://github.com/xtool-org/xtool.git install-kit/xtool-src
#   git -C install-kit/xtool-src checkout b0b9e669b12226a7c99c1fe77eb46f101444ee8d
#   (cd install-kit/xtool-src && docker compose run --build --rm -T xtool Linux/build.sh)
#   cp install-kit/xtool-src/Linux/packages/xtool-x86_64.AppImage \
#      install-kit/xtool-1.25.1-b0b9e66-x86_64.AppImage
# A rebuild is not byte-identical, so replace that entry's checksum in XTOOL_ALLOWLIST
# with the new `sha256sum` output. When an official release with the fix ships, save
# its AppImage as install-kit/xtool-<version>-x86_64.AppImage, compare its checksum
# with the release page, and add it as the first XTOOL_ALLOWLIST line.
#
# No Apple credential is ever accepted as an argument or stored by this script:
# run `<xtool> auth login` yourself and type the password at xtool's own prompt.
#
# Probes can be replaced for tests with environment variables naming an executable:
#   TAPSPEND_IDEVICE_ID, TAPSPEND_IDEVICEINFO, TAPSPEND_USBMUXD_PROBE, TAPSPEND_XTOOL,
#   TAPSPEND_GH, TAPSPEND_SHA256, TAPSPEND_BUNDLE_ID_PROBE, TAPSPEND_EXPECTED_BUNDLE_ID
# and for xtool selection: TAPSPEND_XTOOL_ALLOWLIST (file replacing the allow-list),
# TAPSPEND_XTOOL_KIT_DIR (instead of install-kit/), TAPSPEND_ANISETTE_TIMEOUT (seconds).
set -euo pipefail

readonly ROOT="$(cd "$(dirname "$0")/.." && pwd)"
readonly MIN_IOS_MAJOR=26
ARTIFACT_NAME="tapspend-unsigned-ipa"
readonly IPA_NAME="TapSpend-unsigned.ipa"
readonly KIT_DIR="${TAPSPEND_XTOOL_KIT_DIR:-$ROOT/install-kit}"
readonly ANISETTE_TIMEOUT="${TAPSPEND_ANISETTE_TIMEOUT:-30}"

# --- xtool allow-list: the only place an xtool build is trusted ------------------------
# One line per build: SHA-256|file name in install-kit/|label. Earlier lines are preferred.
# To trust a new release, verify its checksum and add its line at the top.
readonly XTOOL_ALLOWLIST='1db531d39dcc96e18d7365b990f4803b896b20bbb5c2b4c9aac4da860460f26d|xtool-1.26.0-x86_64.AppImage|1.26.0 official release (includes the anisette fix, PR #539)
70396a235bd4a096f3f9fc4abc579bfbc812e197c50b278de88f8f252e40b042|xtool-1.25.1-b0b9e66-x86_64.AppImage|1.25.1+b0b9e66, built from the official commit with the anisette fix
3e9a9e4bbdf143928b3b65f93382ecd3e6c25030c7d2698b59fd268f3e4d596e|xtool-1.25.1-x86_64.AppImage|1.25.1 official release (old built-in anisette server)
dbfd9d7216f077c84c171b688c4173c37c23ca76bf7fd185d1a9ae8a53dab59f|xtool-1.24.0-x86_64.AppImage|1.24.0 official release (old built-in anisette server)'

# --- Probes: defaults are real tools, tests inject stand-ins -------------------------
IDEVICE_ID="${TAPSPEND_IDEVICE_ID:-idevice_id}"
IDEVICEINFO="${TAPSPEND_IDEVICEINFO:-ideviceinfo}"
GH="${TAPSPEND_GH:-gh}"
SHA256="${TAPSPEND_SHA256:-sha256sum}"
USBMUXD_PROBE="${TAPSPEND_USBMUXD_PROBE:-usbmuxd_running}"
BUNDLE_ID_PROBE="${TAPSPEND_BUNDLE_ID_PROBE:-ipa_bundle_id}"

usbmuxd_running() {
  [ -S /var/run/usbmuxd ] || pgrep -x usbmuxd >/dev/null 2>&1
}

ipa_bundle_id() { # ipa -> CFBundleIdentifier of the app inside Payload/
  local plist
  plist="$(unzip -Z1 "$1" 'Payload/*.app/Info.plist' | head -1)"
  unzip -p "$1" "$plist" | python3 -c \
    'import plistlib, sys; print(plistlib.loads(sys.stdin.buffer.read())["CFBundleIdentifier"])'
}

expected_bundle_id() {
  if [ -n "${TAPSPEND_EXPECTED_BUNDLE_ID:-}" ]; then
    printf '%s\n' "$TAPSPEND_EXPECTED_BUNDLE_ID"
  else
    sed -n 's/^PRODUCT_BUNDLE_IDENTIFIER *= *//p' "$ROOT/Config/Signing.xcconfig" 2>/dev/null | head -1
  fi
}

allowlist_entries() { # SHA-256|file|label lines, most preferred first
  if [ -n "${TAPSPEND_XTOOL_ALLOWLIST:-}" ]; then
    cat "$TAPSPEND_XTOOL_ALLOWLIST"
  else
    printf '%s\n' "$XTOOL_ALLOWLIST"
  fi | sed '/^#/d; /^[[:space:]]*$/d'
}

allowlist_field() { # field-number match-field match-value ; first matching entry
  allowlist_entries | awk -F'|' -v want="$1" -v key="$2" -v value="$3" \
    '$key == value && !found { print $want; found = 1 }'
}

preferred_xtool_file() { allowlist_entries | awk -F'|' 'NR == 1 { print $2 }'; }

# --- Messages: the only place user-facing text lives ---------------------------------
message_text() { # key [args...]
  local key="$1"
  shift
  case "$key" in
    credential-argument) printf 'Arguments that look like Apple ID credentials are refused.\nNever type a password or Apple ID here. Run `<xtool> auth login` and enter them at xtool'"'"'s own prompt.' ;;
    unexpected-argument) printf 'Unexpected argument. Use --help to see the options.' ;;
    unknown-option) printf 'Unknown option: %s. Use --help to see the options.' "$1" ;;
    debug-needs-run-id) printf '--debug installs the Debug build of one manual CI run, so it needs --run-id ID.\nStart ios.yml by hand with "debugDeviceBuild" ticked and pass that run'"'"'s id.' ;;
    conflicting-sources) printf 'Use either --ipa FILE or --run-id ID, not both.' ;;
    missing-value) printf 'Option %s needs a value.' "$1" ;;
    invalid-run-id) printf 'The run id must be a number.' ;;
    ipa-missing) printf 'IPA not found: %s\nDownload it with `scripts/install-on-iphone.sh` (needs gh) or pass an existing file with --ipa.' "$1" ;;
    checksum-missing) printf 'No checksum file at %s.\nUse the .sha256 file published next to the IPA by CI.' "$1" ;;
    checksum-mismatch) printf 'The IPA does not match its checksum (%s). It is corrupt or was changed.\nDownload it again.' "$1" ;;
    bundle-id-unreadable) printf 'Could not read the bundle ID from %s. Is it a TapSpend IPA, and are unzip and python3 installed?' "$1" ;;
    bundle-id-mismatch) printf 'The IPA bundle ID is %s but %s is expected.\nInstalling a different ID would create a second app and lose your data.' "$1" "$2" ;;
    bundle-id-unknown) printf 'Cannot determine the expected bundle ID. Run from the repository or set TAPSPEND_EXPECTED_BUNDLE_ID.' ;;
    xtool-missing) printf 'No allow-listed xtool was found in %s or on PATH.\nPut the preferred build there as %s; --help explains how to build it.' "$1" "$2" ;;
    xtool-unknown) printf '%s has SHA-256 %s, which is not an allow-listed xtool build.\nUse a build listed by --help, or verify a new release and add its checksum to XTOOL_ALLOWLIST.' "$1" "$2" ;;
    xtool-login) printf 'xtool has no usable saved login (missing or expired).\nLog in once, then run this script again:\n  %s auth login' "$1" ;;
    anisette-unavailable) printf 'The anisette server that xtool needs before signing in to Apple is not answering correctly (xtool %s).\nIt is a third-party helper server and is usually down only for a while. Nothing was sent to your Apple ID and nothing was installed.\nTry again later, once; do not retry in a loop.\nDetail: %s' "$1" "$2" ;;
    tool-missing) printf '%s is not installed.\nInstall it with: sudo apt-get install -y %s' "$1" "$2" ;;
    gh-failed) printf 'GitHub CLI could not %s.\nCheck you are logged in with `gh auth login`, or use --ipa with a local file.' "$1" ;;
    usbmuxd-down) printf 'usbmuxd is not running.\nStart it with: sudo systemctl start usbmuxd\n(install with: sudo apt-get install -y usbmuxd)' ;;
    no-device) printf 'No iPhone found over USB.\nConnect it with the cable, unlock it, tap "Trust This Computer" and enter its passcode, then run this script again.' ;;
    multiple-devices) printf '%s devices are connected. Unplug all but the iPhone to install on, then run this script again.' "$1" ;;
    device-not-ready) printf 'The iPhone is connected but locked or does not trust this laptop.\nUnlock it, tap "Trust This Computer", enter its passcode, then run this script again.\nDetail: %s' "$1" ;;
    ios-too-old) printf 'The iPhone runs iOS %s but TapSpend needs iOS %s or newer.\nUpdate the iPhone first.' "$1" "$MIN_IOS_MAJOR" ;;
    install-failed) printf 'xtool could not install the app. Read its output above.' ;;
    *) printf 'Unknown error (%s).' "$key" ;;
  esac
}

exit_code_for() {
  case "$1" in
    credential-argument | unexpected-argument | unknown-option | conflicting-sources | missing-value | invalid-run-id | debug-needs-run-id) echo 64 ;;
    ipa-missing | checksum-missing) echo 66 ;;
    anisette-unavailable) echo 69 ;;
    *) echo 1 ;;
  esac
}

fail() { # key [args...]
  printf 'error[%s]: %s\n' "$1" "$(message_text "$@")" >&2
  exit "$(exit_code_for "$1")"
}

info() { printf '%s\n' "$*"; }

print_help() { # the header comment, then the allow-list it refers to
  awk 'NR > 1 && /^#/ { sub(/^# ?/, ""); print; next } NR > 1 { exit }' "$0"
  printf '\nAllow-listed xtool builds in %s, most preferred first:\n' "$KIT_DIR"
  allowlist_entries | awk -F'|' '{ printf "  %s\n    %s\n    SHA-256 %s\n", $2, $3, $1 }'
}

# --- Arguments -------------------------------------------------------------------------
IPA=""
RUN_ID=""
DRY_RUN=false
DEBUG_BUILD=false
looks_like_credential() {
  case "$1" in
    *@* | *[Pp]ass* | *[Pp]wd* | *[Ss]ecret* | *[Tt]oken* | *[Aa]pple*[Ii][Dd]* | *[Uu]ser* | *[Ee]mail* | *[Cc]redential* | *[Ll]ogin*) return 0 ;;
    *) return 1 ;;
  esac
}

option_value() { # option value-or-empty ; refuses a missing value
  [ -n "${2:-}" ] || fail missing-value "$1"
}

parse_args() {
  while [ "$#" -gt 0 ]; do
    case "$1" in
      -h | --help) print_help; exit 0 ;;
      --dry-run) DRY_RUN=true ;;
      --debug) DEBUG_BUILD=true ;;
      --ipa) option_value "$1" "${2:-}"; IPA="$2"; shift ;;
      --run-id) option_value "$1" "${2:-}"; RUN_ID="$2"; shift ;;
      -*) if looks_like_credential "$1"; then fail credential-argument; fi; fail unknown-option "${1%%=*}" ;;
      *) if looks_like_credential "$1"; then fail credential-argument; fi; fail unexpected-argument ;;
    esac
    shift
  done
  if [ -n "$IPA" ] && [ -n "$RUN_ID" ]; then fail conflicting-sources; fi
  if [ "$DEBUG_BUILD" = true ]; then
    # The Debug build exists only for manual runs, so "the latest run on main" would not have it.
    [ -n "$RUN_ID" ] || fail debug-needs-run-id
    ARTIFACT_NAME="tapspend-debug-unsigned-ipa"
  fi
  if [ -n "$RUN_ID" ]; then
    case "$RUN_ID" in *[!0-9]*) fail invalid-run-id ;; esac
  fi
}

# --- Source: local file or latest CI artifact --------------------------------------------
require_command() { # key-args... : tool package
  command -v "$1" >/dev/null 2>&1 || fail tool-missing "$1" "$2"
}

download_artifact() { # sets IPA
  local dir
  require_command "$GH" gh
  if [ -z "$RUN_ID" ]; then
    RUN_ID="$("$GH" run list --workflow ios.yml --branch main --status success --limit 1 \
      --json databaseId --jq '.[0].databaseId' 2>/dev/null)" || fail gh-failed "list CI runs"
    case "$RUN_ID" in '' | null | *[!0-9]*) fail gh-failed "find a successful iOS build on main" ;; esac
  fi
  dir="$(mktemp -d)"
  TEMP_DIRS+=("$dir")
  info "Downloading $ARTIFACT_NAME from CI run $RUN_ID"
  "$GH" run download "$RUN_ID" --name "$ARTIFACT_NAME" --dir "$dir" >/dev/null 2>&1 \
    || fail gh-failed "download artifact $ARTIFACT_NAME of run $RUN_ID"
  IPA="$dir/$IPA_NAME"
}

# --- Preflight checks (each stops the script with a recovery message) ---------------------
first_field() { awk '{print $1; exit}'; }

sha256_of() { # file -> hex digest, empty when unreadable
  "$SHA256" "$1" 2>/dev/null | first_field || true
}

check_ipa_present() {
  [ -f "$IPA" ] || fail ipa-missing "$IPA"
}

check_checksum() {
  local expected actual
  [ -f "$IPA.sha256" ] || fail checksum-missing "$IPA.sha256"
  expected="$(first_field < "$IPA.sha256")"
  actual="$(sha256_of "$IPA")"
  [ -n "$actual" ] && [ "$actual" = "$expected" ] || fail checksum-mismatch "$(basename "$IPA")"
}

check_bundle_id() {
  local expected actual
  expected="$(expected_bundle_id)"
  [ -n "$expected" ] || fail bundle-id-unknown
  actual="$("$BUNDLE_ID_PROBE" "$IPA" 2>/dev/null)" || fail bundle-id-unreadable "$(basename "$IPA")"
  [ -n "$actual" ] || fail bundle-id-unreadable "$(basename "$IPA")"
  [ "$actual" = "$expected" ] || fail bundle-id-mismatch "$actual" "$expected"
}

kit_xtool() { # path of the most preferred allow-listed file present in the kit
  local file
  while IFS='|' read -r _ file _; do
    if [ -x "$KIT_DIR/$file" ]; then printf '%s\n' "$KIT_DIR/$file"; return 0; fi
  done < <(allowlist_entries)
  return 1
}

# Picks TAPSPEND_XTOOL, else the kit file, else `xtool` on PATH, and accepts it only if
# its SHA-256 is allow-listed, whatever its name. Sets XTOOL and XTOOL_LABEL.
resolve_xtool() {
  local candidate="${TAPSPEND_XTOOL:-}" path digest label=""
  [ -n "$candidate" ] || candidate="$(kit_xtool)" || candidate="xtool"
  path="$(command -v "$candidate")" || fail xtool-missing "$KIT_DIR" "$(preferred_xtool_file)"
  digest="$(sha256_of "$path")"
  [ -z "$digest" ] || label="$(allowlist_field 3 1 "$digest")"
  [ -n "$label" ] || fail xtool-unknown "$path" "${digest:-unreadable}"
  XTOOL="$path"
  XTOOL_LABEL="$label"
  info "Using xtool $XTOOL_LABEL: $XTOOL"
}

# xtool exits 0 even when logged out and prints "Logged out", so the text is checked too.
check_xtool_login() {
  local status_text
  status_text="$("$XTOOL" auth status 2>&1)" || fail xtool-login "$XTOOL"
  ! grep -Eiq 'logged[[:space:]]+out' <<<"$status_text" || fail xtool-login "$XTOOL"
}

check_usbmuxd() {
  "$USBMUXD_PROBE" || fail usbmuxd-down
}

# Sets UDID and prints nothing; requires exactly one ready device with a new enough iOS.
check_device() {
  local listing version
  local -a udids=()
  require_command "$IDEVICE_ID" libimobiledevice-utils
  require_command "$IDEVICEINFO" libimobiledevice-utils
  listing="$("$IDEVICE_ID" -l 2>/dev/null)" || listing=""
  mapfile -t udids < <(printf '%s\n' "$listing" | sed '/^$/d')
  [ "${#udids[@]}" -gt 0 ] || fail no-device
  [ "${#udids[@]}" -eq 1 ] || fail multiple-devices "${#udids[@]}"
  UDID="${udids[0]}"
  version="$("$IDEVICEINFO" -u "$UDID" -k ProductVersion 2>&1)" || fail device-not-ready "${version:-no response}"
  case "${version%%.*}" in '' | *[!0-9]*) fail device-not-ready "unreadable iOS version" ;; esac
  [ "${version%%.*}" -ge "$MIN_IOS_MAJOR" ] || fail ios-too-old "$version"
  IOS_VERSION="$version"
}

anisette_failure_detail() { # exit-status output ; one line, never the anisette data itself
  case "$1" in
    0) echo "the answer has no X-Apple-I-MD-M header" ;;
    124 | 137) echo "no answer within ${ANISETTE_TIMEOUT} seconds" ;;
    *) grep -m1 -i '^error' <<<"$2" | cut -c1-240 || echo "xtool exited with status $1" ;;
  esac
}

# One request, never retried. Its output (device identifiers) is not printed.
check_anisette() {
  local output status=0
  output="$(timeout --kill-after=5 "$ANISETTE_TIMEOUT" "$XTOOL" ds anisette 2>&1)" || status=$?
  if [ "$status" -eq 0 ] && grep -q '^X-Apple-I-MD-M:' <<<"$output"; then return 0; fi
  fail anisette-unavailable "$XTOOL_LABEL" "$(anisette_failure_detail "$status" "$output")"
}

run_preflight() {
  check_ipa_present
  check_checksum
  check_bundle_id
  resolve_xtool
  check_xtool_login
  check_usbmuxd
  check_device
  check_anisette
}

# --- Install -----------------------------------------------------------------------------
install_app() {
  info "Installing $(basename "$IPA") on the iPhone (iOS $IOS_VERSION) with xtool $XTOOL_LABEL"
  "$XTOOL" install --udid "$UDID" "$IPA" || fail install-failed
  info "Installed. Open TapSpend on the iPhone."
}

cleanup() {
  local dir
  for dir in "${TEMP_DIRS[@]}"; do rm -rf "$dir"; done
}

main() {
  TEMP_DIRS=()
  UDID=""
  IOS_VERSION=""
  XTOOL=""
  XTOOL_LABEL=""
  trap cleanup EXIT
  parse_args "$@"
  if [ -z "$IPA" ]; then download_artifact; fi
  run_preflight
  info "All checks passed (bundle ID, checksum, allow-listed xtool with saved login, usbmuxd, iPhone iOS $IOS_VERSION, anisette server)."
  if "$DRY_RUN"; then
    info "Dry run: not installing. Would run: $XTOOL install --udid $UDID $IPA"
    return 0
  fi
  install_app
}

main "$@"
