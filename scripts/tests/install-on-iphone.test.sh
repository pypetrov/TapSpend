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
builds="$workdir/builds"
fixture="$workdir/fixture"
install_log="$workdir/install.log"
anisette_log="$workdir/anisette.log"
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
  --version) echo "xtool unversioned-dirty" ;;
  auth) [ -z "${STUB_AUTH_OUT:-}" ] || echo "$STUB_AUTH_OUT"; exit "${STUB_AUTH_RC-0}" ;;
  ds) echo "$*" >> "$STUB_ANISETTE_LOG"
    [ -z "${STUB_ANISETTE_SLEEP:-}" ] || sleep "$STUB_ANISETTE_SLEEP"
    printf "%s\n" "${STUB_ANISETTE_OUT-X-Apple-I-MD-M: stub-machine-data}"
    exit "${STUB_ANISETTE_RC-0}" ;;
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

# --- xtool builds: copies of the stub that differ only in content, so in checksum --------
make_build() { # name
  mkdir -p "$builds"
  { cat "$stubs/xtool"; echo "# build $1"; } > "$builds/$1"
  chmod +x "$builds/$1"
}

allowlist_line() { # file label
  printf '%s|%s|%s\n' "$(sha256sum "$1" | awk '{print $1}')" "$(basename "$1")" "$2"
}

make_kit() { # dir [build-name...] : a kit directory holding copies of the named builds
  local dir="$1" name
  shift
  mkdir -p "$dir"
  for name in "$@"; do cp "$builds/$name" "$dir/"; done
}

# --- Harness ------------------------------------------------------------------------------
expected_id="$(sed -n 's/^PRODUCT_BUNDLE_IDENTIFIER *= *//p' "$ROOT/Config/Signing.xcconfig" | head -1)"

