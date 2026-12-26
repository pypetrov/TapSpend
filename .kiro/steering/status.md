---
inclusion: always
---

# TapSpend: current status and where to continue

Keep this file current. Update it at the end of every task and whenever an open issue is found or closed.

**Last updated:** 2026-12-26 (group 15 ticked; 21.1 to 21.3 done; 21.4 stopped at its gesture check, waiting for the owner). Development continues on the Ubuntu laptop, with iOS builds and tests on GitHub Actions. The owner starts a new Kiro session after each wave of tasks (see `workflow.md`, "Sessions and task waves").

## State
- `tasks.md`: groups 1–8, 13.1–13.11, 14 and 15 are done (the owner confirmed 15.12: 1,000 demo payments, Activity under "This year" scrolled smoothly). 21.1 to 21.3 are done.
- **`main` is RED in `ios.yml` run 51990241306 (commit d616455), on purpose, until the owner decides 21.4:**
  - `UI tests (tabs)`: `ActivityChartUITests.testTapHoldAndDragAndSwipeShareTheChartInsideTheList` fails at the hold-and-drag step. This test is the gesture check that 21.4 requires. A tap selects a bar and the chip is right ("Sat, Dec 26 · 6 expenses · €70.00 · $25.00"). A swipe scrolls the chart. But a 0.6 s press followed by a drag scrolls the chart (from 12–22 to 7–17) instead of selecting a range. Two tries failed: `LongPressGesture.sequenced(before: DragGesture)` inside `.chartGesture`, and the same with `.chartScrollableAxes` switched off once the hold is recognized. The chart's scroll view takes the pan before SwiftUI's long press finishes.
  - `UI tests (onboarding)`: `ExpenseEditUITests.testDeletingAsksThenRemovesTheExpense` failed with the known "does not have a process ID" Simulator flake. It was not rerun.
  - Unit tests, ExpenseCore, the scroll shard, both screenshot shards and `core.yml` are green.
- **What 21.4 already contains (commit 9f4c7c1 plus d616455, not ticked):**
  - `ActivityModel`: `chart`, `chartCurrencies`, `chartSelection`, `selectionChip`, `select(_:)`, `plot(_:)`. A new Filter_State clears the selection, and the search applies within it.
  - `ActivityChartRow`: the chart as the list's first row, the currency menu, and a chip line with a reserved height.
  - `BucketChartView`: optional `onSelect` and VoiceOver actions (Show payments, Extend selection to next, Clear selection).
  - `PlottedCurrency` in ExpenseCore, `InsightsPresenter.chip`, unit tests and the UI test.
  - Only the hold-and-drag range gesture is missing.
- **Mutation checks:**
  - 21.2 and 21.3 in ExpenseCore: all four mutations were caught (next-bucket end, period-start clamp, closed interval, end one minute early). The fourth survived the property test at first, so I added a boundary test.
  - 21.4 app code: not done yet.
- **CI flake fix:** `DiscardUndoUITests` now passes `-tapspend.uiTest.undoSeconds 120` (Debug only), because the real 5-second Undo window ran out between two steps on a slow runner.
- **Earlier mutation checks:** groups 14 and 15 were all caught (see git history of this file).
- **Reset and later groups:** budgets and merchant rules do not exist yet. When groups 17 and 18 add them, extend `resetAllData` (and `DestructiveReceipt.removedBudgetIDs`) to delete them. Budget notifications must use the identifier prefix `NotificationClient.budgetIdentifierPrefix` (`budget.`).
- **Not yet seen on screen:** the populated Cards list, the card sheet with "Delete card", the merge screen and the Data management pages.
- **Paused:** 9.5 and 9.6 are superseded and optional.

## Continue here
1. **21.4 waits for the owner's decision on the range gesture** (options in the last session report):
   - (A) tap the first bar, then tap the last bar to extend the selection;
   - (B) one more experiment with a UIKit long-press recognizer (`UIGestureRecognizerRepresentable`) that runs alongside the chart's scrolling;
   - (C) range handles under the chart.
   
   After the decision, change only the gesture part of `BucketChartView` and the drag step of `ActivityChartUITests`. Get `main` green, check the light default and dark accessibility XL screenshots, mutation-check the app code, tick 21.4, then continue with 21.5 to 21.8.
