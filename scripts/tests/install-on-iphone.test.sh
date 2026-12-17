#!/usr/bin/env bash
# Tests for scripts/install-on-iphone.sh. Every external probe (iPhone listing, usbmuxd,
# xtool, gh, bundle ID reader) is replaced by a stub, so no phone, login or network is
# needed. Each preflight failure must exit with its code, print its error tag and
# never reach the install step.
set -uo pipefail
INSTALLER="$(cd "$(dirname "$0")/.." && pwd)/install-on-iphone.sh"
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
workdir="$(mktemp -d)"
trap 'rm -rf "$workdir"' EXIT
stubs="$workdir/stubs"
fixture="$workdir/fixture"
install_log="$workdir/install.log"
pass=0
fail=0

# --- Stand-in probes; behaviour is chosen per case through STUB_* variables --------------
write_stub() { # name body
  printf '#!/usr/bin/env bash\n%s\n' "$2" > "$stubs/$1"
  chmod +x "$stubs/$1"
}

make_stubs() {
  mkdir -p "$stubs"
  write_stub idevice_id 'printf "%s\n" "${STUB_DEVICES-UDID-1}" | tr , "\n"'
  write_stub ideviceinfo '[ -z "${STUB_DEVICE_ERROR:-}" ] || { echo "$STUB_DEVICE_ERROR" >&2; exit 1; }
echo "${STUB_IOS-26.0.1}"'
  write_stub usbmuxd 'exit "${STUB_USBMUXD_RC-0}"'
  write_stub bundle_id '[ -z "${STUB_BUNDLE_FAIL:-}" ] || exit 1
echo "${STUB_BUNDLE_ID-$STUB_EXPECTED_ID}"'
  write_stub xtool 'case "$1" in
  --version) echo "${STUB_XTOOL_VERSION-1.24.0}" ;;
  auth) [ -z "${STUB_AUTH_OUT:-}" ] || echo "$STUB_AUTH_OUT"; exit "${STUB_AUTH_RC-0}" ;;
  install) echo "$*" >> "$STUB_LOG"; exit "${STUB_INSTALL_RC-0}" ;;
esac'
  write_stub gh 'if [ "$1 $2" = "run list" ]; then echo "${STUB_GH_RUN-4242}"; exit 0; fi
echo "$*" >> "$STUB_GH_LOG"
[ -z "${STUB_GH_FAIL:-}" ] || exit 1
while [ "$#" -gt 0 ]; do [ "$1" = --dir ] && dest="$2"; shift; done
cp "$STUB_FIXTURE"/TapSpend-unsigned.ipa* "$dest/"'
}

make_fixture() { # dir : a fake IPA with the checksum file CI publishes beside it
  mkdir -p "$1"
  printf 'not a real ipa\n' > "$1/TapSpend-unsigned.ipa"
  ( cd "$1" && sha256sum TapSpend-unsigned.ipa > TapSpend-unsigned.ipa.sha256 )
}

# --- Harness ------------------------------------------------------------------------------
expected_id="$(sed -n 's/^PRODUCT_BUNDLE_IDENTIFIER *= *//p' "$ROOT/Config/Signing.xcconfig" | head -1)"

run_installer() { # [VAR=value ...] -- [installer args] ; sets $out and $status
  local -a vars=()
  while [ "$#" -gt 0 ] && [ "$1" != "--" ]; do vars+=("$1"); shift; done
  shift
  : > "$install_log"
  out="$(env \
    TAPSPEND_IDEVICE_ID="$stubs/idevice_id" TAPSPEND_IDEVICEINFO="$stubs/ideviceinfo" \
    TAPSPEND_USBMUXD_PROBE="$stubs/usbmuxd" TAPSPEND_BUNDLE_ID_PROBE="$stubs/bundle_id" \
    TAPSPEND_XTOOL="$stubs/xtool" TAPSPEND_GH="$stubs/gh" \
    STUB_LOG="$install_log" STUB_GH_LOG="$workdir/gh.log" STUB_FIXTURE="$fixture" \
    STUB_EXPECTED_ID="$expected_id" "${vars[@]}" \
    "$INSTALLER" "$@" 2>&1)"
  status=$?
}

record() { # description ok
  if [ "$2" = true ]; then
    pass=$((pass + 1))
  else
    fail=$((fail + 1))
    echo "FAIL: $1 [exit $status]"
    printf '%s\n' "$out"
  fi
}

