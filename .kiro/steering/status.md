---
inclusion: always
---

# TapSpend: current status and where to continue

Keep this file current. Update it at the end of every task and whenever an open issue is found or closed.

**Last updated:** 2026-12-26 (group 15 done except its checkpoint; spec amended with Requirements 33 to 36). Development continues on the Ubuntu laptop, with iOS builds and tests on GitHub Actions. The owner's 2017 Intel MacBook Air cannot run Xcode 27, so moving to it was dropped. The owner starts a new Kiro session after each wave of tasks (see `workflow.md`, "Sessions and task waves").

## State
- `tasks.md` has 109 of 163 tasks done (group 14 complete; 15.1 to 15.11 done; 15.12 is the owner checkpoint). `main` is green on both workflows; last code commit is the Debug-only demo data button (manual ios run 51876195927 green). Earlier runs needed reruns for known flakes (onboarding shard "Failed to terminate", `ExpenseEditUITests` "form did not close").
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
1. **15.12 checkpoint.** On 2026-12-26 the owner installed the Debug build from manual ios run 51876195927 (with the official xtool 1.26.0) and said "everything looks perfect". Before ticking 15.12, confirm with him that this included scrolling Activity under "This year" with the 1,000 demo payments (Settings > Developer). Remind him to remove the demo payments (Settings > Data management; Reset all data also removes his real payments) and to reinstall the normal Release build with `scripts/install-on-iphone.sh`.
2. **Spec amendment 2026-12-26 (Requirements 33 to 36, amended 14.8, 27.16 and 32).** It came from the owner's feedback. Read the amendment sections at the top of `requirements.md` and `design.md` first. The new order of work is the order of the groups in `tasks.md`:
   - **21: interactive charts and drill-down.**
     - **21.1** first: label every day on every chart. The owner saw "23, gap, 25" and wants 23, 24, 25. When the labels don't fit, the chart scrolls sideways instead of skipping labels.
     - **21.4** must first prove on the Simulator that tap (one bar), hold-and-drag (range) and swipe (scroll) can share a chart inside the `List`. If they can't, stop and propose an alternative to the owner before building on it.
   - **16, reworked:** Spending pace is a section of each Insights currency section with a cumulative chart. There is no separate page. For a current period it replaces the whole-period comparison, so no figure is shown twice.
   - **22: category buttons on the fallback notification.** Up to 3 category actions plus Choose, handled in the background.
   - **23: backup file, restore and CSV export** in Data management.
   - **Then:** 17 budgets (extends the backup format), 18 merchant rules (extends it again), 19 checkpoints, 10 App Lock (adds `.authenticationRequired` to the category actions), 11 polish, 12 Install Kit and cleanup.
   - **Pauses, to be discussed:** 24 recurring payments and 20 widget.
3. **13.12 checkpoint** is still open: the library-shortcut empty-capture warning and the exact amount text Wallet sends (owner, whenever he can).
4. **Useful knowledge for the next tasks:**
   - **Charts:** `InsightsChartView` becomes `BucketChartView` (21.1). The chart buckets come from `InsightsAggregator`.
   - **Shared Filter_State:** `OverviewFilterModel` is created in `ShellView`. Activity and Insights receive the same instance.
   - **Notifications:** `NotificationClient`, `NotificationCentering` and `FakeNotificationCenter` are the seams for 22. Every system call is bounded with `answer(within:)`.
   - **Backup and restore:** `CoreDataRepository+DataManagement.swift` (`resetAllData`, `deleteExpenses`) and `DestructiveActionCoordinator` are the base for 23. `CoreDataRepository.insertAll` exists in Debug only.
   - **Demo data:** `-demoData longHistory` or Settings > Developer (Debug builds only). The CI option `debugDeviceBuild` and `scripts/install-on-iphone.sh --debug --run-id ID` produce and install a Debug device build.
   - **UI test helpers:**
     - `openTab`, and `revealFilterMenu`, which scrolls the filter row either way.
     - Await result and count labels with `waitForLabel`.
     - The Activity `List` is lazy, so scroll to specific rows instead of counting them.
     - The shards are `tabs` (tab, Home, Activity, Insights, Settings and Filter Row tests) and `scroll` (`ActivityScrollUITests`).

## On the owner's iPhone
- It runs the **Debug** build from manual ios run 51876195927 (code through 15.11, plus Settings > Developer with the demo data button), installed 2026-12-26 with the official xtool 1.26.0. The free signing expires around 2027-01-02. The 1,000 demo payments may still be on it.
- An earlier attempt the same day failed at Provisioning with Apple's "no current iOS devices on this team" error. That points to Apple's device registration: 15.11's change to the build did not cause it, and the next attempt worked.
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
