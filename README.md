# TapSpend

## Installing on your iPhone (development)

With the iPhone connected over USB, unlocked and trusted, and xtool 1.24.0 logged in (`xtool auth login`, typed at xtool's own prompt):

```
scripts/install-on-iphone.sh                # latest CI build (needs the GitHub CLI)
scripts/install-on-iphone.sh --ipa FILE     # local IPA with its FILE.sha256 beside it
scripts/install-on-iphone.sh --dry-run      # run every check, install nothing
```

The script never accepts an Apple ID or password as an argument. Its checks and tests: `scripts/tests/install-on-iphone.test.sh`.

## Contributing: CI and mutation checks
`.github/workflows/ios.yml` builds once (`build-for-testing`), then runs the unit tests and each UI-test shard in parallel jobs with `test-without-building`. Which UI test class runs in which shard is defined only in `scripts/ci/ui-test-shards.sh`; CI fails if a class in `TapSpendUITests` is in no shard, so add a new class to that table. Every test job uploads its own results artifact (`tapspend-results-unit`, `tapspend-results-ui-<shard>`) with the `.xcresult`, the log and exported screenshots.

Pushes to `main` run everything. To check that a test catches a bug (a mutation check), never commit the mutation to `main`. Run only the unit tests from a temporary branch instead:
```
git switch -c mutation/<task>            # commit the mutation here
git push origin mutation/<task>          # branch pushes do not start a run
gh workflow run ios.yml --ref mutation/<task> -f suite=unit
gh run list --workflow ios.yml --branch mutation/<task> --limit 1   # then wait; the run must FAIL as expected
git push origin --delete mutation/<task> && git switch main && git branch -D mutation/<task>
```
`suite=unit` builds once and runs the unit tests and ExpenseCore only (no UI shards, no device build). Poll the run with `gh run view <id> --json status,conclusion`; avoid `gh run watch`.
