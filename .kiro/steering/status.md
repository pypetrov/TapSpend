---
inclusion: always
---

# TapSpend: current status and where to continue

Keep this file current. Update it at the end of every task and whenever an open issue is found or closed.

**Last updated:** 2026-12-22 (end of the group 14 wave). Development continues on the Ubuntu laptop, with iOS builds and tests on GitHub Actions. The owner's 2017 Intel MacBook Air cannot run Xcode 27, so moving to it was dropped. The owner starts a new Kiro session after each wave of tasks (see `workflow.md`, "Sessions and task waves").

## State
- `tasks.md` has 109 of 163 tasks done (group 14 complete; 15.1 to 15.11 done; 15.12 is the owner checkpoint). `main` is green on both workflows; last code commit is the CI Debug device build option (manual ios run 51872123793 green). Earlier runs needed reruns for known flakes (onboarding shard "Failed to terminate", `ExpenseEditUITests` "form did not close").
- **Mutation check for 15.6 to 15.8:** eight app-code mutations were all caught (search not applied, delete not calling the store, change sign, average days, recent limit, top-categories limit, swapped comparison, recent sort). No survivors; the branch is deleted.
- **Mutation check for 15.2 to 15.4:** eight ExpenseCore mutations were all caught (unnormalized search, all days counted, month period as week, oldest label, swapped comparison, limit plus one, tie order, custom range shifted one day). Two survived the first property tests (limit and tie-break), so I widened the merchant pool and added a tied-amounts test.
- **Mutation check for group 14:** all six mutations were caught (period interval end, built-in restore, notification prefix filter, RESET case gating, card payments kept, category filter reset). No survivors; the branch is deleted.
- **Done:**
  - Groups 1–8, 9.1–9.4, 9.7–9.8.
  - Group 13: 13.1–13.11 (Cards page built around payment-created cards, merge, raw amount text in the picker).
  - Group 15 so far: 15.1 four tabs (Home, Activity, Insights, Settings) with `AppTab` and `.tab(_)` routes in `AppRouter`; 15.5 the `FilterRow` (renamed from `OverviewFilterBar`; sideways scroll at large text, 44-point capsules).
  - 15.7 Activity tab (`TapSpendApp/Activity/`): native sectioned `List`, `.searchable` (always shown), swipe Change category and Delete, Pending Inbox link, shared `FilterRow` model created in `ShellView`.
  - 15.8 Insights tab (`InsightsScreen`): totals, charts and breakdowns, average per day, change from the preceding period and top merchants. Home's old Overview still uses the same views without the extras.
  - 15.6 Home tab (`TapSpendApp/Home/`): banners, This month versus Last month per currency, top 3 categories, 5 recent payments with See all, repository `recent(limit:)`. The old `OverviewView` is gone.
  - 15.9 Settings tab grouped as Spending, Automation, Data and About (with the app version). Budgets, Merchant rules and App Lock join their groups in groups 17, 18 and 10.
  - Also in group 15: 15.2 `MerchantSearch`, `PeriodResolver.preceding` and `InsightsExtras` (comparisons, top categories, top merchants, average per day) in ExpenseCore, with Properties 27 and 28. Nothing uses them in the app yet.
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
1. **15.12, the group 15 checkpoint (needs the owner).** CI is green and the smooth-scrolling test passes: dragging the 1,000-payment Activity list moved a tracked row by exactly 215 points on each of 21 steps, and the first visible day only went forward. The normal `tapspend-unsigned-ipa` is a Release build, which ignores `-demoData`, so a Debug build was added for this check: manual run **51872123793** published `tapspend-debug-unsigned-ipa` (kept 7 days; start `ios.yml` again with `debugDeviceBuild` ticked if it has expired). Owner steps:
   1. `scripts/install-on-iphone.sh --debug --run-id 51872123793 --dry-run`, then the same without `--dry-run`.
   2. The demo data is stored only when the app is launched with the argument `-demoData longHistory`, which needs a launch from a development tool. **Open question for the owner:** an iPhone installed with xtool cannot pass launch arguments from the Home Screen. If that is the case, the check on the phone has to use the real Activity list (few payments), and the long-history proof stays the CI test. Decide with the owner before ticking 15.12; do not claim the phone check happened if it did not. A possible follow-up is a Debug-only Settings switch that stores the demo data.
   3. If it can run: choose "This year" on Activity and scroll across many days at 60 and 120 Hz; then Settings > Data management to remove the demo payments.
   - UI shard `scroll` holds `ActivityScrollUITests` (the steady-drag test and an `XCTHitchMetric` measurement; the ratio is in the `tapspend-results-ui-scroll` result bundle).
   - UI test helpers to know: `openTab("Settings", in: app)`, `revealFilterMenu` (scrolls the filter row sideways either way at large text), and the Home marker is `shell.add`. Result and count labels must be awaited with `waitForLabel`. `app.scrollViews.firstMatch` must stay the page scroll view, not the filter row. The Activity `List` is lazy: UI tests cannot count all rows, they scroll to specific ones.
2. **13.12 checkpoint** is still open: the library-shortcut empty-capture warning and the exact amount text Wallet sends (owner, whenever he can).
3. Then the groups in the order they appear in `tasks.md`:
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
