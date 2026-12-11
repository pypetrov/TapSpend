#!/usr/bin/env bash
# Prints the UDID of an available iPhone simulator, preferring the newest iOS runtime.
# Used only on the macOS CI runner (needs xcrun/simctl and python3).
set -euo pipefail

xcrun simctl list devices available --json | python3 -c '
import json, re, sys

data = json.load(sys.stdin)["devices"]

def runtime_version(key):
    m = re.search(r"iOS-(\d+)-(\d+)", key)
    return (int(m.group(1)), int(m.group(2))) if m else None

candidates = []
for runtime, devices in data.items():
    version = runtime_version(runtime)
    if version is None:
        continue
    for device in devices:
        if device.get("isAvailable", True) and device["name"].startswith("iPhone"):
            candidates.append((version, device["name"], device["udid"]))

if not candidates:
    sys.exit("No available iPhone simulator found")

candidates.sort()
version, name, udid = candidates[-1]
print(f"Selected simulator: {name} (iOS {version[0]}.{version[1]})", file=sys.stderr)
print(udid)
'
