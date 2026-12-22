---
inclusion: always
---

# TapSpend: engineering standards and known pitfalls

## Stack and layout
- **`Sources/ExpenseCore`**: Foundation-only domain logic: money, amount parsing, periods, insights, policies, card registry, capture completeness and signing. It builds and tests on macOS and on Linux (`swift test`), and must never import UIKit, SwiftUI or Core Data.
- **`TapSpendApp/`**: the iOS 26 SwiftUI app. Persistence is Core Data with a model built in code (`Persistence/PersistenceModel.swift`, versioned: v1 and v2). The other folders are App Intents (`Capture/`), notifications, the picker, pending, the expense form, cards, categories, quick sets, the overview and signing.
- **Tests**: `TapSpendTests` (Swift Testing, real temporary SQLite stores) and `TapSpendUITests` (XCUITest). `Tests/ExpenseCoreTests` uses swift-property-based 2.1.0 for the property tests.
- **Project generation**: `project.yml` (XcodeGen 2.49.1) generates `TapSpend.xcodeproj`. Never commit the generated project.
- **Signing**: `Config/Signing.xcconfig` keeps the bundle ID `com.ppetrov.tapspend`. Keep it stable so the app keeps its data across reinstalls.
- **Pinning**: GitHub Actions are pinned by full SHA, the Swift container by digest and packages by exact version. `scripts/ci/verify-package-pins.sh` and the safety guard enforce this.

## Code standards (the owner asks for these explicitly)
- Write clean, readable, reusable code that follows the design. Reuse existing types before adding new ones. Never duplicate logic between ExpenseCore and the app, or between screens.
- Keep views thin. Put logic in `@MainActor @Observable` models behind narrow store protocols (for example `CardManaging`, `QuickSetStoring`, `CategoryPickerStoring`), with clocks, calendars and system services injected. Keep a pure presenter in ExpenseCore when the logic is Foundation-only.
- Money is always exact `Decimal` and stored as canonical text (`DecimalCodec`). Convert to `Double` only for chart plotting, with a comment.
- Bound every system call with `answer(within:)` (`TapSpendApp/Notifications/AnswerTimeout.swift`). Unbounded `UNUserNotificationCenter` calls once hung the picker on the Simulator.
- Live data: list models follow the store through `observeStoreChanges` (`Persistence/StoreObservation.swift`), which subscribes before the first load. Don't rely on `session.dataDidChange()` alone.
- All user-facing strings go in `TapSpendApp/Resources/Localizable.xcstrings`. Keep the `catalogKeys` lists and their tests in sync.
- Accessibility: put identifiers on the element itself. A container's `.accessibilityIdentifier` overwrites its children's, so put `.accessibilityElement(children: .contain)` before it. Each row should be one element with a full label.
- Never weaken or delete a test to make it pass. Fix the cause. Don't add sleeps or blind retries.
- Treat test data as owner data: never log amounts, merchants or card names. `DiagnosticEvent` has no fields for them.

## Testing standards
- Every leaf task needs unit or integration tests against a real temporary store (`TestStore`, `CaptureRig`), and a UI test when the behaviour is UI-only.
- Each property in `design.md` has a property-based test (`propertyCheck`, at least 100 iterations; 500 for registries and decimals). Generators must target the boundaries.
- Mutation-check new logic (see `workflow.md`).
- Seed UI tests through Debug-only launch arguments (`TapSpendApp/App/UITestLaunch.swift`, `PickerFixture`, `InsightsFixture`), for example `-tapspend.uiTest.resetStore YES`, `-tapspend.onboarding.completedStep N`, `-tapspend.uiTest.pickerFixture <scenario>`, `-tapspend.uiTest.seed insights`, `-tapspend.uiTest.signingProfile <hours|expired>` and `-tapspend.uiTest.lastCapture empty`. These must do nothing in Release.
- Each launch costs 20–40 s. Keep UI tests few and combine checks per launch. Put every UI test class in exactly one shard in `scripts/ci/ui-test-shards.sh`.
- The unit job checks that the number of reported tests matches the number of `@Test` and `func test` declarations (`scripts/ci/verify-run.sh --expect-source`). A crashed test process can no longer hide lost tests.

## Pitfalls already hit (don't repeat them)
- `try`/`try await` inside `#expect(...)` within closures does not compile. Bind the value to a `let` first. Key paths inside `#expect` also fail to type-check.
- Generic test helpers must be Sendable-correct, and `@Sendable` closures must not touch main-actor statics.
- Tests must stop store observers before deleting the store. Use `observing(_:during:)`, otherwise a Core Data "disk I/O" crash kills the test process.
- Built-in category names (for example "Gifts") collide with test fixtures. Use unique names.
- In UI tests on iOS 26:
  - Confirmation dialogs expose the button twice. Tap it by identifier with `.firstMatch`, using the `confirmationButton(_:)` helper.
  - Taps on compact DatePicker days don't register. Use a launch argument instead.
  - A filter button under the navigation bar counts as hittable, but taps land on the bar. Use `revealBelowNavigationBar`.
  - Text entry needs keyboard focus. Use the shared `enterText` helper.
  - The notification permission prompt can stay on screen. The UI tests answer the permission request inside the app.
- SwiftUI merged a `ContentUnavailableView` into its parent container and dropped its identifier. Place it beside the container instead.
- The Simulator "Failed to terminate" and "does not have a process ID" launch flakes are runner problems, not app bugs. They were less frequent after the screenshot tours were split into their own shards.
- Core Data merge policy under Swift 6: use `NSMergePolicy.mergeByPropertyObjectTrump`.
- The code-built Core Data model has no model bundle, so `StoreMigrator` performs the migration explicitly. Add a new model version, and a migration test from a real older store file, for every schema change.
