#!/usr/bin/env bash
# Installs XcodeGen on a CI runner after verifying the download's SHA-256, and adds it to PATH.
set -euo pipefail
VERSION="2.49.1"
# SHA-256 of https://github.com/yonaskolb/XcodeGen/releases/download/2.49.1/xcodegen.zip
SHA256="85a9fc411a8d0c1679093b9cd56f6cc4d6b360758eb8a0819cc730e10730f63b"
dir="${RUNNER_TEMP:?RUNNER_TEMP is not set}"
curl -fsSL -o "$dir/xcodegen.zip" \
  "https://github.com/yonaskolb/XcodeGen/releases/download/${VERSION}/xcodegen.zip"
echo "${SHA256}  $dir/xcodegen.zip" | shasum -a 256 -c -
unzip -q "$dir/xcodegen.zip" -d "$dir"
echo "$dir/xcodegen/bin" >> "$GITHUB_PATH"
