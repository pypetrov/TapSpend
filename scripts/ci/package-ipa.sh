#!/usr/bin/env bash
# Packages an unsigned device build into TapSpend-unsigned.ipa with its checksum
# and build metadata. The result contains no credential, certificate or profile.
#
# usage: package-ipa.sh <path/to/TapSpend.app> <output-dir>
set -euo pipefail

if [ "$#" -ne 2 ]; then
  echo "usage: $0 <path/to/TapSpend.app> <output-dir>" >&2
  exit 64
fi

app="$1"
out="$2"

if [ ! -d "$app" ]; then
  echo "error: app bundle not found: $app" >&2
  exit 66
fi

root="$(cd "$(dirname "$0")/../.." && pwd)"
mkdir -p "$out"
out="$(cd "$out" && pwd)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

mkdir "$work/Payload"
cp -R "$app" "$work/Payload/"
( cd "$work" && zip -qry "$out/TapSpend-unsigned.ipa" Payload )

( cd "$out" && shasum -a 256 TapSpend-unsigned.ipa > TapSpend-unsigned.ipa.sha256 )

bundle_id="$(sed -n 's/^PRODUCT_BUNDLE_IDENTIFIER *= *//p' "$root/Config/Signing.xcconfig" | head -1)"
{
  echo "source_bundle_id=$bundle_id"
  echo "commit=${GITHUB_SHA:-$(git -C "$root" rev-parse HEAD 2>/dev/null || echo unknown)}"
  echo "built_at_utc=$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  echo "xcode=$(xcodebuild -version 2>/dev/null | tr '\n' ' ' || echo unknown)"
  echo "sha256=$(cut -d' ' -f1 "$out/TapSpend-unsigned.ipa.sha256")"
} > "$out/build-info.txt"

echo "Created $out/TapSpend-unsigned.ipa"
cat "$out/build-info.txt"
