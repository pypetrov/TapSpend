#!/usr/bin/env bash
# Records the state of the development environment in .dev-env/manifest.tsv so the
# final cleanup knows exactly what the project added (requirement 20).
#
#   scripts/dev-setup.sh                     probe, record, print any sudo command needed
#   scripts/dev-setup.sh --bootstrap-session also record what was installed while the
#                                            project was being started (run once)
#
# This script never uses sudo, never installs system packages and never installs an
# emulator, simulator or virtual machine. It only:
#   * builds the small statically linked `dev-environment` helper into .dev-env/bin
#   * appends records to the manifest
#   * prints the single sudo command you should run yourself
#
# Re-recording an item never changes its origin: something recorded as added by the
# project stays that way even though it is, of course, present on later runs.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DEV_DIR="$ROOT/.dev-env"
MANIFEST="${TAPSPEND_MANIFEST:-$DEV_DIR/manifest.tsv}"
HELPER="$DEV_DIR/bin/dev-environment"
SWIFTLY_HOME="${SWIFTLY_HOME_DIR:-$HOME/.local/share/swiftly}"

bootstrap=false
for arg in "$@"; do
  case "$arg" in
    --bootstrap-session) bootstrap=true ;;
    -h|--help) sed -n '2,16p' "$0"; exit 0 ;;
    *) echo "unknown option: $arg" >&2; exit 64 ;;
  esac
done

if ! command -v swift >/dev/null 2>&1 && [ -f "$SWIFTLY_HOME/env.sh" ]; then
  # shellcheck disable=SC1091
  . "$SWIFTLY_HOME/env.sh"
fi

mkdir -p "$DEV_DIR/bin"

# --- 1. Build the helper (static, so it keeps working after Swift is removed) -------
if command -v swift >/dev/null 2>&1; then
  echo "Building the dev-environment helper (statically linked)..."
  ( cd "$ROOT" && swift build -c release --product dev-environment --static-swift-stdlib >/dev/null )
  cp "$ROOT/.build/release/dev-environment" "$HELPER"
  chmod +x "$HELPER"
elif [ ! -x "$HELPER" ]; then
  echo "error: Swift is not available and no helper has been built yet." >&2
  exit 69
fi

# --- 2. Recording helpers ----------------------------------------------------------
installed() { # apt package name
  dpkg-query -W -f='${Status}' "$1" 2>/dev/null | grep -q "install ok installed"
}

record() { # kind identifier origin [metadata key=value]
  local meta=()
  if [ -n "${4:-}" ]; then meta=(--meta "$4"); fi
  "$HELPER" record "$MANIFEST" --kind "$1" --id "$2" --origin "$3" "${meta[@]}" >/dev/null
}

# --- 3. One-time record of what the project installed while starting up ------------
if $bootstrap; then
  echo "Recording items installed for TapSpend development..."
  swiftly_version="$("$SWIFTLY_HOME/bin/swiftly" --version 2>/dev/null || true)"
  swift_version="$(swift --version 2>/dev/null | sed -n 's/.*Swift version \([0-9][0-9.]*\).*/\1/p' | head -1)"
  if [ -n "$swiftly_version" ]; then record swiftly "$swiftly_version" addedByProject "home=$SWIFTLY_HOME"; fi
  if [ -n "$swift_version" ]; then record swiftToolchain "$swift_version" addedByProject "home=$SWIFTLY_HOME"; fi
  if grep -q "Added by swiftly" "$HOME/.profile" 2>/dev/null; then
    record swiftlyProfileEntry "$HOME/.profile" addedByProject "marker=Added by swiftly"
  fi
  if [ -d "$HOME/.swiftpm" ]; then record swiftPackageCache "$HOME/.swiftpm" addedByProject; fi
  if [ -d "$HOME/.cache/org.swift.swiftpm" ]; then record swiftPackageCache "$HOME/.cache/org.swift.swiftpm" addedByProject; fi
  if [ -d "$ROOT/.build" ]; then record buildOutput "$ROOT/.build" addedByProject; fi
  # Already on the machine before this project started:
  if installed usbmuxd; then record usbmuxd usbmuxd preExisting; fi
fi

# --- 4. Probe what is present; anything not already recorded was there before ------
echo "Probing the environment..."
if installed usbmuxd; then record usbmuxd usbmuxd preExisting; fi
if command -v gh >/dev/null 2>&1; then
  record githubCLI gh preExisting
  if gh auth status >/dev/null 2>&1; then record githubLogin github.com preExisting; fi
fi
if installed libimobiledevice-utils; then record iphoneTool libimobiledevice-utils preExisting; fi
if command -v code >/dev/null 2>&1; then
  record editor vscode preExisting
  if code --list-extensions 2>/dev/null | grep -qi '^swiftlang.swift-vscode$'; then
    record editorExtension swiftlang.swift-vscode preExisting
  fi
fi
if [ -d "$HOME/.config/xtool" ]; then record xtoolLogin "$HOME/.config/xtool" preExisting; fi

# --- 5. Missing pieces: record the request as ours, then print the sudo command -----
missing=()
for pkg in gnupg2 libcurl4-openssl-dev libxml2-dev libncurses-dev libz3-dev pkg-config; do
  if ! installed "$pkg"; then
    missing+=("$pkg")
    record swiftSystemLibrary "$pkg" addedByProject "status=requested"
  fi
done
if ! command -v gh >/dev/null 2>&1; then
  missing+=(gh)
  record githubCLI gh addedByProject "status=requested"
fi
if ! installed libimobiledevice-utils; then
  missing+=(libimobiledevice-utils)
  record iphoneTool libimobiledevice-utils addedByProject "status=requested"
fi

"$HELPER" validate "$MANIFEST"

if [ "${#missing[@]}" -gt 0 ]; then
  echo
  echo "Run this yourself (it needs your sudo password):"
  echo
  echo "  sudo apt-get install -y ${missing[*]}"
  echo
  echo "Then rerun scripts/dev-setup.sh. GitHub CLI, libimobiledevice-utils and your"
  echo "xtool login are protected: final cleanup never removes them. Cleanup skips any"
  echo "requested package that was never installed."
fi
