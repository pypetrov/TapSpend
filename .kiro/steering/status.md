---
inclusion: always
---

# TapSpend: current status and where to continue

Keep this file current. Update it at the end of every task and whenever an open issue is found or closed.

**Last updated:** 2026-12-22 (end of the 13.9–13.11 wave). Development continues on the Ubuntu laptop, with iOS builds and tests on GitHub Actions. The owner's 2017 Intel MacBook Air cannot run Xcode 27, so moving to it was dropped. The owner starts a new Kiro session after each wave of tasks (see `workflow.md`, "Sessions and task waves").

## State
- `tasks.md` has 89 of 163 tasks done (13.9 and 13.10 ticked). The last pushed commit is `904fb39` (task 13.11 code, **not yet ticked**).
- **CI at the end of this session:**
  - ios run 51104827264 (`904fb39`, task 13.11) was queued and not yet checked. Check it first. If it is green, tick 13.11 in `tasks.md`. If it is red, read the logs and fix.
  - ios run 51104905663 is the mutation run for 13.9/13.10 (branch `mutation/13-9`, already deleted locally and on origin; unit suite only). Read its result: it should fail in `CardTextTests`, `CardMergeModelTests`, `CategoryPickerModelTests`, `CardListModelTests` and `CardFormModelTests`. Report which mutations were caught:
    - merge message: single-name condition inverted;
    - merge targets: the source not excluded;
    - picker: `needsAmount` guard inverted;
    - payment counts: +1;
    - form: colour change not counted as a change.
- **Done:**
  - Groups 1–8, 9.1–9.4, 9.7–9.8.
  - Group 13: 13.1–13.10. 13.9 is the Cards page: payment-created cards only, Wallet names and payment counts, "Merge into…" with a count confirmation, empty state and same-name note. Debug-only `CoreDataRepository.seedCard` replaces the removed manual registration. 13.10 shows "Wallet sent: ‹text›" in the picker.
  - 13.11 (code pushed): the `unreadableAmount` picker fixture, its unit test and a UI test. Cards UI tests were rewritten in 13.9. The intent summary, guide and warning-lifecycle tests already existed.
- The ios run for 13.9 needed one rerun of the `pending` shard (known "Failed to terminate" Simulator flake).
- **Not yet seen on screen:** the populated Cards list, the card sheet and the merge screen (only the empty Cards page was reviewed, light and dark). Add them to the screenshot tour when convenient.
- **Paused:** 9.5 and 9.6 are superseded and optional. Their coverage moves into 15.10 and 19.1.

## Continue here
1. Check the two runs above, tick 13.11 if green, and report the mutation results.
2. **13.12 checkpoint**, which needs the owner:
   1. He reinstalls from the Ubuntu laptop.
   2. He recreates the automation with the new guide.
   3. A real payment must arrive with amount, merchant and card.
   4. A library-shortcut automation must trigger the empty-capture warning.
3. Then the groups in the order they appear in `tasks.md`:
   - 14: data management and reset
   - 15: tabs, Filter Row and smooth history
   - 16: spending pace
   - 17: budgets
   - 18: merchant rules
   - 19: checkpoints
   - 10: App Lock
   - 11: polish and the full UI regression
   - 12: Install Kit and cleanup
   - 20: widget, to be discussed

## On the owner's iPhone
- It runs the build from ios run 50650260125 (code through task 9.4), installed 2026-12-20. The free signing expires around 2026-12-27.
- The owner rebuilt his Wallet automation with the correct field connections on 2026-12-20.
- The current store still holds test payments and cards from before that fix. He plans to delete the app to reset its data at the next reinstall.
- **Still unverified on the device:**
  - a real payment arriving with all fields since the fix;
  - the exact amount text Wallet sends. Add those formats as parser regression tests; this is the last open part of 6.8.
  - the new parameter summary and guide.

## Open issues and follow-ups
- **Group 12 (Install Kit and Swift-only cleanup on Ubuntu)** is unchanged. It runs last, and only with the owner's explicit confirmation. Never delete anything without his confirmation.
- **Smooth scrolling (requirement 29)** is the owner's main UX complaint. Fix it in group 15 with a sectioned `List`, rows as the lazy unit and no per-day material, and verify it with Instruments.
- **Installer:** the usbmuxd preflight passes when the service is stopped but `/var/run/usbmuxd` remains. The device check still catches a missing phone. This is a low-priority nit.
- **Flaky tests:**
  - `ExpenseEditUITests.testEditingTheAmountAndSavingStoresTheChange` failed once on a slow runner ("form did not close"); no root cause was found.
  - The Simulator launch/terminate flakes still happen now and then in CI.
- **Settings:** the Automation section reloads its last-capture row only on `refreshToken`, so it doesn't update live. Address it if group 15 touches it.
- **Unmeasured:** the time `choose` waits for bounded notification calls on a real device.
