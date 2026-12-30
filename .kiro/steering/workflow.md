---
inclusion: always
---

# TapSpend: development, testing and delivery workflow

Development, testing and installing all happen on the owner's **Ubuntu 24.04 laptop** (x86_64). The app compiles only on Apple's toolchain, so every iOS build and test runs on GitHub Actions macOS runners (`ios.yml`).

The owner's 2017 Intel MacBook Air cannot run Xcode 27, so it is not used. `docs/MAC-SETUP.md` applies only if he gets an Apple silicon Mac later.

## Sessions and task waves
- The owner starts a **new Kiro session after each wave of tasks**. A new session knows only what is in the repository: these steering files, the spec and the code.
- At the end of every wave, before the owner closes the session:
  1. Update `status.md`: what was done, where to continue, open issues, and what is on the iPhone.
  2. Commit and push everything.
  3. Make sure `main` is green, or that `status.md` says exactly what is red and why.
  4. Leave no half-finished, uncommitted work.
- Never run two sessions on the repository at the same time. Their commits and pushes would collide.

## Fast track (owner decision 2026-12-30: two days left to finish)
These rules replace the per-task rhythm below until the work is finished:
- **One CI run per task group, not per task.** Build every leaf task of a group, commit each task on its own locally, then push the whole group at once. Aim for one push per group plus at most one fix push.
- **One mutation branch per group**, with all of that group's app-code mutations in one commit, dispatched alongside the group's main run. ExpenseCore mutations are checked locally with `swift test` while you write the code, as before.
- **Tick a group's tasks after its one green run** and a look at its screenshots (light default and dark AXL).
- **Check imports before pushing.** The Linux parse does not catch a missing `import ExpenseCore`; it broke the build twice. Run: `for f in $(git diff --name-only HEAD~5 -- 'TapSpendApp/*.swift' 'TapSpendTests/*.swift'); do grep -qE 'ExpenseSnapshot|CardSnapshot|CategorySnapshot|BackupDocument|QuickSetState|Money\b|CurrencyCode|ChangeDirection' "$f" && ! grep -q '^import ExpenseCore\|^@testable import ExpenseCore' "$f" && echo "MISSING import: $f"; done`
- **Known SDK and test traps from this wave:** `fileExporter(onCancellation:)` needs iOS 27's `WritableDocument`, so use the `onCompletion` form (a cancel arrives as `CocoaError.userCancelled`). A confirmation dialog's action runs after its `isPresented` binding was cleared, so pass the presented value into the action. `@Sendable` closures in `@MainActor` test suites must read `nonisolated` statics.
- **All owner iPhone checkpoints are batched into one session at the end** (see `status.md`), instead of one per group.
- Keep everything else: main green, steering current, no destructive actions without the owner.

## How to work
- Execute the spec tasks in `.kiro/specs/apple-pay-expense-tracker/tasks.md` in order, one leaf task at a time. Where to continue is in `status.md`.
- Before each task, read its text, the requirements it cites and the matching `design.md` section. Build only what the task asks. Leave clean seams for later tasks.
- Commit each leaf task on its own and push to `main`.
- Tick the task (`- [ ]` → `- [x]`) only after its CI run is green and the work is verified, including screenshots for UI work.
- Report to the owner briefly. Tell him whenever he must do something by hand: install, use the iPhone, make a payment, run sudo.
- When the owner says stop, finish the current step, stop, and report what was done and what comes next.

## Local checks on Ubuntu (before every push)
Swift 6.4.3 is installed with swiftly. Source it in each shell first:

```
. "$HOME/.local/share/swiftly/env.sh"
swift test                                  # ExpenseCore + DevEnvironmentCore: the full test suites run here
swiftc -parse <changed .swift files>        # syntax only, for app and test files
for t in scripts/tests/*.test.sh; do bash "$t" || echo "FAILED: $t"; done
scripts/ci/ui-test-shards.sh check          # every UI test class must be in exactly one shard
scripts/ci/check-text-roles.sh              # every text uses a Text_Role (requirement 37)
scripts/repo-safety-check.sh
```

- `swiftc -parse` does NOT type-check. Core Data, SwiftUI, App Intents and UIKit code compiles only in CI.
- For non-SwiftUI app logic you can type-check, and run the new unit logic, in a temporary SwiftPM package with stand-ins for Apple-only APIs (for example `String(localized:)`). Delete that package afterwards.
- Re-read every edit before pushing. Scripted search-and-replace has silently matched nothing several times and broken the build. Assert every substitution.
- Review Swift 6 isolation and Sendable by hand, because parsing cannot catch it.

