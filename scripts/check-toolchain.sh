#!/usr/bin/env bash
# Reports whether this machine can build and test TapSpend's cross-platform code.
# Read-only: it never installs, removes or changes anything.
set -u

status=0
expected="$(tr -d '[:space:]' < "$(dirname "$0")/../.swift-version" 2>/dev/null || true)"

# Pick up swiftly's environment without modifying any profile.
swiftly_env="${SWIFTLY_HOME_DIR:-$HOME/.local/share/swiftly}/env.sh"
if ! command -v swift >/dev/null 2>&1 && [ -f "$swiftly_env" ]; then
  # shellcheck disable=SC1090
  . "$swiftly_env"
fi

if command -v swift >/dev/null 2>&1; then
  actual="$(swift --version 2>&1 | head -1)"
  echo "swift:   $actual"
  case "$actual" in
    *"$expected"*) echo "         matches .swift-version ($expected)" ;;
    *) echo "         NOTE: .swift-version asks for $expected"; ;;
  esac
else
  echo "swift:   MISSING (install with swiftly: https://www.swift.org/install/linux/)"
  status=1
fi

# System libraries the Swift toolchain lists for Ubuntu 24.04.
missing=()
for pkg in binutils git gnupg2 libc6-dev libcurl4-openssl-dev libedit2 libgcc-13-dev \
           libncurses-dev libpython3-dev libsqlite3-0 libstdc++-13-dev libxml2-dev \
           libz3-dev pkg-config tzdata unzip zlib1g-dev; do
  if ! dpkg-query -W -f='${Status}' "$pkg" 2>/dev/null | grep -q "install ok installed"; then
    missing+=("$pkg")
  fi
done

if [ "${#missing[@]}" -eq 0 ]; then
  echo "system libraries: all present"
else
  echo "system libraries MISSING: ${missing[*]}"
  echo "  install with: sudo apt-get install -y ${missing[*]}"
  status=1
fi

for tool in git curl; do
  command -v "$tool" >/dev/null 2>&1 && echo "$tool: present" || { echo "$tool: MISSING"; status=1; }
done

exit "$status"
