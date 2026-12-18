#!/usr/bin/env bash
# Exports the screenshots a UI-test run attached to its result bundle as PNG (or JPEG) files with
# readable names, such as `dark-axl_settings.png`. Xcode names exported files with a UUID; the
# manifest next to them maps each to the attachment's name, which the tests choose. Attachments
# that belong to a failed test step (screenshots and recordings Xcode keeps for a failure, and the
# ones a test attaches while failing) get a `failure-` prefix, so they are easy to find.
# Usage: export-screenshots.sh <TestResults.xcresult> <output-dir>
# Needs xcrun (Xcode's xcresulttool) and /usr/bin/python3, both part of the macOS runner image.
set -euo pipefail
if [ "$#" -ne 2 ]; then
  echo "usage: $0 <TestResults.xcresult> <output-dir>" >&2
  exit 2
fi
bundle="$1"
output="$2"
if [ ! -d "$bundle" ]; then
  echo "No result bundle at $bundle; nothing to export"
  exit 0
fi
raw="$(mktemp -d)"
trap 'rm -rf "$raw"' EXIT
mkdir -p "$output"
xcrun xcresulttool export attachments --path "$bundle" --output-path "$raw"
python3 - "$raw" "$output" <<'PY'
import json, os, re, shutil, sys
raw, output = sys.argv[1], sys.argv[2]
with open(os.path.join(raw, "manifest.json")) as manifest:
    tests = json.load(manifest)
# Xcode appends "_<index>_<UUID>" to the attachment's name.
suffix = re.compile(r"_\d+_[0-9A-Fa-f-]{36}$")
used, count = set(), 0
for test in tests:
    for attachment in test.get("attachments", []):
        stem, extension = os.path.splitext(attachment["suggestedHumanReadableName"])
        source = os.path.join(raw, attachment["exportedFileName"])
        # A name such as "UI Snapshot 10.10.28 PM" has no extension; ".28 PM" is part of the name.
        if not re.fullmatch(r"\.[A-Za-z0-9]{1,5}", extension):
            stem, extension = attachment["suggestedHumanReadableName"], ""
        name = re.sub(r"[^A-Za-z0-9._-]+", "-", suffix.sub("", stem)).strip("-") or "attachment"
        if attachment.get("isAssociatedWithFailure"):
            name = "failure-" + name
        candidate, n = name, 1
        while candidate in used:
            n += 1
            candidate = f"{name}-{n}"
        used.add(candidate)
        shutil.copyfile(source, os.path.join(output, candidate + (extension or os.path.splitext(source)[1])))
        count += 1
print(f"Exported {count} attachments to {output}")
PY
