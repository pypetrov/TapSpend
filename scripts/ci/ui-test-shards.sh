#!/usr/bin/env bash
# The one place that decides which UI test classes run in which CI job (shard).
# To add a UI test class, put its name on a line below; `check` (run first in CI) fails if a
# class in TapSpendUITests is in no shard, in two shards, or a listed class does not exist.
#
# Groups are balanced by the test seconds measured in CI run 50751382129 (xcodebuild-test.log of each shard):
# settings 258 s (the shortest), onboarding 283 s, pending 394 s, light tour 334 s, dark tour 513 s. The five-launch
# SigningExpiryUITests (about 110 s) joins settings, which brings it to about 370 s. A sixth UI shard is avoided:
# unit tests and five UI shards already exceed the five concurrent macOS jobs of a free public repository (in that
# run the onboarding shard waited 7 minutes for a runner), so another job would only queue.
# EmptyCaptureWarningUITests (one launch, about 30 s) joins onboarding, the shortest group, which brings it to about 315 s.
# Each screenshot tour (about 12 app launches) is slowest and runs alone on its own Simulator.
#
# Usage:
#   ui-test-shards.sh names                  JSON array of shard names, for the workflow matrix
#   ui-test-shards.sh classes <shard>        the shard's test classes, one per line
#   ui-test-shards.sh only-testing <shard>   the shard's `-only-testing:` arguments, one per line
#   ui-test-shards.sh check <UITests-dir>    every test class in the directory is in one shard
set -euo pipefail

shard_table() {
  cat <<'TABLE'
screenshots-light  ScreenshotTourLightUITests TextHierarchyUITests
screenshots-dark   ScreenshotTourDarkUITests
settings     CardSettingsUITests DataManagementUITests AutomationGuideUITests CurrencySettingsUITests CategoryPickerUITests OverviewFilterUITests SigningExpiryUITests
onboarding   OnboardingUITests CategorySettingsUITests QuickSetSettingsUITests DiscardUndoUITests ExpenseEditUITests EmptyCaptureWarningUITests BackupUITests
scroll       ActivityScrollUITests
tabs         TabNavigationUITests FilterRowAndScrollUITests SettingsTabUITests HomeUITests ActivityUITests InsightsTabUITests ActivityChartUITests
pending      PendingInboxUITests ExpenseFormUITests PickerRecoveryUITests InsightsUITests InsightsHistoryUITests DrillDownUITests
TABLE
}

UI_TARGET="TapSpendUITests"

shard_names() { shard_table | awk '{print $1}'; }

shard_classes() { # shard
  local found
  found="$(shard_table | awk -v s="$1" '$1 == s { for (i = 2; i <= NF; i++) print $i; found = 1 } END { exit !found }')" \
    || { echo "unknown UI test shard: $1" >&2; exit 64; }
  printf '%s\n' "$found"
}

# Test classes declared directly in the UI-test target (Support/ holds helpers, not tests).
declared_classes() { # directory
  grep -h -E '^(final )?class [A-Za-z0-9_]+: (TapSpendUITestCase|XCTestCase)' "$1"/*.swift \
    | sed -E 's/^(final )?class ([A-Za-z0-9_]+):.*/\2/' | sort
}

check() { # directory
  local dir="$1" listed declared problems=0
  listed="$(shard_table | awk '{ for (i = 2; i <= NF; i++) print $i }' | sort)"
  declared="$(declared_classes "$dir")"
  [ -n "$declared" ] || { echo "::error::no UI test classes found in $dir" >&2; exit 1; }
  while IFS= read -r name; do
    [ -n "$name" ] || continue
    echo "::error::UI test class $name is in no shard; add it to scripts/ci/ui-test-shards.sh" >&2
    problems=$((problems + 1))
  done < <(comm -13 <(printf '%s\n' "$listed" | uniq) <(printf '%s\n' "$declared"))
  while IFS= read -r name; do
    [ -n "$name" ] || continue
    echo "::error::shard table lists $name, which is not a UI test class in $dir" >&2
    problems=$((problems + 1))
  done < <(comm -23 <(printf '%s\n' "$listed" | uniq) <(printf '%s\n' "$declared"))
  while IFS= read -r name; do
    echo "::error::UI test class $name is listed in more than one shard" >&2
    problems=$((problems + 1))
  done < <(printf '%s\n' "$listed" | uniq -d)
  [ "$problems" -eq 0 ] || exit 1
  echo "UI test shards cover all $(printf '%s\n' "$declared" | wc -l | tr -d ' ') test classes"
}

case "${1:-}" in
  names)
    shard_names | awk 'BEGIN { printf "[" } { printf "%s\"%s\"", (NR > 1 ? "," : ""), $1 } END { print "]" }' ;;
  classes)      shard_classes "${2:?usage: $0 classes <shard>}" ;;
  only-testing) shard_classes "${2:?usage: $0 only-testing <shard>}" | sed "s|^|-only-testing:$UI_TARGET/|" ;;
  check)        check "${2:?usage: $0 check <UITests-dir>}" ;;
  *) sed -n 2,17p "$0" >&2; exit 64 ;;
esac