## CI on GitHub Actions
- `ios.yml` runs on pushes to `main`, and only when app, test, project or CI paths change. It builds once, then runs the unit tests, five UI shards, the ExpenseCore tests on macOS and the unsigned device build. A full run takes 15–25 minutes.
- `core.yml` runs the Ubuntu container checks: the Linux build, `swift test`, the safety guard and the shell tests.
- The green `ios.yml` run on `main` produces the `tapspend-unsigned-ipa` artifact that the owner installs. Never disable it.
- CI is slow, so batch the work of a task into one push. Diagnose a failure from the logs before pushing a fix. Aim for one push per task, plus at most one fix push.
- Get the run id for your commit, check its `headSha`, and poll with a bounded loop that stops at the first failed job. Never use `gh run watch`: it once hung for 40 minutes.
  ```
  export GH_PROMPT_DISABLED=1
  timeout 20 gh run list --workflow ios.yml --limit 1 --json databaseId,headSha
  id=<run id>
  for i in $(seq 1 50); do j=$(timeout 30 gh api repos/pypetrov/TapSpend/actions/runs/$id/jobs -q '.jobs[]|"\(.status)|\(.conclusion)|\(.name)"' 2>/dev/null); s=$(timeout 20 gh run view "$id" --json status -q .status 2>/dev/null); echo "$j" | grep -q "|failure|" && break; [ "$s" = completed ] && break; sleep 30; done; date +%T; echo "$j"
  ```
- Keep every shell call under 35 minutes. If a run is not finished, poll again in a new call.
- When a job fails, read its log at once with `timeout 60 gh api repos/pypetrov/TapSpend/actions/jobs/<job id>/logs` and grep for `error:|✘|not passed|Expectation failed`. Each test job also uploads an artifact (`tapspend-results-unit`, `tapspend-results-ui-<shard>`). It holds the `.xcresult`, the log, and screenshots including `failure-*` files and UI hierarchy dumps. Download it with `timeout 240 gh run download <id> -n <artifact> -D /tmp/<dir>`.
- Look at screenshots for UI work with the image read tool. Check light mode at default size and dark mode at accessibility XL, and fix clipping before ticking.
- Rerun a failed job at most once (`gh run rerun <id> --failed`), and only for a known Simulator launch or terminate flake. Report the rerun. Never claim approval the owner did not give.
- `tasks.md`-only commits do not start `ios.yml`, because of its path filter.

## Mutation checks
For new logic, break it on purpose and confirm that the new tests fail. Never commit a mutation to `main`.
- **ExpenseCore:** mutate locally, run `swift test`, confirm the failures, then restore with `git checkout -- <files>` and check that `git diff` is clean.
- **App code:** put ONE combined mutation commit on a temporary branch. Run only the unit tests, alongside the main run. Confirm the expected failures, then delete the branch locally and on origin:
  ```
  git switch -c mutation/<task>
  git commit ...
  git push origin mutation/<task>
  gh workflow run ios.yml --ref mutation/<task> -f suite=unit
  git push origin --delete mutation/<task>
  git switch main
  git branch -D mutation/<task>
  ```
- Report which mutations were caught and which survived. If two mutations hit the same test, rerun the hidden one on its own.

## Git and privacy rules (public repository)
- Commit identity must be `pypetrov <101363335+pypetrov@users.noreply.github.com>`. It is set repo-locally on this laptop. Never change the global git config, which holds the owner's work email; that email must never appear in this repository.
- The local `.git/hooks/pre-push` blocks other emails. A versioned copy is in `scripts/git-hooks/pre-push` for new clones (`git config core.hooksPath scripts/git-hooks`).
- Stage specific paths only (`git add <path>`). Never stage `.kiro/specs/**/tasks.meta.json`, which is local task-tracker state.
- Never force-push `main`, rewrite history, run `git reset --hard`, or delete data unless the owner asks.
- Never delete or clean files, caches, Docker images or toolchains outside the repository's working files. The owner cleans disk space himself.
- Keep `scripts/repo-safety-check.sh` passing. It blocks credentials, signing material, device builds and personal data.

## Installing on the owner's iPhone (he runs it on this laptop)
```
scripts/install-on-iphone.sh             # latest green ios.yml build from main; signs and installs over USB
scripts/install-on-iphone.sh --dry-run   # every check, no install
```
- **Checks:** the bundle ID, the checksum, that exactly one unlocked and trusted iOS 26+ iPhone is connected, usbmuxd, and the xtool login. It also checks the anisette (signing helper) server once. If that server is down, it stops with `error[anisette-unavailable]` and the owner retries later; it never loops.
- **xtool:** identified by SHA-256 against `XTOOL_ALLOWLIST` in the script. The preferred build is the official release `install-kit/xtool-1.26.0-x86_64.AppImage`, which contains the anisette fix (PR #539, default `https://ani.sidestore.io`, override `XTL_OMNISETTE_URL`). The self-built `xtool-1.25.1-b0b9e66-x86_64.AppImage` is the fallback; remove it from the allow-list only after 1.26.0 has installed the app once on the iPhone.
- **Login:** the owner's xtool login is saved on this laptop and is valid until 2027-12-17. Never ask for, store or pass his Apple ID password.
- **Phone not detected:** replug the cable, unlock the phone and tap Trust. If it is still missing, the owner runs `sudo systemctl start usbmuxd`.
- **Resetting data:** until the Data management page exists (group 14), the owner deletes the app on the iPhone and reinstalls. Afterwards, check that the Wallet automation's action still shows its four blue variable tokens.
- **Read-only device checks** are possible here (`idevice_id -l`, `ideviceinfo`, `idevicesyslog`). The app logs no amounts, merchants or card names.
