---
inclusion: always
---

# TapSpend: development, testing and delivery workflow

Development and testing happen on the **Mac**. Installing on the iPhone happens on the owner's **Ubuntu laptop**. GitHub is the bridge between them. First-time Mac setup is in `docs/MAC-SETUP.md`.

## How to work
- Execute the spec tasks in `.kiro/specs/apple-pay-expense-tracker/tasks.md` in order, one leaf task at a time. Where to continue is in `status.md`.
- Before each task, read its text, the requirements it cites and the matching `design.md` section. Build only what the task asks for. Leave clean seams for later tasks.
- Commit each leaf task on its own. Push to `main` only after the local checks below pass. Tick the task (`- [ ]` → `- [x]`) once it is verified.
- When you finish a task, update `status.md`: what changed, what is next, and any new open issue.
- Report to the owner briefly. Tell him whenever he must do something by hand: install, use the iPhone, make a payment, run sudo.
- When the owner says stop, finish the current step, then stop. Report what was done and what comes next.

## Local loop on the Mac (the fast path)
Run from the repository root. The scripts are the ones CI uses.

```
xcodegen generate --spec project.yml          # after any change to project.yml or after adding/removing files
swift test                                    # ExpenseCore + DevEnvironmentCore (seconds)
UDID="$(scripts/ci/pick-simulator.sh)"        # a regular iPhone simulator on the newest iOS runtime
xcodebuild test -project TapSpend.xcodeproj -scheme TapSpend \
  -destination "id=$UDID" -only-testing:TapSpendTests    # unit + integration tests (about a minute)
xcodebuild test -project TapSpend.xcodeproj -scheme TapSpend \
  -destination "id=$UDID" -only-testing:TapSpendUITests/<Class>   # one UI test class
scripts/ci/ui-test-shards.sh check            # every UI test class must be in exactly one shard
for t in scripts/tests/*.test.sh; do bash "$t" || echo "FAILED: $t"; done
scripts/repo-safety-check.sh
```

- To debug a single test, run it with `-only-testing:Target/Class/testName`. To see it live, open `TapSpend.xcodeproj` in Xcode.
- Check UI work visually. Run the screenshot tours (`ScreenshotTourLightUITests` and `ScreenshotTourDarkUITests`), or take a Simulator screenshot (`xcrun simctl io booted screenshot file.png`). Look at the images, in light mode at default size and in dark mode at accessibility XL.
- Use Instruments for performance work. The smooth-scrolling requirement (29) should be checked with Instruments' SwiftUI or Animation Hitches template on the owner's iPhone or on the Simulator.

## Before every push to main
1. `swift test` passes.
2. The unit tests pass on the Simulator.
3. The UI test classes you touched pass, plus `ui-test-shards.sh check`.
4. The shell tests pass if you changed scripts, and `repo-safety-check.sh` passes.
5. You have re-read the diff. Scripted search-and-replace edits have silently matched nothing before.

## GitHub Actions: keep it on, don't wait for it
- `ios.yml` runs on pushes to `main`, and only when app, test, project or CI paths change. It builds once, then runs the unit tests, five UI shards, the ExpenseCore tests and the unsigned device build. A full run takes 15–25 minutes.
- `core.yml` runs the Ubuntu container checks: the Linux build, `swift test`, the safety guard and the shell tests.
- Do not disable `ios.yml`. Its green run on `main` produces the `tapspend-unsigned-ipa` artifact the owner installs from. The installer picks the latest successful run on `main`.
- Do not block on CI. Local checks are the gate. Push, then carry on with the next task, and check the run later:
  `gh run list --workflow ios.yml --limit 1 --json databaseId,status,conclusion,headSha`
- If a run fails, fix it before starting new work. Read the failing job's log first: `gh api repos/pypetrov/TapSpend/actions/jobs/<id>/logs`. Each test job also uploads an artifact (`tapspend-results-unit`, `tapspend-results-ui-<shard>`) with the `.xcresult`, the log and screenshots, including `failure-*` files.
- Never use `gh run watch`; it has hung for 40 minutes. Poll with a bounded loop instead, with a `timeout` on each `gh` call.
- Rerun a failed job at most once, and only for a known Simulator flake. Report the rerun. Never claim approval the owner did not give.
- `tasks.md`-only commits do not start `ios.yml`, because of the path filter. If a commit should not run CI at all, add `[skip ci]` to its message.

## Mutation checks
For every new piece of logic, break it on purpose and confirm the new tests fail. On the Mac this is local:
1. Make the mutations.
2. Run the affected tests and confirm each one fails.
3. Restore with `git checkout -- <files>`.
4. Confirm `git diff` is clean.

Never push a mutation to `main`. The CI path in the README (a `mutation/<task>` branch with `gh workflow run ios.yml -f suite=unit`) is only for when local runs are not possible. Report which mutations each test caught and which survived.

## Git and privacy rules (public repository)
- Commit identity must be `pypetrov <101363335+pypetrov@users.noreply.github.com>`, set **repo-locally**. Never change the global git config. It holds the owner's work email, which must never appear in this repository.
- Turn on the versioned hook once per clone: `git config core.hooksPath scripts/git-hooks`. It refuses to push commits whose email is not the no-reply address.
- Stage specific paths (`git add <path>`). Never stage `.kiro/specs/**/tasks.meta.json`, which is local task-tracker state.
- Never force-push `main`, rewrite history, run `git reset --hard` or delete data unless the owner asks for it.
- Never delete or clean files, caches, Docker images or toolchains outside the repository's working files. The owner cleans disk space himself.
- `scripts/repo-safety-check.sh` blocks credentials, signing material, device builds and personal data. Keep it passing.

## Installing on the owner's iPhone (Ubuntu laptop, owner runs it)
```
cd ~/payments-app && git pull            # only needed when the installer itself changed
scripts/install-on-iphone.sh             # downloads the latest green ios.yml build from main, signs, installs over USB
scripts/install-on-iphone.sh --dry-run   # all checks, no install
```

How the installer works:
- It checks the bundle ID, the checksum, that exactly one unlocked and trusted iOS 26+ iPhone is connected, usbmuxd, and the xtool login.
- It checks the anisette (signing helper) server once. If the server is down, it stops with `error[anisette-unavailable]` and the owner retries later. It never loops.
- xtool is identified by SHA-256 against `XTOOL_ALLOWLIST` in the script. The preferred build is `install-kit/xtool-1.25.1-b0b9e66-x86_64.AppImage`. It was built from the official xtool commit `b0b9e66` (PR #539, anisette default `https://ani.sidestore.io`, override `XTL_OMNISETTE_URL`), because the released 1.24.0 and 1.25.1 have a broken built-in server.
- When an official xtool release contains that fix, add its checksum as the first allow-list line. The README has the details.
- The owner's xtool login is saved on the laptop and valid until 2027-12-17. Never ask for, store or pass his Apple ID password.
- To reset the app's data before the Data management page exists (group 14): delete the app on the iPhone, then reinstall. After reinstalling, check that the Wallet automation's action still shows its four blue variable tokens.