2. **Then group 16** (Spending pace on Insights), 22, 23, 17, 18, 19, 10, 11, 12; 24 and 20 are to be discussed.
3. **13.12 checkpoint** is still open: the library-shortcut empty-capture warning and the exact amount text Wallet sends (owner, whenever he can).
4. **Useful knowledge for the next tasks:**
   - **Charts:** `BucketChartView` (in `TapSpendApp/Overview/`) labels every bar with `AxisMarks(.stride)`, scrolls when fewer bars fit than exist (28/40 pt scaled minimum width), and starts at `InsightsChart.focusIndex(now:)`. `ChartSelection` and `PlottedCurrency` are in ExpenseCore. The chart buckets come from `InsightsAggregator`.
   - **Shared Filter_State:** `OverviewFilterModel` is created in `ShellView`. Activity and Insights receive the same instance.
   - **Notifications:** `NotificationClient`, `NotificationCentering` and `FakeNotificationCenter` are the seams for 22. Every system call is bounded with `answer(within:)`.
   - **Backup and restore:** `CoreDataRepository+DataManagement.swift` (`resetAllData`, `deleteExpenses`) and `DestructiveActionCoordinator` are the base for 23. `CoreDataRepository.insertAll` exists in Debug only.
   - **Demo data:** `-demoData longHistory` or Settings > Developer (Debug builds only). The CI option `debugDeviceBuild` and `scripts/install-on-iphone.sh --debug --run-id ID` produce and install a Debug device build.
   - **UI test helpers:**
     - `openTab`, and `revealFilterMenu`, which scrolls the filter row either way.
     - Await result and count labels with `waitForLabel`.
     - The Activity `List` is lazy, so scroll to specific rows instead of counting them.
     - The shards are `tabs` (tab, Home, Activity, Activity chart, Insights, Settings and Filter Row tests) and `scroll` (`ActivityScrollUITests`).
     - Chart bars are not tappable accessibility elements: `ActivityChartUITests.barPoint` touches the plot (`activity.chart.plot`) at a bar's x position.

## On the owner's iPhone
- It runs the **Debug** build from manual ios run 51876195927 (code through 15.11, plus Settings > Developer with the demo data button), installed 2026-12-26 with the official xtool 1.26.0. The free signing expires around 2027-01-02. The owner stored the 1,000 demo payments for 15.12; remind him to remove them (Settings > Data management) and reinstall the Release build.
- An earlier attempt the same day failed at Provisioning with Apple's "no current iOS devices on this team" error. That points to Apple's device registration: 15.11's change to the build did not cause it, and the next attempt worked.
- The self-built `1.25.1+b0b9e66` entry in `XTOOL_ALLOWLIST` is now only a fallback. Removing it, and the `install-kit/xtool-src` build folder, needs the owner's confirmation (group 12).
- The owner rebuilt his Wallet automation with the correct field connections and confirmed that card, merchant and amount arrive (older build, 2026-12-23). He checked Data management (deleted payments and a card) on the new build.
- **Still unverified on the device:**
  - the library-shortcut automation triggering the empty-capture warning (the last part of 13.12);
  - the exact amount text Wallet sends. Add those formats as parser regression tests; this is the last open part of 6.8.

## Open issues and follow-ups
- **Group 12 (Install Kit and Swift-only cleanup on Ubuntu)** is unchanged. It runs last, and only with the owner's explicit confirmation. Never delete anything without his confirmation.
- **Smooth scrolling (requirement 29)** was confirmed on the iPhone (15.12). Keep the Activity chart row a fixed height so it does not undo this.
- **Installer:** the usbmuxd preflight passes when the service is stopped but `/var/run/usbmuxd` remains. The device check still catches a missing phone. This is a low-priority nit.
- **Flaky tests:**
  - `ExpenseEditUITests.testEditingTheAmountAndSavingStoresTheChange` failed once on a slow runner ("form did not close"); no root cause was found.
  - The Simulator launch/terminate flakes still happen now and then in CI.
- **Settings:** the Automation section reloads its last-capture row only on `refreshToken`, so it doesn't update live. Address it if group 15 touches it.
- **Unmeasured:** the time `choose` waits for bounded notification calls on a real device.