run_installer() { # [VAR=value ...] -- [installer args] ; sets $out and $status
  local -a vars=()
  while [ "$#" -gt 0 ] && [ "$1" != "--" ]; do vars+=("$1"); shift; done
  shift
  : > "$install_log"
  : > "$anisette_log"
  out="$(env \
    TAPSPEND_IDEVICE_ID="$stubs/idevice_id" TAPSPEND_IDEVICEINFO="$stubs/ideviceinfo" \
    TAPSPEND_USBMUXD_PROBE="$stubs/usbmuxd" TAPSPEND_BUNDLE_ID_PROBE="$stubs/bundle_id" \
    TAPSPEND_XTOOL="$stubs/xtool" TAPSPEND_XTOOL_ALLOWLIST="$workdir/allowlist" \
    TAPSPEND_GH="$stubs/gh" \
    STUB_LOG="$install_log" STUB_ANISETTE_LOG="$anisette_log" STUB_GH_LOG="$workdir/gh.log" \
    STUB_FIXTURE="$fixture" STUB_EXPECTED_ID="$expected_id" "${vars[@]}" \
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

check() { # description command... : records whether the command succeeds
  local description="$1"
  shift
  if "$@"; then record "$description" true; else record "$description" false; fi
}

installed() { [ -s "$install_log" ]; }
output_has() { printf '%s' "$out" | grep -q -F -- "$1"; }
anisette_calls() { wc -l < "$anisette_log" | tr -d ' '; }

expect_failure() { # description tag exit-code [VAR=value ...] -- [args]
  local description="$1" tag="$2" code="$3"
  shift 3
  run_installer "$@"
  if [ "$status" -eq "$code" ] && output_has "error[$tag]" && ! installed; then
    record "$description" true
  else
    record "$description (expected error[$tag], exit $code, no install)" false
  fi
}

expect_success() { # description needle [VAR=value ...] -- [args]
  local description="$1" needle="$2"
  shift 2
  run_installer "$@"
  if [ "$status" -eq 0 ] && output_has "$needle"; then
    record "$description" true
  else
    record "$description (expected exit 0 with '$needle')" false
  fi
}

make_stubs
make_fixture "$fixture"
ipa="$fixture/TapSpend-unsigned.ipa"
allowlist_line "$stubs/xtool" "stub build" > "$workdir/allowlist"
for name in xtool-fixed.AppImage xtool-new.AppImage xtool-old.AppImage xtool-rogue; do make_build "$name"; done
{
  echo "# test allow-list, most preferred first"
  allowlist_line "$builds/xtool-fixed.AppImage" "fixed build"
  allowlist_line "$builds/xtool-new.AppImage" "new official"
  allowlist_line "$builds/xtool-old.AppImage" "old official"
} > "$workdir/kit-allowlist"
make_kit "$workdir/kit-all" xtool-old.AppImage xtool-new.AppImage xtool-fixed.AppImage
make_kit "$workdir/kit-fallback" xtool-old.AppImage xtool-new.AppImage
make_kit "$workdir/kit-old" xtool-old.AppImage
make_kit "$workdir/kit-empty"
make_kit "$workdir/kit-tampered" xtool-old.AppImage
cp "$builds/xtool-rogue" "$workdir/kit-tampered/xtool-fixed.AppImage"
mkdir -p "$workdir/path-ok" "$workdir/path-rogue"
cp "$builds/xtool-new.AppImage" "$workdir/path-ok/xtool"
cp "$builds/xtool-rogue" "$workdir/path-rogue/xtool"
# Kit selection: no override, the test allow-list above.
kit=(TAPSPEND_XTOOL= TAPSPEND_XTOOL_ALLOWLIST="$workdir/kit-allowlist")

# --- Success paths -------------------------------------------------------------------------
expect_success "local IPA installs" "Installed." -- --ipa "$ipa"
check "install targets the single device with the verified IPA" \
  grep -q -F "install --udid UDID-1 $ipa" "$install_log"
check "the anisette server is checked exactly once" [ "$(anisette_calls)" = 1 ]
expect_success "iOS 26 exactly is accepted" "Installed." STUB_IOS=26.0 -- --ipa "$ipa"
expect_success "GitHub mode downloads the latest run" "CI run 4242" --
check "latest artifact is downloaded by name and installed" \
  eval 'grep -q -F "run download 4242 --name tapspend-unsigned-ipa" "$workdir/gh.log" && installed'
expect_success "GitHub mode honours --run-id" "CI run 777" -- --run-id 777
expect_success "--debug downloads the Debug artifact of the given run" "tapspend-debug-unsigned-ipa" -- --debug --run-id 888
check "the Debug artifact is requested by name from that run" \
  grep -q -F "run download 888 --name tapspend-debug-unsigned-ipa" "$workdir/gh.log"
run_installer -- --dry-run --ipa "$ipa"
check "dry run passes every check, including anisette, and installs nothing" \
  eval '[ "$status" -eq 0 ] && output_has "Dry run: not installing" && ! installed && [ "$(anisette_calls)" = 1 ]'
run_installer TAPSPEND_XTOOL_ALLOWLIST= -- --help
check "--help documents login, rebuild, server override and the built-in allow-list" \
  eval '[ "$status" -eq 0 ] && output_has "auth login" && output_has "docker compose run --build --rm -T xtool Linux/build.sh" &&
    output_has "b0b9e669b12226a7c99c1fe77eb46f101444ee8d" && output_has "6-7 GB" && output_has XTL_OMNISETTE_URL'
check "built-in allow-list lists the official fixed release first, then the self-built fallback" \
  eval '[ "$(printf "%s\n" "$out" | sed -n "/most preferred first:/{n;p;q}")" = "  xtool-1.26.0-x86_64.AppImage" ] &&
    printf "%s\n" "$out" | grep -q "^  xtool-1.25.1-b0b9e66-x86_64.AppImage$"' 
check "built-in allow-list holds only well-formed SHA-256 checksums" \
  eval 'printf "%s\n" "$out" | grep -q "^    SHA-256 " && ! printf "%s\n" "$out" | grep "^    SHA-256 " | grep -q -v -E "^    SHA-256 [0-9a-f]{64}$"'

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

# --- xtool selection: allow-listed by SHA-256, preferred build first -----------------------
expect_success "fixed build is accepted by checksum and preferred over official builds" \
  "Using xtool fixed build: $workdir/kit-all/xtool-fixed.AppImage" \
  "${kit[@]}" TAPSPEND_XTOOL_KIT_DIR="$workdir/kit-all" -- --dry-run --ipa "$ipa"
expect_success "without the fixed build the next allow-listed build is used" \
  "Using xtool new official: $workdir/kit-fallback/xtool-new.AppImage" \
  "${kit[@]}" TAPSPEND_XTOOL_KIT_DIR="$workdir/kit-fallback" -- --dry-run --ipa "$ipa"
expect_success "the last allow-listed build is the final fallback" \
  "Using xtool old official: $workdir/kit-old/xtool-old.AppImage" \
  "${kit[@]}" TAPSPEND_XTOOL_KIT_DIR="$workdir/kit-old" -- --dry-run --ipa "$ipa"
expect_failure "kit file with an unknown checksum is rejected, not skipped" xtool-unknown 1 \
  "${kit[@]}" TAPSPEND_XTOOL_KIT_DIR="$workdir/kit-tampered" -- --ipa "$ipa"
check "rejected xtool is never run" [ "$(anisette_calls)" = 0 ]
expect_success "override is validated by checksum and wins over the kit" \
  "Using xtool old official: $builds/xtool-old.AppImage" \
  "${kit[@]}" TAPSPEND_XTOOL_KIT_DIR="$workdir/kit-all" TAPSPEND_XTOOL="$builds/xtool-old.AppImage" -- --dry-run --ipa "$ipa"
expect_failure "override with an unknown checksum is rejected" xtool-unknown 1 \
  TAPSPEND_XTOOL="$builds/xtool-rogue" -- --ipa "$ipa"
expect_success "xtool on PATH is accepted only by its allow-listed checksum" \
  "Using xtool new official: $workdir/path-ok/xtool" \
  "${kit[@]}" TAPSPEND_XTOOL_KIT_DIR="$workdir/kit-empty" PATH="$workdir/path-ok:/usr/bin:/bin" -- --dry-run --ipa "$ipa"
expect_failure "xtool on PATH with an unknown checksum is rejected" xtool-unknown 1 \
  "${kit[@]}" TAPSPEND_XTOOL_KIT_DIR="$workdir/kit-empty" PATH="$workdir/path-rogue:/usr/bin:/bin" -- --ipa "$ipa"
expect_failure "no xtool in the kit or on PATH" xtool-missing 1 \
  "${kit[@]}" TAPSPEND_XTOOL_KIT_DIR="$workdir/kit-empty" PATH="/usr/bin:/bin" -- --ipa "$ipa"
check "missing xtool names the preferred file" output_has "xtool-fixed.AppImage"
expect_failure "override path not found" xtool-missing 1 TAPSPEND_XTOOL="$stubs/absent" -- --ipa "$ipa"

# --- xtool login ---------------------------------------------------------------------------
expect_failure "missing or expired xtool login" xtool-login 1 STUB_AUTH_RC=1 -- --ipa "$ipa"
expect_failure "logged-out status with a zero exit code" xtool-login 1 STUB_AUTH_OUT="Logged out" -- --ipa "$ipa"
expect_success "a logged-in status passes" "All checks passed" STUB_AUTH_OUT="Logged in." -- --dry-run --ipa "$ipa"
run_installer STUB_AUTH_RC=1 -- --ipa "$ipa"
check "login failure shows the exact login command" output_has "$stubs/xtool auth login"

# --- Anisette preflight: one attempt, no install, never retried ------------------------------
anisette_error="Error: DecodingError.keyNotFound: Key 'X-Apple-I-MD-M' not found in keyed decoding container."
expect_failure "anisette server error stops before installing" anisette-unavailable 69 \
  STUB_ANISETTE_RC=1 STUB_ANISETTE_OUT="$anisette_error" -- --ipa "$ipa"
check "anisette failure is not retried" [ "$(anisette_calls)" = 1 ]
check "anisette failure shows xtool's error and says to retry later" \
  eval 'output_has "Detail: Error: DecodingError.keyNotFound" && output_has "Try again later"'
expect_failure "anisette answer without X-Apple-I-MD-M stops" anisette-unavailable 69 \
  STUB_ANISETTE_OUT="X-Apple-I-MD: partial" -- --ipa "$ipa"
expect_failure "anisette server that does not answer in time stops" anisette-unavailable 69 \
  STUB_ANISETTE_SLEEP=5 TAPSPEND_ANISETTE_TIMEOUT=1 -- --ipa "$ipa"
check "timeout is named in the detail" output_has "no answer within 1 seconds"
expect_failure "dry run also stops when the anisette server fails" anisette-unavailable 69 \
  STUB_ANISETTE_RC=1 -- --dry-run --ipa "$ipa"
expect_failure "device problems are reported before contacting the anisette server" no-device 1 \
  STUB_DEVICES= STUB_ANISETTE_RC=1 -- --ipa "$ipa"
check "anisette server is not contacted when an earlier check fails" [ "$(anisette_calls)" = 0 ]
expect_success "anisette data is never printed" "Installed." \
  STUB_ANISETTE_OUT="X-Apple-I-MD-M: private-machine-data" -- --ipa "$ipa"
check "anisette data stays out of the output" eval '! output_has private-machine-data'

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
check "xtool install failure is reported" eval '[ "$status" -eq 1 ] && output_has "error[install-failed]"'

# --- Argument handling -----------------------------------------------------------------------
secret="hunter2-s3cret"
for args in "--password $secret" "--password=$secret" "--apple-id me@example.com" "me@example.com" "--token=$secret"; do
  # shellcheck disable=SC2086
  expect_failure "credential-looking argument '${args%% *}' rejected" credential-argument 64 -- --ipa "$ipa" $args
  if output_has "$secret"; then record "credential value is never echoed" false; fi
done
expect_failure "positional argument rejected" unexpected-argument 64 -- "$secret"
expect_failure "short password flag rejected as unknown" unknown-option 64 -- --ipa "$ipa" -p "$secret"
expect_failure "unknown option rejected" unknown-option 64 -- --frobnicate
expect_failure "--ipa and --run-id conflict" conflicting-sources 64 -- --ipa "$ipa" --run-id 5
expect_failure "--ipa needs a value" missing-value 64 -- --ipa
expect_failure "non-numeric run id" invalid-run-id 64 -- --run-id abc
expect_failure "--debug without a run id is refused" debug-needs-run-id 64 -- --debug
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
