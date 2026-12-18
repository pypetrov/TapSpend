#!/usr/bin/env bash
# Prints the UDID of an available iPhone simulator, preferring the newest iOS runtime and then a
# regular phone ("iPhone 17", "iPhone 17 Pro") over unusual form factors such as "iPhone Duo",
# whose narrow layout makes the exported screenshots unrepresentative.
# Used only on the macOS CI runner (needs xcrun/simctl and python3).
set -euo pipefail

xcrun simctl list devices available --json | python3 -c '
import json, re, sys

data = json.load(sys.stdin)["devices"]

def runtime_version(key):
    m = re.search(r"iOS-(\d+)-(\d+)", key)
    return (int(m.group(1)), int(m.group(2))) if m else None

def is_regular_phone(name):
    return re.fullmatch(r"iPhone( \d+\w*)?( Pro| Plus)?", name) is not None
def generation(name):
    m = re.search(r"\d+", name)
    return int(m.group()) if m else 0
candidates = []
for runtime, devices in data.items():
    version = runtime_version(runtime)
    if version is None:
        continue
    for device in devices:
        if device.get("isAvailable", True) and device["name"].startswith("iPhone"):
            candidates.append((version, is_regular_phone(device["name"]), generation(device["name"]), device["name"], device["udid"]))

if not candidates:
    sys.exit("No available iPhone simulator found")

candidates.sort()
print("Candidates: " + ", ".join(sorted({f"{c[3]} (iOS {c[0][0]}.{c[0][1]})" for c in candidates})), file=sys.stderr)
version, _, _, name, udid = candidates[-1]
print(f"Selected simulator: {name} (iOS {version[0]}.{version[1]})", file=sys.stderr)
print(udid)
'
