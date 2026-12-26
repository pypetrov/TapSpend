# TapSpend

A personal-use iPhone expense tracker that logs Apple Pay payments through a Shortcuts Wallet automation. Everything stays on the device.

- Specification: `.kiro/specs/apple-pay-expense-tracker/` (requirements, design, tasks).
- Project knowledge for development sessions: `.kiro/steering/` (`product.md`, `workflow.md`, `engineering.md`, `status.md`).
- Development runs on Ubuntu with iOS builds and tests on GitHub Actions. `docs/MAC-SETUP.md` is for a future Apple silicon Mac.


## Installing on your iPhone (development)

With the iPhone connected over USB, unlocked and trusted, and xtool logged in (`<xtool> auth login`, typed at xtool's own prompt):

```
scripts/install-on-iphone.sh                # latest CI build (needs the GitHub CLI)
scripts/install-on-iphone.sh --ipa FILE     # local IPA with its FILE.sha256 beside it
scripts/install-on-iphone.sh --dry-run      # run every check, install nothing
scripts/install-on-iphone.sh --debug --run-id ID   # Debug build of a manual CI run (see below)
```
The Debug build is for the smooth-scrolling check: start `ios.yml` by hand with "debugDeviceBuild" ticked, then install the run's `tapspend-debug-unsigned-ipa` with `--debug --run-id ID`. Launched with `-demoData longHistory` it stores 1,000 demo payments; without that argument it behaves like the normal build. Remove the demo payments afterwards with Settings > Data management. Release builds ignore the argument.
The script never accepts an Apple ID or password as an argument. Its checks and tests: `scripts/tests/install-on-iphone.test.sh`.

xtool is identified by the SHA-256 of its file, using the allow-list `XTOOL_ALLOWLIST` in the script (`--help` prints it). The script uses the first listed file present in `install-kit/`. The preferred file is `xtool-1.26.0-x86_64.AppImage`, the official 1.26.0 release (SHA-256 `1db531d3…0f26d`, checked against the release page). It contains upstream commit b0b9e66 (PR #539), which replaces the broken built-in anisette server with https://ani.sidestore.io. The self-built `xtool-1.25.1-b0b9e66-x86_64.AppImage` stays allow-listed as a fallback. The official 1.25.1 and 1.24.0 AppImages still use the old server. An `xtool` on PATH, or a file named by `TAPSPEND_XTOOL`, is accepted only if its checksum is allow-listed. Before installing, the script runs `xtool ds anisette` once with a 30-second timeout. If the anisette server is down, it stops with `error[anisette-unavailable]` before anything reaches your Apple ID; try again later. To use another server, set `XTL_OMNISETTE_URL`.

To rebuild the fallback xtool you need Docker and about 6-7 GB of temporary space, which you clean up yourself afterwards:

```
git clone https://github.com/xtool-org/xtool.git install-kit/xtool-src
git -C install-kit/xtool-src checkout b0b9e669b12226a7c99c1fe77eb46f101444ee8d
(cd install-kit/xtool-src && docker compose run --build --rm -T xtool Linux/build.sh)
cp install-kit/xtool-src/Linux/packages/xtool-x86_64.AppImage install-kit/xtool-1.25.1-b0b9e66-x86_64.AppImage
sha256sum install-kit/xtool-1.25.1-b0b9e66-x86_64.AppImage
```

A rebuild is not byte-identical, so replace the old checksum in `XTOOL_ALLOWLIST` with the new one. Once an official xtool release includes the fix, save its AppImage as `install-kit/xtool-<version>-x86_64.AppImage`, compare its checksum with the release page, and add it as the first `XTOOL_ALLOWLIST` line.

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