installed() { [ -s "$install_log" ]; }

expect_failure() { # description tag exit-code [VAR=value ...] -- [args]
  local description="$1" tag="$2" code="$3"
  shift 3
  run_installer "$@"
  if [ "$status" -eq "$code" ] && printf '%s' "$out" | grep -q -F "error[$tag]" && ! installed; then
    record "$description" true
  else
    record "$description (expected error[$tag], exit $code, no install)" false
  fi
}

expect_success() { # description needle [VAR=value ...] -- [args]
  local description="$1" needle="$2"
  shift 2
  run_installer "$@"
  if [ "$status" -eq 0 ] && printf '%s' "$out" | grep -q -F -- "$needle"; then
    record "$description" true
  else
    record "$description (expected exit 0 with '$needle')" false
  fi
}

make_stubs
make_fixture "$fixture"
ipa="$fixture/TapSpend-unsigned.ipa"

# --- Success paths -------------------------------------------------------------------------
expect_success "local IPA installs" "Installed." -- --ipa "$ipa"
if installed && grep -q -F "install --udid UDID-1 $ipa" "$install_log"; then
  record "install targets the single device with the verified IPA" true
else
  record "install targets the single device with the verified IPA" false
fi
expect_success "iOS 26 exactly is accepted" "Installed." STUB_IOS=26.0 -- --ipa "$ipa"
expect_success "GitHub mode downloads the latest run" "CI run 4242" --
if grep -q -F "run download 4242 --name tapspend-unsigned-ipa" "$workdir/gh.log" && installed; then
  record "latest artifact is downloaded by name and installed" true
else
  record "latest artifact is downloaded by name and installed" false
fi
expect_success "GitHub mode honours --run-id" "CI run 777" -- --run-id 777
run_installer -- --dry-run --ipa "$ipa"
if [ "$status" -eq 0 ] && printf '%s' "$out" | grep -q -F "Dry run: not installing" && ! installed; then
  record "dry run passes every check and installs nothing" true
else
  record "dry run passes every check and installs nothing" false
fi
run_installer -- --help
if [ "$status" -eq 0 ] && printf '%s' "$out" | grep -q -F "xtool auth login"; then
  record "--help documents the login command" true
else
  record "--help documents the login command" false
fi

# --- Source failures -----------------------------------------------------------------------
expect_failure "missing IPA" ipa-missing 66 -- --ipa "$workdir/nope.ipa"
make_fixture "$workdir/nosum"; rm "$workdir/nosum/TapSpend-unsigned.ipa.sha256"
expect_failure "missing checksum file" checksum-missing 66 -- --ipa "$workdir/nosum/TapSpend-unsigned.ipa"
make_fixture "$workdir/badsum"; echo "tampered" >> "$workdir/badsum/TapSpend-unsigned.ipa"
expect_failure "checksum mismatch" checksum-mismatch 1 -- --ipa "$workdir/badsum/TapSpend-unsigned.ipa"
expect_failure "bundle ID mismatch" bundle-id-mismatch 1 STUB_BUNDLE_ID=com.example.other -- --ipa "$ipa"
expect_failure "unreadable bundle ID" bundle-id-unreadable 1 STUB_BUNDLE_FAIL=1 -- --ipa "$ipa"
expect_failure "gh not installed" tool-missing 1 TAPSPEND_GH="$stubs/absent" --
expect_failure "gh cannot download" gh-failed 1 STUB_GH_FAIL=1 --
expect_failure "no successful CI run" gh-failed 1 STUB_GH_RUN= --

# --- xtool failures ------------------------------------------------------------------------
expect_failure "xtool not found" xtool-missing 1 TAPSPEND_XTOOL="$stubs/absent" -- --ipa "$ipa"
for version in 1.23.0 1.24.1 11.24.0 1.24.01 ""; do
  expect_failure "xtool version '$version' rejected" xtool-version 1 STUB_XTOOL_VERSION="$version" -- --ipa "$ipa"
done
expect_failure "missing or expired xtool login" xtool-login 1 STUB_AUTH_RC=1 -- --ipa "$ipa"
expect_failure "logged-out status with a zero exit code" xtool-login 1 STUB_AUTH_OUT="Logged out" -- --ipa "$ipa"
expect_success "a logged-in status passes" "All checks passed" STUB_AUTH_OUT="Logged in as someone" -- --dry-run --ipa "$ipa"
run_installer STUB_AUTH_RC=1 -- --ipa "$ipa"
if printf '%s' "$out" | grep -q -F "xtool auth login"; then
  record "login failure shows the exact login command" true
