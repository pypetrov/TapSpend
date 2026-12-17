#!/usr/bin/env bash
# Signs the unsigned TapSpend build with your saved free Apple ID (via xtool) and
# installs it on your iPhone over USB (requirements 19.2 to 19.5).
#
#   scripts/install-on-iphone.sh                   download the latest CI build with gh
#   scripts/install-on-iphone.sh --run-id 123      download the build of one CI run
#   scripts/install-on-iphone.sh --ipa FILE        use a local IPA (FILE.sha256 must sit beside it)
#   scripts/install-on-iphone.sh --dry-run         run every check, install nothing
#
# Before installing it verifies, in order: the IPA exists, its SHA-256 matches the
# .sha256 file published by CI, its bundle ID is the source ID from
# Config/Signing.xcconfig, xtool is exactly version 1.24.0 with a saved login,
# usbmuxd is running, and exactly one unlocked, trusted iPhone with iOS 26 or newer
# is connected. The IPA is installed unmodified, so the same xtool login always
# yields the same effective bundle ID and iOS keeps the app's data.
#
# No Apple credential is ever accepted as an argument or stored by this script:
# run `xtool auth login` yourself and type the password at xtool's own prompt.
#
# Probes can be replaced for tests with environment variables naming an executable:
#   TAPSPEND_IDEVICE_ID, TAPSPEND_IDEVICEINFO, TAPSPEND_USBMUXD_PROBE, TAPSPEND_XTOOL,
#   TAPSPEND_GH, TAPSPEND_SHA256, TAPSPEND_BUNDLE_ID_PROBE, TAPSPEND_EXPECTED_BUNDLE_ID
set -euo pipefail

readonly ROOT="$(cd "$(dirname "$0")/.." && pwd)"
readonly XTOOL_VERSION="1.24.0"
readonly MIN_IOS_MAJOR=26
readonly ARTIFACT_NAME="tapspend-unsigned-ipa"
readonly IPA_NAME="TapSpend-unsigned.ipa"
readonly KIT_XTOOL="$ROOT/install-kit/xtool-$XTOOL_VERSION-x86_64.AppImage"
readonly XTOOL_LOGIN_COMMAND="xtool auth login"

# --- Probes: defaults are real tools, tests inject stand-ins -------------------------
IDEVICE_ID="${TAPSPEND_IDEVICE_ID:-idevice_id}"
IDEVICEINFO="${TAPSPEND_IDEVICEINFO:-ideviceinfo}"
GH="${TAPSPEND_GH:-gh}"
SHA256="${TAPSPEND_SHA256:-sha256sum}"
USBMUXD_PROBE="${TAPSPEND_USBMUXD_PROBE:-usbmuxd_running}"
BUNDLE_ID_PROBE="${TAPSPEND_BUNDLE_ID_PROBE:-ipa_bundle_id}"
XTOOL="${TAPSPEND_XTOOL:-}"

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

# --- Messages: the only place user-facing text lives ---------------------------------
message_text() { # key [args...]
  local key="$1"
  shift
  case "$key" in
    credential-argument) printf 'Arguments that look like Apple ID credentials are refused.\nNever type a password or Apple ID here. Run `%s` and enter them at xtool'"'"'s own prompt.' "$XTOOL_LOGIN_COMMAND" ;;
    unexpected-argument) printf 'Unexpected argument. Use --help to see the options.' ;;
    unknown-option) printf 'Unknown option: %s. Use --help to see the options.' "$1" ;;
    conflicting-sources) printf 'Use either --ipa FILE or --run-id ID, not both.' ;;
    missing-value) printf 'Option %s needs a value.' "$1" ;;
    invalid-run-id) printf 'The run id must be a number.' ;;
    ipa-missing) printf 'IPA not found: %s\nDownload it with `scripts/install-on-iphone.sh` (needs gh) or pass an existing file with --ipa.' "$1" ;;
    checksum-missing) printf 'No checksum file at %s.\nUse the .sha256 file published next to the IPA by CI.' "$1" ;;
    checksum-mismatch) printf 'The IPA does not match its checksum (%s). It is corrupt or was changed.\nDownload it again.' "$1" ;;
    bundle-id-unreadable) printf 'Could not read the bundle ID from %s. Is it a TapSpend IPA, and are unzip and python3 installed?' "$1" ;;
    bundle-id-mismatch) printf 'The IPA bundle ID is %s but %s is expected.\nInstalling a different ID would create a second app and lose your data.' "$1" "$2" ;;
    bundle-id-unknown) printf 'Cannot determine the expected bundle ID. Run from the repository or set TAPSPEND_EXPECTED_BUNDLE_ID.' ;;
    xtool-missing) printf 'xtool %s was not found. Put the pinned AppImage at %s or on PATH as `xtool`.' "$XTOOL_VERSION" "$KIT_XTOOL" ;;
    xtool-version) printf 'xtool must be version %s but reported: %s' "$XTOOL_VERSION" "$1" ;;
    xtool-login) printf 'xtool has no usable saved login (missing or expired).\nLog in once, then run this script again:\n  %s' "$XTOOL_LOGIN_COMMAND" ;;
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
    credential-argument | unexpected-argument | unknown-option | conflicting-sources | missing-value | invalid-run-id) echo 64 ;;
    ipa-missing | checksum-missing) echo 66 ;;
    *) echo 1 ;;
  esac
}

