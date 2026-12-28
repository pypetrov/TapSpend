---
inclusion: always
---

# TapSpend: current status and where to continue

Keep this file current. Update it at the end of every task and whenever an open issue is found or closed.

**Last updated:** 2026-12-29 (groups 16 and 22.1–22.4 done; 21.8 and 22.5 wait for the owner's iPhone check). Development continues on the Ubuntu laptop, with iOS builds and tests on GitHub Actions. The owner starts a new Kiro session after each wave of tasks (see `workflow.md`, "Sessions and task waves").

## State
- `tasks.md`: 128 tasks done, 60 open. Groups 1–8, 13.1–13.11, 14, 15, 16, 21.1–21.7 and 22.1–22.4 are done. 21.8 and 22.5 need the owner's iPhone.
- **`main` is green:** `ios.yml` run 52189371580 (commit 5e9ee9a) passed every job on the first attempt. Its `tapspend-unsigned-ipa` holds groups 21, 16 and 22 and is the build to install for 21.8 and 22.5.
- **Group 22 as built (notification category buttons, requirement 35):**
  - ExpenseCore `Policies/CategoryActionPlanner.swift`: `actions(for:suggestion:quickSet:activeCategoryIDs:)` (suggestion first, then the card's quick set, active only, no repeats, at most 3; none for an amountless or possibly duplicate payment), `outcome(for:categoryID:activeCategoryIDs:)` (`.assign`, `.repost`, `.ignore`) and `NotificationActionID` (`pending.actions.<uuids>`, `assign.<uuid>`, `choose`). Property 31 is `CategoryActionPropertyTests`.
  - `NotificationCentering` gained `registeredCategories()`, `setCategories(_:)` and `categoryIdentifiersInUse()`, all bounded. `LocalNotificationRequest.categoryIdentifier` and `NotificationActionCategory` describe categories without UserNotifications types.
  - `NotificationClient.actionSource` (`StoreNotificationActionSource`, the picker's rules) builds the buttons at every post. Registration keeps at most 24 categories: the new one, then those in use. The system returns categories unordered, so the design now says "in use" instead of "most recent".
  - The capture intent posts through `SessionFallbackNotifier`, which uses the open store's client (the intent's coordinator is built before the store opens).
  - `NotificationDelegate` routes with `NotificationResponseRouting.action`: `assign.<uuid>` runs `NotificationActionHandler` in the background (bounded at 20 s), while `choose` and a tap open the picker. The handler opens the store through `AppSession.notificationActionHandler()` and assigns through the notifying repository. It reposts when the category became inactive and ignores filed or deleted payments.
  - **For group 10 (App Lock):** the assign actions must get `.authenticationRequired`. Add a flag to `NotificationActionCategory.Action` and map it in `SystemNotificationCenter.setCategories`.
  - Mutation checks: six ExpenseCore and seven app-code mutations, all caught. The suggestion mutation was rerun on its own because it shared a test with another. All branches are deleted.
- **Group 16 as built (Spending pace, requirement 32):**
  - ExpenseCore: `Insights/SpendingPace.swift` (`SpendingPaceCalculator.pace`, `.cumulative`, `.dayStarts`), `Money/DecimalRounding.swift`, and `ExpensePeriod.isCurrent` (Today, This week, This month, This year; a custom range is never current). Properties 25 and 30 are in `SpendingPacePropertyTests`.
  - Rounding: the projection is shown rounded `.plain`; the remaining allowance per day is rounded `.down`. The projection change line is computed from the shown projection, so the figures on screen add up.
  - App: `InsightsPresenter+Pace.swift` builds `InsightsPaceText` and `PaceChart`; `SpendingPaceView.swift` shows the figures and the cumulative chart (current solid, previous dashed, projection dotted). `InsightsModel.reload(..., isCurrentPeriod:)` adds the pace only for a current period, and `InsightsSectionView` then hides the 27.16 change line (`showsChange`). `InsightsScreen` keys its load on `LoadKey(query, isCurrentPeriod)`.
  - Pace chart: one slot per day (x domain `0.5...periodDays+0.5`), axis marks on slot boundaries with `AxisValueLabel(centered: true)` like the bar charts, so the edge labels are whole. Day labels up to 31 days, month labels for a year. It starts scrolled to today. A tap shows that day's readout under the chart, and tapping the same day again clears it.
  - **Budget remaining per day is not shown yet.** The calculator supports a limit; task 17.7 passes the budget's limit in (it is `nil` now).
  - Mutation checks: seven ExpenseCore mutations were all caught. Five app-code mutations: four were caught at first; "change from the exact projection" survived, so I added `theProjectionChangeUsesTheShownProjection` (2.525 → €2.53 versus half-even €2.52), and that mutation is now caught. All mutation branches are deleted.
- **Group 21 as built:**
  - `BucketChartView` (`TapSpendApp/Overview/`) labels every day or month. It scrolls sideways when the bars don't fit (28/40 pt scaled minimum width) and starts at `InsightsChart.focusIndex(now:)`.
  - **Taps only (owner decision 2026-12-26):** tap a bar to select it, tap a second bar to select the range between them, and tap a selected bar to clear. The rule is `ChartSelection.afterTap`. Hold-and-drag was dropped because on the Simulator it scrolled the chart instead of selecting. Requirements 33.6 and 33.8, the design gesture bullet, task 21.4 and `product.md` record this.
  - **Activity:** `ActivityChartRow` is the list's first row, with the currency menu (`PlottedCurrency`) and a Selection_Chip line of reserved height. `ActivityModel` owns `chartSelection`, `select`, `plot` and `focus`. A filter change clears the selection, and the search applies within it.
  - **Insights:** `CategoryDonutView` hit-tests taps itself with `donutValue(at:in:total:)`, because Swift Charts' angle selection ignores quick taps inside a scroll view. Show payments opens the category's payments.
  - **Drill-down:** `AppRoute.activity(ActivityFocus)` (`App/ActivityFocus.swift`), with `FilterChoice` keep/all/only. `AppRouter.activityFocus` and `activityFocusCount` carry the focus. `ActivityScreen.applyFocus` runs from a `.task` on the `NavigationStack`, not on its root page, which is hidden under a pushed page. The stack uses a `path: [ActivityPage]`, because setting an `isPresented` flag to false did not pop the Pending Inbox.
  - Insights rows, sectors and bars, and Home's summary and top categories, all drill down. The Unknown card offers nothing.
- **Mutation checks for group 21:**
  - ExpenseCore: eight mutations, all caught (ChartSelection interval end, period-start clamp, closed interval, end one minute early, `afterTap` clear and extend rules, PlottedCurrency default and tie-break). One survived at first, so I added a boundary test.
  - App code: seven mutations, all caught (search ignores the selection, chip counts every payment, filter change keeps the selection, keep clears a filter, Home keeps the period, pending focus selection dropped, donut direction).
  - "Filter change keeps the selection" survived the first check, because its test's new filter matched no payments. The test now uses a period that still holds them. All mutation branches are deleted.
- **CI flake fix:** `DiscardUndoUITests` passes `-tapspend.uiTest.undoSeconds 120` (Debug only), because the real 5-second Undo window ran out on a slow runner.
- **Reset and later groups:** budgets and merchant rules do not exist yet. When groups 17 and 18 add them, extend `resetAllData` (and `DestructiveReceipt.removedBudgetIDs`) to delete them. Budget notifications must use the identifier prefix `NotificationClient.budgetIdentifierPrefix` (`budget.`).
- **Not yet seen on screen:** the populated Cards list, the card sheet with "Delete card", the merge screen and the Data management pages.
- **Paused:** 9.5 and 9.6 are superseded and optional.

## Continue here
1. **21.8 checkpoint (owner, iPhone).** Install the build from run 52025152221 (`scripts/install-on-iphone.sh`). Then check:
   - Select one bar and a range (tap, then tap) with a finger.
   - Scroll the chart sideways and the list up and down.
   - Tap a donut sector and use Show payments.
   - Drill down from Home (summary, top category) and from Insights (bar, category, card, merchant, Uncategorized).
   
   - Spending pace (group 16): on Insights with This month, check the Spending pace figures, tap a day on the cumulative chart (and tap it again to clear), and confirm there is no separate "change from the previous period" line. With Last month the pace section is gone and the change line is back.
   
   - Notification buttons (22.5): with TapSpend in the background or the phone locked, make a real Apple Pay payment. When the notification appears, long-press it (or swipe left and tap View) and tap a category button. The payment must be filed without the app opening, the notification must go away and the badge must drop. Choose must open the picker.
   
   Tick 21.8 and group 21, and 22.5 and group 22, when he confirms. Install the build from run 52189371580 (`scripts/install-on-iphone.sh`).
   - If the buttons don't run in the background on the device (for example the payment isn't filed), read `idevicesyslog` for `store save failed` and check that `AppSession.start()` opens the store when a button launches the app.
2. **Next wave: group 23** (backup file, restore and CSV export in Data management). Start with the `BackupDocument` format in ExpenseCore (design "Backup, restore and CSV export").
3. **Then** 17 (17.7 adds the budget limit to the pace section), 18, 19, 10 (with `.authenticationRequired` on the notification buttons), 11, 12; 24 and 20 are to be discussed.
4. **13.12 checkpoint** is still open: the library-shortcut empty-capture warning and the exact amount text Wallet sends (owner, whenever he can).
5. **Useful knowledge for the next tasks:**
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
     - Chart bars are not tappable accessibility elements: `ActivityChartUITests.barPoint` touches the plot (`activity.chart.plot`) at a bar's x position; the donut is tapped near the top of its ring (`InsightsHistoryUITests`).
     - `DrillDownUITests` (pending shard) walks every drill-down source in one launch.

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
  - Run 52142060630: `AutomationGuideUITests.testSettingsGuideHasTheSameInstructionsAsOnboarding` failed with "Timed out while evaluating UI query"; the spindump showed the app idle (0.017 s CPU), so the Simulator's accessibility service stalled.
  - Run 52174786560 attempt 1: `ActivityScrollUITests` step 20 moved a row 166 pt for a 225 pt drag (tolerance 25%), and `ActivityUITests.testTheListIsGroupedByDay...` failed (its details were overwritten by the rerun). The app code was the same as in the green run before it. Both passed on the rerun. If the scroll test fails again, look at it as a real problem, not a flake.
- **Settings:** the Automation section reloads its last-capture row only on `refreshToken`, so it doesn't update live. Address it if group 15 touches it.
- **Unmeasured:** the time `choose` waits for bounded notification calls on a real device.
