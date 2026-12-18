#!/usr/bin/env bash
# Boots the Simulator that the tests will use, so the boot overlaps with other work.
#   boot-simulator.sh start   Picks a Simulator (pick-simulator.sh), starts booting it in the
#                             background and returns at once.
#   boot-simulator.sh wait    Waits until that Simulator is fully booted, prints its UDID on
#                             stdout and logs how long the boot took since `start`.
# State lives in build/simulator/: udid, started-at (epoch seconds) and boot.log.
# Used only on the macOS CI runner (needs xcrun/simctl).
set -euo pipefail
cd "$(dirname "$0")/../.."
state=build/simulator
mode="${1:-}"
case "$mode" in
  start)
    rm -rf "$state"
    mkdir -p "$state"
    scripts/ci/pick-simulator.sh > "$state/udid"
    date +%s > "$state/started-at"
    # `bootstatus -b` boots the device if needed and returns once it is usable. If this process
    # is lost, `wait` runs the same command again, so a missed start only costs time.
    nohup xcrun simctl bootstatus "$(cat "$state/udid")" -b > "$state/boot.log" 2>&1 &
    echo "Booting Simulator $(cat "$state/udid") in the background" >&2
    ;;
  wait)
    [ -f "$state/udid" ] && [ -f "$state/started-at" ] \
      || { echo "::error::boot-simulator.sh start was not run" >&2; exit 1; }
    udid="$(cat "$state/udid")"
    xcrun simctl bootstatus "$udid" -b >> "$state/boot.log" 2>&1 \
      || { cat "$state/boot.log" >&2; echo "::error::Simulator $udid did not finish booting" >&2; exit 1; }
    echo "Simulator $udid booted $(( $(date +%s) - $(cat "$state/started-at") )) s after start" >&2
    echo "$udid"
    ;;
  *)
    echo "usage: $0 start|wait" >&2
    exit 64
    ;;
esac