else
  record "login failure shows the exact login command" false
fi

# --- USB and device failures ---------------------------------------------------------------
expect_failure "usbmuxd not running" usbmuxd-down 1 STUB_USBMUXD_RC=1 -- --ipa "$ipa"
expect_failure "no device connected" no-device 1 STUB_DEVICES= -- --ipa "$ipa"
expect_failure "two devices connected" multiple-devices 1 STUB_DEVICES=UDID-1,UDID-2 -- --ipa "$ipa"
expect_failure "locked device" device-not-ready 1 STUB_DEVICE_ERROR="ERROR: Device is locked" -- --ipa "$ipa"
expect_failure "device does not trust laptop" device-not-ready 1 STUB_DEVICE_ERROR="ERROR: Please accept the trust dialog" -- --ipa "$ipa"
expect_failure "iOS 25 rejected" ios-too-old 1 STUB_IOS=25.6.1 -- --ipa "$ipa"
expect_failure "iOS 9 rejected (numeric, not text, comparison)" ios-too-old 1 STUB_IOS=9.3.5 -- --ipa "$ipa"
expect_failure "unreadable iOS version" device-not-ready 1 STUB_IOS=unknown -- --ipa "$ipa"
expect_failure "libimobiledevice tools missing" tool-missing 1 TAPSPEND_IDEVICE_ID="$stubs/absent" -- --ipa "$ipa"
# Unlike the preflight failures, this one does reach xtool (and so records an attempt).
run_installer STUB_INSTALL_RC=1 -- --ipa "$ipa"
if [ "$status" -eq 1 ] && printf '%s' "$out" | grep -q -F "error[install-failed]"; then
  record "xtool install failure is reported" true
else
  record "xtool install failure is reported" false
fi

# --- Argument handling -----------------------------------------------------------------------
secret="hunter2-s3cret"
for args in "--password $secret" "--password=$secret" "--apple-id me@example.com" "me@example.com" "--token=$secret"; do
  # shellcheck disable=SC2086
  expect_failure "credential-looking argument '${args%% *}' rejected" credential-argument 64 -- --ipa "$ipa" $args
  if printf '%s' "$out" | grep -q -F "$secret"; then record "credential value is never echoed" false; fi
done
expect_failure "positional argument rejected" unexpected-argument 64 -- "$secret"
expect_failure "short password flag rejected as unknown" unknown-option 64 -- --ipa "$ipa" -p "$secret"
expect_failure "unknown option rejected" unknown-option 64 -- --frobnicate
expect_failure "--ipa and --run-id conflict" conflicting-sources 64 -- --ipa "$ipa" --run-id 5
expect_failure "--ipa needs a value" missing-value 64 -- --ipa
expect_failure "non-numeric run id" invalid-run-id 64 -- --run-id abc

# --- The real bundle ID reader (default probe) on a genuine zip with a binary plist ------------
if command -v python3 >/dev/null 2>&1 && command -v unzip >/dev/null 2>&1; then
  make_real_ipa() { # dir bundle-id
    mkdir -p "$1"
    python3 - "$1/TapSpend-unsigned.ipa" "$2" <<'PY'
import plistlib, sys, zipfile
with zipfile.ZipFile(sys.argv[1], "w") as z:
    z.writestr("Payload/TapSpend.app/Info.plist",
               plistlib.dumps({"CFBundleIdentifier": sys.argv[2]}, fmt=plistlib.FMT_BINARY))
PY
    ( cd "$1" && sha256sum TapSpend-unsigned.ipa > TapSpend-unsigned.ipa.sha256 )
  }
  make_real_ipa "$workdir/real-ok" "$expected_id"
  expect_success "default reader accepts the matching bundle ID in a real IPA" "Installed." \
    TAPSPEND_BUNDLE_ID_PROBE= -- --ipa "$workdir/real-ok/TapSpend-unsigned.ipa"
  make_real_ipa "$workdir/real-bad" "com.example.other"
  expect_failure "default reader detects another bundle ID in a real IPA" bundle-id-mismatch 1 \
    TAPSPEND_BUNDLE_ID_PROBE= -- --ipa "$workdir/real-bad/TapSpend-unsigned.ipa"
else
  echo "SKIP: python3 or unzip missing, real bundle ID reader not tested"
fi

echo "install-on-iphone tests: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
