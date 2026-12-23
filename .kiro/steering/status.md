---
inclusion: always
---

# TapSpend: current status and where to continue

Keep this file current. Update it at the end of every task and whenever an open issue is found or closed.

**Last updated:** 2026-12-22 (end of the group 14 wave). Development continues on the Ubuntu laptop, with iOS builds and tests on GitHub Actions. The owner's 2017 Intel MacBook Air cannot run Xcode 27, so moving to it was dropped. The owner starts a new Kiro session after each wave of tasks (see `workflow.md`, "Sessions and task waves").

## State
- `tasks.md` has 98 of 163 tasks done (group 14 complete: 14.1 to 14.7). `main` is green on both workflows; last code commit `f1d2b37` (ios run 51294653411, green after one rerun of the `settings` shard for a "Timed out while evaluating UI query" flake).
- **Mutation check for group 14:** all six mutations were caught (period interval end, built-in restore, notification prefix filter, RESET case gating, card payments kept, category filter reset). No survivors; the branch is deleted.
- **Done:**
  - Groups 1–8, 9.1–9.4, 9.7–9.8.
  - Group 13: 13.1–13.11 (Cards page built around payment-created cards, merge, raw amount text in the picker).
  - Group 14:
    - `DataManaging` commands on `CoreDataRepository` (`+DataManagement.swift`) and `DestructiveActionCoordinator` (notifications, then badge). Reset keeps preferences.
    - Data management page under Settings (`TapSpendApp/DataManagement/`): multi-select deletion, deletion by period with the count shown first, the Cards link, and Reset gated by typing `RESET`.
    - "Delete card" on the card sheet.
    - The filter model resets a selected card or category that no longer exists.
    - Property 26 test, coordinator tests and UI tests.
- **Reset and later groups:** budgets and merchant rules do not exist yet. When groups 17 and 18 add them, extend `resetAllData` (and `DestructiveReceipt.removedBudgetIDs`) to delete them. Budget notifications must use the identifier prefix `NotificationClient.budgetIdentifierPrefix` (`budget.`).
- **Not yet seen on screen:** the populated Cards list, the card sheet with "Delete card", the merge screen and the Data management pages (only UI assertions ran). Add them to the screenshot tour when convenient.
- **Paused:** 9.5 and 9.6 are superseded and optional. Their coverage moves into 15.10 and 19.1.
- **13.12 is still open** (needs the owner on the iPhone), see below.

## Continue here
1. **13.12 checkpoint**, which needs the owner:
   1. He reinstalls from the Ubuntu laptop (`scripts/install-on-iphone.sh`).
   2. He recreates the automation with the new guide.
   3. A real payment must arrive with amount, merchant and card.
   4. A library-shortcut automation must trigger the empty-capture warning.
   **Progress (owner, 2026-12-23):** on the older installed build, the recreated automation delivers card, merchant and amount. Still open: the new build on the phone, the library-shortcut empty-capture warning, and the exact amount text Wallet sends (for parser regression tests, 6.8).
   The new build also has Settings > Data > Data management, which can clear the old test data (it replaces deleting the app).
2. Then the groups in the order they appear in `tasks.md`:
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
- It runs the build from ios run 51294653411 (code through group 14), installed 2026-12-23 with the official xtool 1.26.0, which worked end to end. The free signing expires around 2026-12-30.
- The self-built `1.25.1+b0b9e66` entry in `XTOOL_ALLOWLIST` is now only a fallback. Removing it, and the `install-kit/xtool-src` build folder, needs the owner's confirmation (group 12).
- The owner rebuilt his Wallet automation with the correct field connections and confirmed that card, merchant and amount arrive (older build, 2026-12-23). He checked Data management (deleted payments and a card) on the new build.
- **Still unverified on the device:**
  - the library-shortcut automation triggering the empty-capture warning (the last part of 13.12);
  - the exact amount text Wallet sends. Add those formats as parser regression tests; this is the last open part of 6.8.

## Open issues and follow-ups
- **Group 12 (Install Kit and Swift-only cleanup on Ubuntu)** is unchanged. It runs last, and only with the owner's explicit confirmation. Never delete anything without his confirmation.
- **Smooth scrolling (requirement 29)** is the owner's main UX complaint. Fix it in group 15 with a sectioned `List`, rows as the lazy unit and no per-day material, and verify it with Instruments.
- **Installer:** the usbmuxd preflight passes when the service is stopped but `/var/run/usbmuxd` remains. The device check still catches a missing phone. This is a low-priority nit.
- **Flaky tests:**
  - `ExpenseEditUITests.testEditingTheAmountAndSavingStoresTheChange` failed once on a slow runner ("form did not close"); no root cause was found.
  - The Simulator launch/terminate flakes still happen now and then in CI.
- **Settings:** the Automation section reloads its last-capture row only on `refreshToken`, so it doesn't update live. Address it if group 15 touches it.
- **Unmeasured:** the time `choose` waits for bounded notification calls on a real device.
