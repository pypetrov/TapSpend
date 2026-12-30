---
inclusion: always
---

# TapSpend: current status and where to continue

Keep this file current. Update it at the end of every task and whenever an open issue is found or closed.

**Last updated:** 2026-12-30 (group 23, backups, built: 23.1 to 23.6 done; fast-track plan for the last two days below). Development continues on the Ubuntu laptop, with iOS builds and tests on GitHub Actions. The owner starts a new Kiro session after each wave of tasks (see `workflow.md`, "Sessions and task waves").

## State
- `tasks.md`: 145 tasks done, 52 open. Groups 1–8, 13.1–13.11, 14, 15, 16, 21, 22, 23.1–23.6 and 25.1–25.7 are done. 23.7 and 25.8 wait for the owner's iPhone.
- **Group 23 as built (backups, Requirement 36):**
  - ExpenseCore `Backup/`: `BackupDocument`, `BackupIssue` (adds `cardWithoutAlias` to the design's list), `BackupCodec` (private format-v1 records, sorted keys, canonical amount text, validation before anything is returned) and `CSVExporter` (RFC 4180, CRLF, formula apostrophe, ISO 8601 with `+02:00`).
  - **Dates are written as `timeIntervalSinceReferenceDate` JSON numbers**, not ISO text: ISO with milliseconds lost up to 1 ms on about 65 % of dates. Design and 36.3 are amended.
  - Properties 32 and 33 (`BackupPropertyTests`, `CSVExportPropertyTests`, generators in `BackupGenerators.swift`); 10 ExpenseCore mutations, all caught.
  - Repository `snapshotAll(at:appVersion:)` and `restore(_:at:)` (one transaction; order kept by giving restored categories, cards and aliases increasing `createdAt`), coordinator `restore` with the reset side effects. `CaptureRig.setStoreReadOnly` makes a save fail for the rollback test.
  - UI: `BackupModel`, `BackupSection` (first section of Data management), `ExportFileDocument`, `AppPreferences.lastBackupAt`, `AppVersion.text`; Debug `-tapspend.uiTest.backupFixture <valid|invalid|newer>` adds a "Restore test file" row (`BackupFixture`). `BackupUITests` runs in the onboarding shard; the tours capture `data-management`.
  - Fixed during the wave: two missing `import ExpenseCore`, the iOS 27 `fileExporter` overload, the restore dialog clearing its file before the action ran (caught by `BackupUITests`), and a Property 28 reference that drifted after Cairo's clock-change day (case kept as `aDayAfterAClockChangeThatStartsAtOneStillCountsItsMidnight`).
  - App-code mutation check for group 23 was not run separately; the UI test caught a real bug, and the model and integration tests cover each command. Run it with group 17's mutation branch if time allows.
- **`main`:** `ios.yml` run 52521175228 (commit 3c345d6) passed every job. The later run 52527003827 (935ebb3, only a screenshot-tour addition) failed `CardSettingsUITests.testDeletingACardStatesItsPaymentsAndRemovesIt` with "Timed out while evaluating UI query" and a spindump, the known Simulator stall; its failed job was rerun once and passed, so **`main` is green** (run 52527003827, attempt 2). That run's `tapspend-unsigned-ipa` holds everything through group 23.
- **Group 25 as built (text hierarchy, Requirement 37):**
  - `TapSpendApp/Style/`: `TextRole` (18 roles on Dynamic Type text styles; `.textRole(_:level:)`; `TextRole.font(scaledSize:)` for `@ScaledMetric` sizes), `TextLevel` (primary, secondary, tint, warning orange, positive green, onTint, error red), `FigureText`, `ChangeText`, and the components `AmountText`, `FigureView`, `FigureGroup`, `ChangeBadge`, `StatusLabel`, `StepBadge`, `SectionTitle`. `TypeSpecimenView` (Debug, `-tapspend.uiTest.typeSpecimen YES`) shows them all.
  - ExpenseCore `ChangeDirection` (more, less, same; the currency form treats a difference that shows as zero as the same). `InsightsPresenter.change(_:in:more:less:same:)` builds every `ChangeText`.
  - Presenters return `FigureText` and `ChangeText` (Home summary, Insights extras, pace). Pace readouts are `AttributedString`s with the amounts in bold (`**` in the catalog); `PaceChart.spokenReadout(day:)` gives plain words.
  - Roles added during the work and recorded in the design: Control_Label (picker tiles, banner titles, chip), Screen_Title (onboarding), the error level for validation messages. 37.16 was amended to at most five roles per card section and four per row.
  - Screenshot review changed two things: badge and status words stay primary with the tone on the arrow, symbol and tint (orange text on a light tint was about 2:1 contrast), and badges use a rounded rectangle so wrapped text keeps a clean shape. Banner icons stop growing at AX1.
  - Guard: `scripts/ci/check-text-roles.sh` with `scripts/ci/text-role-allowlist.txt` (two SF Symbol picture sizes) runs in `core.yml`, whose path filter now includes `TapSpendApp/**`, and in the local checks. New UI test `TextHierarchyUITests` (AX5, in the screenshots-light shard); both tours capture the type specimen.
  - Mutation checks: three ExpenseCore and seven app-code mutations, all caught (the projection-label mutation was rerun alone). All branches are deleted.
  - Task 25.3 and 25.4 share one commit, because the restyled views use the new presenter fields and neither half compiles alone.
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

## Continue here: fast track, two days (owner decision 2026-12-30)
Follow "Fast track" in `workflow.md`: one push and one CI run per group, one mutation branch per group, owner checks batched at the end.
1. **`main` is green** (run 52527003827 after one rerun). If the card-deletion UI test fails again, read it as a real problem.
2. **Day 1:**
   - **Group 17, budgets** (17.1–17.10). Largest group. Reuse `InsightsAggregator` for spent amounts, `BudgetEvaluator` in ExpenseCore with Properties 21–24, model version 3 with a migration test, the Settings > Budgets page, read-only progress on Home and Insights, and the pace section's remaining-per-day (pass the limit into `SpendingPaceCalculator`, which already supports it). Extend `resetAllData`, `DestructiveReceipt.removedBudgetIDs`, `restore`/`snapshotAll` and `BackupDocument` (format version 2; version 1 files restore with no budgets, 36.12). Budget notifications use the `budget.` prefix.
   - **Group 18, merchant rules** (18.1–18.7). Extend the backup format again (version 3) and Reset in the same way.
3. **Day 2:**
   - **Group 10, App Lock** (10.1–10.3), including `.authenticationRequired` on the notification category buttons (add a flag to `NotificationActionCategory.Action`).
   - **Group 11:** 11.1 (privacy and repository audit), 11.2 (polish: new pages use the text roles), 11.3 and 11.4 only where the existing tours and UI tests leave gaps, then 11.7. Skip 11.6 (Bulgarian, optional) unless time is left.
   - **Group 19.1** (full CI journey) after 10 and 11.
   - **Group 12** (Install Kit and cleanup) last, and only with the owner's explicit confirmation before anything is deleted.
4. **One owner iPhone session at the end** covers, in one install of the final build: 25.8 (text styles, Bold Text, larger size), 23.7 (backup to Files, reinstall, restore, CSV in Numbers), 17.11 (a budget and its notification), 19.2 (the full journey), 10 (Face ID) and 11.5. Also 13.12 (library-shortcut empty-capture warning, Wallet's exact amount text) and removing the demo payments.
5. **Out of scope for now:** groups 24 (recurring payments) and 20 (widget) are to be discussed; 9.5 and 9.6 are superseded.
6. **Useful knowledge:**
   - **Text roles:** every text uses `.textRole(_:level:)` from `TapSpendApp/Style/`; `scripts/ci/check-text-roles.sh` fails on a direct `.font(.…)`. Components: `AmountText`, `FigureView`, `FigureGroup`, `ChangeBadge`, `StatusLabel`, `StepBadge`, `SectionTitle`.
   - **Destructive commands** go through `DestructiveActionCoordinator` (`resetAllData`, `restore`, deletions), which clears notifications and syncs the badge.
   - **Shared Filter_State:** `OverviewFilterModel` is created in `ShellView`.
   - **Notifications:** `NotificationClient` (with `actionSource`), `NotificationCentering`, `FakeNotificationCenter`; every system call is bounded with `answer(within:)`.
   - **UI test helpers:** `openTab`, `revealFilterMenu`, `waitForLabel`, `confirmationButton(_:)`; the shards are listed in `scripts/ci/ui-test-shards.sh`.
   - **Demo data:** Settings > Developer (Debug builds), or `-demoData longHistory`.

## On the owner's iPhone
- It runs the Release build from ios run 52189371580 (groups 21, 16 and 22), installed by 2026-12-29 (exact date not recorded); the owner confirmed the charts, Spending pace and the notification category buttons. Free signing expires about 7 days after installing. The 1,000 demo payments from the earlier Debug build may still be stored.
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