fail() { # key [args...]
  printf 'error[%s]: %s\n' "$1" "$(message_text "$@")" >&2
  exit "$(exit_code_for "$1")"
}

info() { printf '%s\n' "$*"; }

# --- Arguments -------------------------------------------------------------------------
IPA=""
RUN_ID=""
DRY_RUN=false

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
      -h | --help) sed -n '2,22p' "$0"; exit 0 ;;
      --dry-run) DRY_RUN=true ;;
      --ipa) option_value "$1" "${2:-}"; IPA="$2"; shift ;;
      --run-id) option_value "$1" "${2:-}"; RUN_ID="$2"; shift ;;
      -*) if looks_like_credential "$1"; then fail credential-argument; fi; fail unknown-option "${1%%=*}" ;;
      *) if looks_like_credential "$1"; then fail credential-argument; fi; fail unexpected-argument ;;
    esac
    shift
  done
  if [ -n "$IPA" ] && [ -n "$RUN_ID" ]; then fail conflicting-sources; fi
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

check_ipa_present() {
  [ -f "$IPA" ] || fail ipa-missing "$IPA"
}

check_checksum() {
  local expected actual
  [ -f "$IPA.sha256" ] || fail checksum-missing "$IPA.sha256"
  expected="$(first_field < "$IPA.sha256")"
  actual="$("$SHA256" "$IPA" | first_field)"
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

resolve_xtool() {
  if [ -z "$XTOOL" ]; then
    if [ -x "$KIT_XTOOL" ]; then XTOOL="$KIT_XTOOL"; else XTOOL="xtool"; fi
  fi
  command -v "$XTOOL" >/dev/null 2>&1 || fail xtool-missing
}

check_xtool_version() {
  local reported
  reported="$("$XTOOL" --version 2>&1 | head -1)" || true
  printf '%s\n' "$reported" | grep -Eq "(^|[^0-9.])${XTOOL_VERSION//./\\.}($|[^0-9.])" \
    || fail xtool-version "${reported:-no output}"
}

# xtool 1.24.0 exits 0 even when logged out and prints "Logged out", so the text is checked too.
check_xtool_login() {
  local status_text
  status_text="$("$XTOOL" auth status 2>&1)" || fail xtool-login
  ! printf '%s' "$status_text" | grep -Eiq 'logged[[:space:]]+out' || fail xtool-login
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

run_preflight() {
  check_ipa_present
  check_checksum
  check_bundle_id
  resolve_xtool
  check_xtool_version
  check_xtool_login
  check_usbmuxd
  check_device
}

# --- Install -----------------------------------------------------------------------------
install_app() {
  info "Installing $(basename "$IPA") on the iPhone (iOS $IOS_VERSION) with xtool $XTOOL_VERSION"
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
  trap cleanup EXIT
  parse_args "$@"
  if [ -z "$IPA" ]; then download_artifact; fi
  run_preflight
  info "All checks passed (bundle ID, checksum, xtool $XTOOL_VERSION login, usbmuxd, iPhone iOS $IOS_VERSION)."
  if "$DRY_RUN"; then
    info "Dry run: not installing. Would run: $XTOOL install --udid $UDID $IPA"
    return 0
  fi
  install_app
}

main "$@"
