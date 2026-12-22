---
inclusion: always
---

# TapSpend: current status and where to continue

Keep this file current. Update it at the end of every task and whenever an open issue is found or closed.

**Last updated:** 2026-12-22. Development continues on the Ubuntu laptop, with iOS builds and tests on GitHub Actions. The owner's 2017 Intel MacBook Air cannot run Xcode 27, so moving to it was dropped. The owner starts a new Kiro session after each wave of tasks (see `workflow.md`, "Sessions and task waves").

## State
- `tasks.md` has 87 of 163 tasks done. `main` is green on both workflows. The last code commit is `d2750db` (task 13.5), with ios run 50907742098.
- **Done:**
  - Groups 1–8: foundation, ExpenseCore, persistence, capture intent, notifications, onboarding, settings, picker, Pending Inbox and manual entry.
  - Group 9.1–9.4: Overview filters, totals, charts and history, plus live updates. Group 9.7–9.8: signing-expiry reminder.
  - Group 13 so far:
    - 13.1: the parameter summary in Shortcuts.
    - 13.2: the rewritten Automation Guide.
    - 13.3–13.4: empty-capture classification and its property test.
    - 13.5: the Home empty-capture warning.
    - 13.6–13.8: card aliases and merge, persisted with model v2 and a migration.
- **Paused:** 9.5 and 9.6 are superseded and marked optional. Their coverage moves into 15.10 and 19.1.

## Continue here
1. **13.9: Rebuild the Cards page around payment-created cards.** Nothing for it is written yet.
   - Remove manual registration and the deprecated `CardRegistry.adding` / `changingWalletName` APIs, including their app call sites and test fixtures. Seed cards through capture instead.
   - List the cards with display name, colour, Wallet names (aliases) and payment count, using one grouped count query.
   - Allow editing the display name and colour only.
   - Add "Merge into…" through `CardManaging.mergeCard(_:into:at:)`. The confirmation states the payment count, e.g. "Move 12 payments and the Wallet name "Debit Mastercard" to UBB?".
   - Reset filters that point at a removed card to All.
   - Add the empty state and the same-name note.
2. 13.10: show the raw amount text in the picker. 13.11: integration and UI tests.
3. **13.12 checkpoint**, which needs the owner:
   1. He reinstalls from the Ubuntu laptop.
   2. He recreates the automation with the new guide.
   3. A real payment must arrive with amount, merchant and card.
   4. A library-shortcut automation must trigger the empty-capture warning.
4. Then the groups in the order they appear in `tasks.md`:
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
