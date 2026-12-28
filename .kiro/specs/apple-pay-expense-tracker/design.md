# Design Document

## Overview

TapSpend is a native, local-first iPhone expense tracker. A personal Shortcuts Transaction automation invokes the app's `Log Apple Pay Payment` App Intent with the Wallet-provided amount, merchant, card name and label. The intent commits a pending expense before attempting any UI transition. It then opens a one-tap category picker when iOS allows foreground continuation; otherwise it posts a local notification that routes to the same picker.

The implementation is split into two boundaries:

1. `ExpenseCore`, a Swift 6.4 package containing deterministic business logic and value types. It depends only on the Swift standard library and Foundation, and its tests run on Ubuntu and macOS.
2. `TapSpendApp`, an iOS 26 SwiftUI application containing App Intents, Core Data, LocalAuthentication, UserNotifications, Charts and lifecycle integration.

### Key decisions

- **Shortcuts is the capture boundary.** A third-party app cannot generally inspect arbitrary UBB, DSK or Revolut Wallet transactions. Sign in with Apple does not grant card access, and FinanceKit does not cover these Bulgarian cards. The user therefore creates one personal Transaction automation and chooses which Wallet cards trigger it.
- **No resident background process.** iOS launches the App Intent when a selected card is tapped. The app performs no polling, location monitoring or scheduled background refresh.
- **Persistence precedes presentation.** A capture is durable before foregrounding or notification work begins. A denied transition, locked device, cancelled picker or terminated app cannot lose the expense.
- **Core Data instead of SwiftData.** A programmatic Core Data model gives explicit file protection, a predictable store location, background-context writes from App Intents and testable migrations without relying on model macros. Managed objects never cross the persistence boundary; the rest of the app uses immutable value snapshots.
- **Local-only data in v1.** All data stays on the iPhone. iCloud sync is deferred to a later version; records already use stable UUIDs and modification timestamps so sync can be added without re-keying data.
- **Free Apple ID compatible.** The app uses no App Group, iCloud, push notification or other capability that requires the paid Apple Developer Program. App Intents, local notifications, Face ID and file protection need no paid entitlement.
- **No third-party runtime UI or analytics.** SwiftUI, Swift Charts, SF Symbols, system materials and native controls provide the visual system. The only planned external package is a test-only, exactly pinned property-testing library.
- **Exact decimal values.** Monetary amounts use `Decimal` in memory and a canonical base-10 string at the persistence boundary. Floating-point values are used only for chart geometry.
- **Minimum deployment target: iOS 26.** The App Intent uses the modern dynamic foreground runtime mode. The intent code lives in the application bundle because extension-hosted intents cannot move the app to the foreground.
- **Generated Xcode project.** A checked-in XcodeGen `project.yml` describes the targets. The `.xcodeproj` is generated on macOS and never committed, so the project definition stays editable from Ubuntu.
- **Build on GitHub's macOS machines, install from Ubuntu.** GitHub Actions runners with Xcode 27 build the app, run tests in the iOS Simulator and publish an unsigned device build. On Ubuntu, `xtool` signs that build with the developer's free Apple ID and installs it on the iPhone over USB.

### Amendment 2026-12-20: device testing

Real iPhone testing led to Requirements 22 to 32. The design changes are:

- **Capture reliability.** The intent gets a `parameterSummary`, so Shortcuts shows the connected fields inline. The Automation Guide prescribes Create New Shortcut inside the Wallet automation. Home warns when the latest capture carried no amount, merchant or card. The picker shows unreadable amount text as Wallet sent it.
- **Cards from payments.** Manual registration by typed Wallet name is removed. A card owns one or more Wallet-name aliases and can be merged into another card.
- **Data management.** A Settings page holds bulk deletion and Reset all data; card deletion and merging stay on the Cards page.
- **Information architecture.** Four tabs (Home, Activity, Insights, Settings) replace the single Overview. Every setting has one owning screen, and filters sit in one capsule row.
- **Smooth history.** The Activity history is a native sectioned `List`, so each row is a lazy, reusable cell and no day card is built or blurred as one unit.
- **Planning features.** Optional merchant rules, optional recurring budgets and a spending pace page are added. Each is a pure ExpenseCore component with a property test.

### Amendment 2026-12-26: interactive charts, notification actions and backups
Requirements 33 to 36 and the amended Requirements 14.8, 27.16 and 32 change the design as follows:
- **One chart component.** `BucketChartView` replaces `InsightsChartView`. It labels every bar and scrolls sideways when the labels do not fit, and it reports a tapped bar or a range made by tapping a second bar. Activity, Insights and the pace section use it.
- **Charts lead to payments.** A Chart_Selection narrows the Activity list. Every Home and Insights figure opens Activity through one `AppRoute.activity(ActivityFocus)` route.
- **Pace lives on Insights.** The separate page is dropped. For a Current_Period the currency section shows the pace figures and a cumulative chart, and the whole-period comparison is shown only for other periods, so no figure appears twice.
- **Notification category buttons.** The pending notification gets a category with up to three category actions and Choose. A response is handled in the background through the same `assign` command.
- **Backup, restore and CSV.** A versioned JSON Backup_File and a CSV export are built and validated in ExpenseCore. The repository restores a file in one transaction, through the destructive-action coordinator.
- **Deferred.** Recurring-payment detection has no requirements yet.
### Amendment 2026-12-29: text hierarchy
Requirement 37 replaces the loose font choices with named Text_Roles (see "Text roles" under the visual system):
- **One place for text styles.** `TapSpendApp/Style/` defines every Text_Role on top of a Dynamic Type text style. Views apply a role with `.textRole(_:)` instead of calling `.font` and `.foregroundStyle` themselves, and a guard script keeps it that way.
- **Labels and values split.** Presenters stop writing figures as sentences such as "Spent so far: €80.00". They return a `FigureText` (label and value) and a `ChangeText` (direction and words); the view styles each part, and the accessibility label still reads the pair as one sentence.
- **Shared components.** `AmountText`, `FigureView`, `ChangeBadge` and `StepBadge` are used on every screen. `ChangeDirection` in ExpenseCore decides more, less or the same from an exact `Decimal` difference.
The Overview pieces built in tasks 9.1 to 9.4 are reused: the filter model drives the Filter Row, the insights sections and charts move to the Insights tab, and the history presenter feeds the Activity list.

The App Intents runtime behavior follows [Apple's foreground/background guidance](https://developer.apple.com/documentation/appintents/configuring-the-runtime-behavior-of-your-app-intents). The capture workflow follows the Wallet Transaction automation shape demonstrated in the [MoneyCoach setup guide](https://moneycoach.ai/guides/how-to-import-apple-pay-wallet-transactions-to-moneycoach). External documentation is summarized and rephrased for licensing compliance.

## Architecture

```mermaid
flowchart LR
    Wallet[Apple Wallet payment] --> Shortcuts[Personal Transaction Automation]
    Shortcuts --> Intent[Log Apple Pay Payment App Intent]

    subgraph iOS[TapSpend iOS application]
        Intent --> Capture[Capture Coordinator]
        Capture --> Parser[ExpenseCore Amount Parser]
        Capture --> CardMatch[ExpenseCore Card Matcher]
        Capture --> Repo[Repository Layer]
        Repo --> Store[(Core Data store in app container)]
        Capture --> Router[App Router]
        Capture --> Notify[Local Notification Client]

        Router --> Picker[Category Picker]
        Notify --> Picker
        Picker --> Repo

        SwiftUI[SwiftUI Screens] --> Queries[Query and View Models]
        Queries --> Repo
        Queries --> Insights[ExpenseCore Insights Aggregator]

        Lock[App Lock Controller] --> SwiftUI
    end

    subgraph CrossPlatform[Linux and Apple platforms]
        Parser
        CardMatch
        Insights
        Periods[Period Resolver]
        Policies[Quick Set and Suggestion Policies]
    end
```

### Capture sequence

```mermaid
sequenceDiagram
    participant S as Shortcuts
    participant I as Capture Intent
    participant C as Capture Coordinator
    participant D as Core Data
    participant R as App Router
    participant N as Notification Client
    participant U as User

    S->>I: amount, merchant, card name, wallet label
    I->>C: capture(input, now)
    C->>C: parse, normalize, match card, detect duplicate
    C->>D: insert pending expense
    D-->>C: durable expense ID
    C-->>I: capture receipt
    I->>R: queue category-picker route
    alt iOS permits foreground continuation
        I->>R: continue in foreground
        R-->>U: show category picker
    else continuation unavailable or fails
        I->>N: post local notification with expense ID
        N-->>U: pending payment alert
        U->>R: tap notification
        R-->>U: show category picker
    end
```

### Build and install pipeline

```mermaid
flowchart LR
    Dev[Ubuntu: edit code, swift test ExpenseCore] --> Git[GitHub repository]
    Git --> Linux[Actions: Ubuntu job, ExpenseCore tests]
    Git --> Mac[Actions: macOS job, Xcode 27]
    Mac --> Gen[xcodegen generate]
    Gen --> Sim[Build and test in iOS Simulator]
    Sim --> Shots[Artifacts: test results, screenshots]
    Gen --> Device[Unsigned device build]
    Device --> IPA[Artifact: TapSpend-unsigned.ipa]
    IPA --> Xtool[Ubuntu: xtool signs with free Apple ID]
    Xtool --> Phone[iPhone over USB]
```

## Project Structure

```text
Package.swift
.swift-version
project.yml
Sources/
  ExpenseCore/
    Money/
    Parsing/
    Periods/
    Insights/
    Policies/
    Normalization/
    Provisioning/
  DevEnvironmentCore/
    Manifest/
    Cleanup/
Tests/
  ExpenseCoreTests/
  DevEnvironmentCoreTests/
Tools/
  dev-environment/
TapSpendApp/
  App/
  AppIntents/
  Capture/
  Persistence/
  Notifications/
  Security/
  Features/
    Onboarding/
    Home/
    CategoryPicker/
    PendingInbox/
    ExpenseEditor/
    Categories/
    Cards/
    Settings/
  Resources/
    Assets.xcassets
    Localizable.xcstrings
    PrivacyInfo.xcprivacy
  Info.plist
TapSpendTests/
TapSpendUITests/
Config/
  Signing.xcconfig
scripts/
  check-toolchain.sh
  dev-setup.sh
  dev-cleanup.sh
  repo-safety-check.sh
  prepare-install-kit.sh
  install-on-iphone.sh
.dev-env/                 # ignored, local manifest and cleanup helper
install-kit/              # ignored, retained after cleanup
.github/
  workflows/
    core.yml
    ios.yml
```

`Package.swift` exposes `ExpenseCore`, a development-only `DevEnvironmentCore`, the `dev-environment` executable and their test targets. `swift build` and `swift test` on Ubuntu never attempt to compile SwiftUI or Apple-only frameworks, and the iOS app links only `ExpenseCore`. `project.yml` defines the TapSpend app, unit-test and UI-test targets, links the local package and sets the iOS 26 deployment target. `Config/Signing.xcconfig` holds the source bundle identifier (`com.ppetrov.tapspend` by default) so it can be changed in one place. The generated `TapSpend.xcodeproj`, `.dev-env`, `install-kit` and all build output are ignored by Git.

## Components and Interfaces

### ExpenseCore value types

```swift
public struct CurrencyCode: RawRepresentable, Codable, Hashable, Sendable {
    public let rawValue: String
}

public struct Money: Codable, Hashable, Sendable {
    public let amount: Decimal
    public let currency: CurrencyCode
}

public struct ExpenseSnapshot: Identifiable, Hashable, Sendable {
    public let id: UUID
    public var money: Money?
    public var rawAmountText: String?
    public var merchant: String?
    public var normalizedMerchant: String?
    public var walletLabel: String?
    public var paymentDate: Date
    public var createdAt: Date
    public var modifiedAt: Date
    public var categorizedAt: Date?
    public var source: CaptureSource
    public var cardID: UUID?
    public var categoryID: UUID?
    public var isPossibleDuplicate: Bool
}
```

`CurrencyCode` validates uppercase ISO 4217 identifiers. A checked-in metadata table supplies currency fraction digits on Linux and Apple platforms; the initial settings UI offers EUR, USD, GBP, BGN, PLN, CZK, HUF, RON, TRY, CHF and JPY, while the parser accepts every code in the table.

### Amount parser

```swift
public struct AmountParser: Sendable {
    public func parse(
        _ text: String,
        defaultCurrency: CurrencyCode
    ) -> Result<Money, AmountParseError>
}
```

Algorithm:

1. Normalize Unicode spaces and trim surrounding whitespace.
2. Detect recognized symbols and boundary-delimited ISO codes, matching longer symbols first (for example `лв.` before `лв`). Repeated indicators for the same currency are tolerated; indicators for different currencies fail.
3. Use the detected currency or `Default_Currency` to obtain fraction digits `F`.
4. Reject text without digits and representations with an explicit negative sign or accounting parentheses.
5. Treat the final `.` or `,` as decimal only when 1 through `F` digits follow it; treat all other supported punctuation as grouping.
6. Remove grouping separators, convert the decimal separator to `.`, and parse with the invariant POSIX locale into `Decimal`.
7. Reject zero, negative, overflow or residual unrecognized text.

Because a Supported_Amount_Style always shows exactly `F` fraction digits, every supported text has one unambiguous reading, including currencies with 0 or 3 fraction digits. Formatting is deliberately separate: `MoneyFormatter` uses the device locale for display, while parser tests use canonical values.

### Text normalization and card matching

```swift
public enum TextNormalizer {
    public static func walletOrMerchant(_ value: String) -> String
    public static func categoryName(_ value: String) -> String
}
```

Wallet and merchant normalization trims, collapses all whitespace runs, applies case-insensitive and diacritic-insensitive folding, and uses a stable POSIX locale. Category-name normalization trims and collapses whitespace but ignores case only, matching the approved requirement. Normalization is idempotent.

`CardMatcher` indexes cards by normalized Wallet name. Display-name edits never alter this matching key. The repository has a unique constraint on the normalized Wallet name and converts a constraint conflict into a user-facing validation error.

*Amended 2026-12-20:* matching now uses every Card_Alias of a card, and the unique matching key moves to `CardAliasRecord.normalizedWalletName`. Manual registration and Wallet-name editing are removed. See [Card aliases and merging](#card-aliases-and-merging-requirement-24).

### Quick-category policy

```swift
public struct QuickSetState: Hashable, Sendable {
    public var defaultCategoryIDs: [UUID]
    public var cardCategoryIDs: [UUID: [UUID]]
}

public struct QuickSetPolicy: Sendable {
    public func apply(_ command: QuickSetCommand, to state: QuickSetState,
                      activeCategoryIDs: Set<UUID>) -> Result<QuickSetState, QuickSetError>
    public func categories(for cardID: UUID?, in state: QuickSetState) -> [UUID]
}
```

Every accepted set contains 1 through 7 distinct active category IDs. The default set can never become empty. Archiving removes the category from every set, rejects an operation that would empty the default, and removes a card override that becomes empty so that it falls back to the default. Order is represented explicitly and survives persistence.

### Duplicate detection and category suggestion

```swift
public struct DuplicateDetector: Sendable {
    public func isPossibleDuplicate(_ candidate: ExpenseSnapshot,
                                    of prior: ExpenseSnapshot) -> Bool
}

public struct CategorySuggester: Sendable {
    public func suggestion(merchant: String,
                           history: [ExpenseSnapshot]) -> UUID?
}
```

A candidate is a possible duplicate only when card ID, exact amount, currency and normalized merchant all match and the prior capture is 0 through 60 seconds earlier. Missing values compare as missing, so two amountless captures can be flagged but are never deleted automatically.

Suggestions consider categorized expenses with the same normalized merchant and choose the category of the greatest `categorizedAt` value. Creating a categorized manual expense or assigning/changing a category sets `categorizedAt`; unrelated edits do not change it. Suggestions are visual only and never assign a category.

*Amended 2026-12-20:* the suggestion stays derived from history through the existing `normalizedMerchant` index, with no extra storage. The only automatic assignment is by a Merchant_Rule the user created; see [Merchant rules](#merchant-rules-requirement-30). When a pending payment matches a rule with an active category, the rule's category replaces the history suggestion.

### Period resolver

```swift
public enum ExpensePeriod: Hashable, Sendable {
    case today, yesterday, thisWeek, lastWeek
    case thisMonth, lastMonth, thisYear
    case custom(start: Date, end: Date)
}

public struct PeriodResolver: Sendable {
    public func interval(for period: ExpensePeriod,
                         now: Date,
                         calendar: Calendar) throws -> DateInterval
}
```

The resolver uses the supplied calendar and time zone, never fixed 24-hour arithmetic. All intervals are `[start, end)`. Custom ranges begin at local midnight on the selected start date and end at local midnight after the selected end date. This naturally handles daylight-saving transitions and the user's configured first weekday.

### Insights aggregation

```swift
public struct InsightsQuery: Sendable {
    public let interval: DateInterval
    public let cardID: UUID?
    public let categoryID: UUID?
}

public struct InsightsAggregator: Sendable {
    public func aggregate(
        expenses: [ExpenseSnapshot],
        query: InsightsQuery,
        calendar: Calendar
    ) -> InsightsSnapshot
}
```

The aggregator is a pure function. It applies all filters, excludes amountless records, partitions by currency, and then computes exact totals, category rows, card rows, chart buckets and day groups. A nil filter means “all”; a selected category excludes pending records, while an all-category query includes pending amounts under `Uncategorized`. Currency partitions never mix. Periods up to 31 days use day buckets; longer periods use month buckets. Equal totals use localized display name and stable ID as deterministic tie-breakers.

### Signing expiry and reinstall reminders

```swift
public struct SigningStatus: Equatable, Sendable {
    public let expiresAt: Date
}

public struct ProvisioningProfileParser: Sendable {
    public func expirationDate(from profileData: Data) -> Date?
}

public struct ReinstallReminderPolicy: Sendable {
    public func state(now: Date, expiresAt: Date) -> ReinstallReminderState
}
```

The iOS adapter reads `embedded.mobileprovision` from `Bundle.main`. `ProvisioningProfileParser` extracts the embedded plist, decodes `ExpirationDate`, and returns nil for missing or malformed profiles such as unsigned Simulator builds. `ReinstallReminderPolicy` is pure: it hides the reminder when more than 48 hours remain, shows the remaining time inside 48 hours, and marks the build expired at or after the expiry instant. On app activation, `SigningReminderCoordinator` replaces the single local notification named `signing-expiry`; it fires at expiry minus 24 hours, or immediately when the app first runs inside that 24-hour window. Settings displays the same parsed date. No Apple credential is available to or stored by the app.

### Development environment manifest and cleanup planner

```swift
public enum EnvironmentItemOrigin: String, Codable, Sendable {
    case preExisting
    case addedByProject
}

public enum EnvironmentItemRetention: String, Codable, Sendable {
    case removable
    case protected
}

public struct EnvironmentItem: Codable, Hashable, Sendable {
    public let kind: EnvironmentItemKind
    public let identifier: String
    public let origin: EnvironmentItemOrigin
    public let retention: EnvironmentItemRetention
    public let removalMetadata: [String: String]
}

public struct CleanupPlanner: Sendable {
    public func plan(manifest: [EnvironmentItem],
                     installKit: InstallKitStatus) throws -> CleanupPlan
}
```

`DevEnvironmentCore` is a development-only package target and is never linked into TapSpend. `scripts/dev-setup.sh` probes before each action and appends a TSV record under `.dev-env/manifest.tsv` with kind, identifier, origin, retention, timestamp and removal metadata. The initial run records the already project-installed swiftly and Swift 6.4.3 as `addedByProject/removable`, and the already present `usbmuxd` as `preExisting/protected`. GitHub CLI/login, VS Code/Swift extension, libimobiledevice utilities and xtool/login are always protected even if setup adds them. Administrator-required package commands are generated for the user rather than bypassing the password prompt; rerunning setup records their outcome. No local simulator, emulator or virtual machine is installed.

`dev-environment` compiles to `.dev-env/bin/dev-environment` and provides manifest validation and deterministic cleanup planning. `scripts/dev-cleanup.sh` invokes that binary before deleting Swift. With no option it is a dry run. `--apply` requires the complete Install Kit, displays the exact plan, requests a typed confirmation, and removes only entries marked `addedByProject/removable`. APT removal is first simulated; if APT would remove an unrecorded or protected package, that package group is skipped and reported instead of risking unrelated software. Swift toolchains are removed before `swiftly self-uninstall`; only the exact swiftly block is removed from `.profile`. GitHub CLI/login, VS Code and its Swift extension, libimobiledevice utilities, xtool/login and pre-existing usbmuxd are explicitly preserved for continued development and weekly reinstalls.

### Repository boundary

```swift
protocol ExpenseRepository: Sendable {
    func capture(_ input: CapturedPaymentInput, at date: Date) async throws -> CaptureReceipt
    func expense(id: UUID) async throws -> ExpenseSnapshot?
    func saveManual(_ draft: ExpenseDraft, at date: Date) async throws -> ExpenseSnapshot
    func update(_ draft: ExpenseDraft, at date: Date) async throws -> ExpenseSnapshot
    func assign(categoryID: UUID, to expenseID: UUID, at date: Date) async throws
    func discard(id: UUID, at date: Date) async throws -> ExpenseSnapshot
    func restore(_ snapshot: ExpenseSnapshot, at date: Date) async throws
    func pending() async throws -> [ExpenseSnapshot]
    func query(_ query: ExpenseQuery) async throws -> [ExpenseSnapshot]
}
```

The implementation uses private Core Data contexts for commands and immutable snapshots for results. Each command is one transaction. `capture` performs card registration/matching, duplicate lookup, expense insertion and the last-capture timestamp update atomically. The main view context automatically merges committed changes, allowing Insights to refresh without restart.

### Capture Intent and coordinator

`LogApplePayPaymentIntent` has four optional `String` parameters: amount, merchant, card name and wallet label. It is discoverable in Shortcuts under TapSpend and supports background execution with dynamic foreground continuation.

The intent delegates all mutation to `CaptureCoordinator`:

1. Capture and persist.
2. Queue `AppRoute.categoryPicker(expenseID)` before requesting foreground continuation.
3. If already foreground, route immediately.
4. If background continuation is supported, request it without repeated confirmation where iOS permits.
5. If continuation is unavailable or throws, schedule a local notification.
6. Return a localized dialog with the formatted amount and merchant; invalid or missing amounts use the localized placeholder “Amount needs review,” and missing merchants use “Unknown merchant.”

*Amended 2026-12-20:* when the capture receipt reports that a Merchant_Rule filed the payment, steps 2 to 5 are skipped, and the dialog states the amount, the merchant and the category. Step 1 also records the Empty_Capture status, and every completed capture triggers the budget limit check.

`AppRouter` is `@MainActor` and stores an unconsumed route until a scene is ready. This avoids a race where iOS foregrounds the app before SwiftUI has installed its navigation hierarchy.

### Notifications and pending badge

`NotificationClient` wraps `UNUserNotificationCenter`. Each request identifier is `pending.<expense UUID>` and `userInfo` contains only that UUID. Notification title/body include localized amount, merchant and card placeholders as required. A notification response resolves the UUID through the repository; a stale ID routes to Home. Categorization or discard removes the delivered and pending request. Local notifications need no push capability, so they work with a free Apple ID.

Amended 2026-12-26: a pending notification also carries a notification category with up to three category actions and Choose (see "Notification category actions"). Its identifier and payload stay UUID-only.
`PendingBadgeCoordinator` derives the badge from the repository's pending count after capture, categorize, discard, restore and app activation. If authorization is denied, mutations still succeed and the Home pending banner remains the recovery path.

### SwiftUI application and visual system

The root contains three destinations:

- **Overview:** pending banner, setup reminder, period/card/category filters, per-currency totals, native Charts, category/card breakdowns and grouped expense list.
- **Add:** presents the manual expense editor as a sheet.
- **Settings:** categories, default and per-card quick sets, cards, default currency, automation guide, last capture and App Lock.

*Superseded 2026-12-20:* the root becomes a four-tab `TabView`; see [Information Architecture and Single Source of Truth](#information-architecture-and-single-source-of-truth). Add stays a sheet, opened from Home and Activity, and Settings becomes a tab.

The category picker is a focused full-screen cover with a large amount, merchant, colored card capsule and an adaptive grid of 1–7 category tiles. A suggested category receives a “Suggested” badge; it is never preselected. Native materials, semantic colors, SF Symbols, Dynamic Type, VoiceOver labels, Reduce Motion and dark mode provide a polished interface without a component dependency.

`CategoryPickerViewModel` exposes explicit commands (`choose`, `more`, `skip`, `discard`, `undo`, `selectCard`, `setAmount`). Navigation events alone cannot mutate the category. Discard immediately deletes and retains an immutable snapshot in memory for five seconds using an injected clock; Undo reinserts the same UUID and values.

A `-demoData` launch argument, available only in Debug builds, seeds deterministic sample cards, categories and expenses. UI tests use it to reach every screen and capture screenshots for review.

### Onboarding and preferences

`OnboardingCoordinator` is a persisted state machine with the approved ordered steps. Completion of each step is written immediately to the standard `UserDefaults`, so termination resumes at the first incomplete step. Category seeding is idempotent and uses stable IDs; future seed versions add missing built-ins without overwriting user edits.

Preferences stored in `UserDefaults`:

- onboarding version and completed step,
- default currency (initially EUR),
- App Lock enabled,
- most recent automated capture timestamp,
- whether that most recent automated capture was an Empty_Capture (added 2026-12-20),
- category seed version.

No account object exists. The Automation Guide reuses one SwiftUI component from onboarding and settings. `shortcuts://` opens the Shortcuts app; TapSpend cannot create or inspect the user's personal automation, so the setup reminder disappears only after the first automated capture timestamp is recorded.

### App Lock

`AppLockController` wraps `LAContext.evaluatePolicy(.deviceOwnerAuthentication)` behind an injectable protocol. It reacts to scene-phase changes:

- On background/inactive, immediately overlay an opaque privacy cover and mark normal content locked.
- On foreground, authenticate when enabled.
- A route to a pending expense captured during the last 10 minutes grants a picker-only session, even when normal content is locked.
- Leaving that picker invalidates the limited session and requires authentication before any other route appears.
- Failure or cancellation keeps the cover visible and exposes Retry.
- If device-owner authentication is unavailable because no passcode is configured, settings disables App Lock and explains why.

Capture persistence never waits for authentication. The picker-only exception exposes only the captured payment and category controls, matching the one-tap payment flow. Face ID needs only the `NSFaceIDUsageDescription` Info.plist entry.

### Capture setup clarity (Requirement 22)

The intent declares a parameter summary, so the Shortcuts editor shows the three main fields inline. Empty fields then appear as unfilled placeholders instead of hiding behind the bare title:

```swift
static var parameterSummary: some ParameterSummary {
    Summary("Log \(\.$amount) at \(\.$merchant) with \(\.$cardName)") {
        \.$walletLabel
    }
}
```

The parameter titles stay "Amount", "Merchant", "Card Name" and "Wallet Label", so existing automations keep their connections. The summary string lives in the String Catalog.

`AutomationGuideStep` is rewritten to the flow confirmed on the iPhone:

1. Shortcuts → Automation → New Automation (the "+" button).
2. Wallet → select the cards under "When I tap".
3. Run Immediately.
4. **Create New Shortcut** (inside the automation).
5. Check that the new shortcut shows "Receive transaction as input".
6. Add the TapSpend action "Log Apple Pay Payment".
7. Connect Amount → Shortcut Input › Amount, Merchant → Merchant, Card Name → Card or Pass, Wallet Label → Name.
8. Leave Show When Run and Open When Run off.

Three notes follow the steps: a warning callout that choosing an existing library shortcut leaves the fields unconnected; an explanation that Wallet names cards by product (for example "Debit Mastercard"), so a card appears in TapSpend with its first payment; and, in a collapsed "Advanced" `DisclosureGroup`, how to tell apart two cards with the same Wallet name by making one automation per card with a fixed Card Name text. The same `AutomationGuideView` is used in onboarding and in Settings, so there is one guide.

### Empty-capture detection and raw amount display (Requirement 23)

```swift
public enum CaptureCompleteness: String, Codable, Sendable {
    case complete, partial, empty
    public static func classify(amount: String?, merchant: String?, cardName: String?) -> CaptureCompleteness
}
```

A field counts as present when it is non-nil and non-empty after trimming Unicode whitespace. `empty` means none of amount, merchant and card name is present; the wallet label is ignored. The capture command returns the classification in its receipt, and the coordinator writes it with the last-capture timestamp (`tapspend.lastAutomatedCapture.wasEmpty`). `AutomationSetupState` gains `showsEmptyCaptureWarning`, which is true exactly when the latest automated capture was `empty`. Home shows a warning banner with a "Fix the automation" button that opens the Automation Guide. The next capture that has any field clears the warning.

The classification is stored at capture time and not derived from the stored expense, because the user may later fill in the amount or card, which says nothing about whether the automation works. Partial captures behave as before: the picker asks for a missing amount (10.15) and offers the card selector (10.3).

When `rawAmountText` is present, the picker's amount section shows "Wallet sent: ‹raw text›" in secondary style above the existing `AmountEntryView`, so the user can copy the digits into the edit control.

### Card aliases and merging (Requirement 24)

```swift
public struct CardAlias: Hashable, Sendable {
    public let walletName: String          // as Wallet sent it, whitespace collapsed
    public let normalized: String          // TextNormalizer.walletOrMerchant(walletName)
}

public struct CardSnapshot: Identifiable, Hashable, Sendable {
    public let id: UUID
    public var aliases: [CardAlias]        // nonempty; first is the name that created the card
    public var displayName: String
    public var colorToken: String
}

public struct CardMergePlan: Equatable, Sendable {
    public let registry: CardRegistry      // source removed, target owns all aliases
    public let sourceID: UUID
    public let targetID: UUID
    public let movesQuickSet: Bool         // true when the target has no Card_Quick_Set
}

public struct CardRegistry: Equatable, Sendable {
    public func match(walletName: String) -> CardSnapshot?
    public func resolving(walletName: String, newID: UUID) -> (registry: CardRegistry, card: CardSnapshot)?
    public func merging(_ sourceID: UUID, into targetID: UUID,
                        targetHasQuickSet: Bool) -> Result<CardMergePlan, CardRegistryError>
    public func removing(_ id: UUID) -> Result<CardRegistry, CardRegistryError>
}
```

- `match` compares the normalized name with every alias of every card. The registry invariant is that each normalized alias belongs to exactly one card. `resolving` only creates a card when no alias matches, so creation cannot break the invariant.
- `merging` fails with `.sameCard` or `.unknownCard`. Otherwise it appends the source aliases to the target's aliases and removes the source. Because the sets of aliases were disjoint, the result is still disjoint.
- The superseded `adding(walletName:)` and `changingWalletName` APIs are removed with the manual registration UI.
- **Limitation:** iOS passes only the card's Wallet name. Two Wallet cards with identical names produce the same alias and therefore one TapSpend card. The Cards page and the guide's advanced note explain this; per-card automations with a fixed Card Name text are the workaround. iOS also does not reveal which cards an automation includes, so the Cards page can list a card only after its first payment.

The repository adds `mergeCard(_:into:at:)`. In one transaction it reassigns every `ExpenseRecord.cardID` from source to target, moves the alias records, moves or deletes the source's quick set according to `movesQuickSet`, and deletes the source card record. Modification times are updated. After commit, the session resets a Filter_State card selection that pointed at the source to the target card.

The Cards page lists cards with display name, color swatch, aliases (secondary text) and expense count. A card's detail page edits the display name and color, offers "Merge into…" (a list of the other cards, followed by a confirmation dialog that states how many payments move), and "Delete card" (Requirement 25). With no cards it shows a `ContentUnavailableView` explaining that cards appear after their first payment.

### Data management (Requirement 25)

```swift
struct DestructiveReceipt: Sendable {
    let removedExpenseIDs: Set<UUID>
    let removedPendingIDs: Set<UUID>
    let removedCardIDs: Set<UUID>
    let removedCategoryIDs: Set<UUID>
    let removedBudgetIDs: Set<UUID>
}

protocol DataManaging: Sendable {
    func countExpenses(in interval: DateInterval) async throws -> Int
    func deleteExpenses(ids: Set<UUID>) async throws -> DestructiveReceipt
    func deleteExpenses(in interval: DateInterval) async throws -> DestructiveReceipt
    func deleteCard(id: UUID, at date: Date) async throws -> DestructiveReceipt
    func resetAllData(at date: Date) async throws -> DestructiveReceipt
}
```

Each command is one Core Data transaction. A failed save rolls back, and no side effect runs. After commit, `DestructiveActionCoordinator` applies the side effects in this order: remove the pending notifications in `removedPendingIDs` (and, after reset, every `pending.*` and `budget.*` request, but never `signing-expiry`), recompute the badge from the remaining pending count, reset Filter_State selections that point at removed cards or categories, and call `session.dataDidChange()`.

- **Period deletion** uses the same half-open interval as the Period_Resolver, so it removes exactly the payments that Activity shows for that period. The screen shows the count from `countExpenses(in:)` before confirmation.
- **Card deletion** sets `cardID` to nil on the card's expenses, which then appear under Unknown card, and deletes the card, its aliases and its quick set. A later payment with the same Wallet name creates a new card.
- **Reset all data** deletes all expenses, cards, aliases, card quick sets, merchant rules, budgets and their limit records, and custom categories. It then reruns the idempotent seeder in "restore" mode: built-ins get their seeded name, symbol and color and become active, and the default quick set becomes the five suggested categories. Preferences stay: currency, App Lock, onboarding progress, last capture time and its Empty_Capture flag.

The Data management page is a `List` with these sections:

- "Payments": "Select payments…" pushes a list in edit mode with multi-select and a destructive toolbar button. "Delete payments in a period…" opens a period picker that reuses `PeriodChoice` and the custom range sheet.
- "Cards": a link to Settings › Cards.
- "Reset": "Reset all data…" pushes a page that explains what is removed and what is kept. Its text field enables the destructive button only when the text equals `RESET`.

Every destructive button uses `role: .destructive` and a `confirmationDialog` that states the item count.

### Filter row (Requirement 28)

`FilterRow` replaces the vertically stacked `OverviewFilterBar`. It is three `Menu` capsules in one `HStack`, each with `.buttonStyle(.bordered)`, `.buttonBorderShape(.capsule)` and `.controlSize(.regular)`. A frame of at least 44 points keeps the tap target. Each menu wraps an inline `Picker`, so iOS marks the current choice with a checkmark. The capsule label is the selection, for example "This month", "All cards" or "Groceries", with a chevron. `ViewThatFits(in: .horizontal)` picks the plain row and falls back to a horizontal `ScrollView` of the same row at large Dynamic Type sizes. The period menu's "Custom range…" item opens the existing `CustomRangeSheet`.

One `OverviewFilterModel` (the Filter_State) is created by the shell and passed to Activity and Insights, so both tabs always show the same selection. Its clock following, launch defaults and store observation from task 9.4 are unchanged.

### Activity history list (Requirement 29)

The jump came from the Overview layout. The Overview is one `ScrollView` with a non-lazy `VStack`, and the history `LazyVStack`'s lazy unit is a whole day card: all its rows plus a `.regularMaterial` background, built at once. When a day card scrolls into view, SwiftUI replaces its estimated height with the real one and corrects the content offset, which shows as a jump. The material blur makes building the card more expensive and causes the hitch.

The Activity tab uses a native `List` instead:

```swift
List {
    if pendingCount > 0 { Section { NavigationLink(value: ActivityRoute.pendingInbox) { PendingBannerRow(count: pendingCount) } } }
    ForEach(model.days) { day in
        Section {
            ForEach(day.rows) { row in
                HistoryRowView(row: row)
                    .swipeActions(edge: .trailing) { deleteButton(row); changeCategoryButton(row) }
            }
        } header: { HistoryDayHeader(day: day) }   // date and day total
    }
}
.listStyle(.insetGrouped)
.searchable(text: $search, prompt: "Search merchants")
```

- `List` is backed by a collection view with cell reuse. Each row is its own lazy, self-sizing cell, so estimate corrections are per row and small, and the list keeps the visible content anchored when rows above it change height.
- Section backgrounds come from the list style; there is no per-day material.
- Rows use the expense UUID as a stable identity. `HistoryRowView` keeps a fixed structure per Dynamic Type size, so a row's height does not change while it is on screen.
- Live updates are diffed by identity, so a capture or edit updates only the affected rows and keeps the top visible row in place.
- Each tab owns a `NavigationStack`, so returning from the editor or the picker keeps the list and its scroll position.
- Search filters the already-loaded period expenses with `MerchantSearch` before grouping.

The Insights and Home tabs keep `ScrollView` with short content. The Insights sections use a `LazyVStack` whose children are small, fixed sections, and neither tab uses a long list.

### Home and Insights projections (Requirement 27)

```swift
public struct MerchantSearch: Sendable {
    public func filter(_ expenses: [ExpenseSnapshot], text: String) -> [ExpenseSnapshot]
}

public struct PeriodComparison: Hashable, Sendable {
    public let currency: CurrencyCode
    public let current: Decimal
    public let previous: Decimal
    public var difference: Decimal { current - previous }
}

public struct InsightsExtras: Sendable {
    public func comparisons(current: [ExpenseSnapshot], previous: [ExpenseSnapshot]) -> [PeriodComparison]
    public func topCategories(_ snapshot: InsightsSnapshot, limit: Int) -> [CurrencyCode: [CategoryRow]]
    public func topMerchants(_ expenses: [ExpenseSnapshot], query: InsightsQuery, limit: Int) -> [CurrencyCode: [MerchantRow]]
    public func averagePerDay(total: Decimal, interval: DateInterval, now: Date, calendar: Calendar) -> Decimal
}

extension PeriodResolver {
    public func preceding(_ period: ExpensePeriod, now: Date, calendar: Calendar) throws -> DateInterval
}
```

- `MerchantSearch` keeps, in their original order, the expenses whose normalized merchant contains the normalized search text. Empty or whitespace-only text keeps all expenses. Expenses without a merchant match only empty text.
- `preceding` returns Yesterday for Today, the day before for Yesterday, Last week for This week, the week before for Last week, and so on. For a Custom range it returns the range of the same number of local days that ends at the range's start. The result always ends exactly where the selected interval starts.
- `topMerchants` groups by normalized merchant, using the most recent merchant text as the label. It orders by descending total with the normalized name as tie-breaker and excludes expenses without a merchant or amount.
- `averagePerDay` divides the total by the number of local days of the interval whose start is at or before `now` (at least 1).
- Home uses `comparisons` with fixed This month and Last month queries, `topCategories(limit: 3)`, and a repository `recent(limit: 5)` fetch sorted by payment date, which uses the existing index.

### Spending pace (Requirement 32)

```swift
public struct SpendingPace: Hashable, Sendable {
    public let currency: CurrencyCode
    public let spent: Decimal
    public let projected: Decimal            // unrounded
    public let previousTotal: Decimal
    public let elapsedDays: Int              // 1...periodDays
    public let periodDays: Int
    public let remainingPerDay: Decimal?     // only with a matching budget
}

public struct SpendingPaceCalculator: Sendable {
    public func pace(currency: CurrencyCode, spent: Decimal, previousTotal: Decimal,
                     interval: DateInterval, now: Date, calendar: Calendar,
                     limit: Decimal?) -> SpendingPace
}
```

- `periodDays` is the number of local calendar days in the interval, and `elapsedDays` is the number of local days from its start through the day containing `now`, inclusive. Both are counted by walking day boundaries with the injected calendar, so a daylight-saving day counts as one day.
- The method is a linear daily average: `projected = spent × periodDays ÷ elapsedDays`. The multiplication comes first, in `Decimal`, and the result is rounded half-up (`.plain`) to the currency's fraction digits only for display. Counting today as a full day keeps morning projections from exploding. For a day period `elapsedDays = periodDays = 1`, so the projection equals the amount spent.
- `remainingPerDay = max(limit − spent, 0) ÷ (periodDays − elapsedDays + 1)`, displayed rounded down (`.down`), so the daily allowance shown never adds up to more than the remaining budget.
- Amended 2026-12-26: there is no separate page. Inside each currency section of the Insights tab, a Current_Period shows the pace section: spent so far, the projection and the previous period's total, the same-point comparison, the budget remaining per day, and the cumulative chart. Budget remaining per day appears only when the card filter is all cards and a Budget matches the period kind, currency and category filter (overall for all categories). For a period that is not a Current_Period, the section is hidden and the whole-period comparison of 27.16 is shown instead, so each comparison appears once.
```swift
public struct CumulativePoint: Hashable, Sendable {
    public let dayIndex: Int                 // 1 = the period's first local day
    public let runningTotal: Decimal
}
extension SpendingPaceCalculator {
    /// Running totals per local day: the selected period through the current day, the preceding period
    /// through its last day, and the same-point difference (selected through today minus preceding
    /// through the same day index, capped at its last day).
    public func cumulative(expenses: [ExpenseSnapshot], currency: CurrencyCode, interval: DateInterval,
                           preceding: DateInterval, now: Date, calendar: Calendar)
        -> (current: [CumulativePoint], previous: [CumulativePoint], samePointDifference: Decimal)
}
```
- The cumulative chart is a `LineMark` per series with the preceding period dashed. The projection is a dotted `LineMark` from the current running total to `projected` at the last day. A `RuleMark` follows the touched day (`chartXSelection(value:)`) and shows both running totals in an annotation. Its x axis follows the Bucket_Chart labeling rule: every day for periods up to 31 days and every month for This year. For This year the points stay daily and the labels are months.

### Bucket charts, Chart_Selection and drill-down (Requirements 33 and 34)
```swift
/// ExpenseCore: which payments a selected range of chart bars stands for.
public struct ChartSelection: Hashable, Sendable {
    public let firstBucket: Int              // indexes into InsightsSnapshot chart buckets
    public let lastBucket: Int               // firstBucket...lastBucket, contiguous
    public func interval(in buckets: [ChartBucket], period: DateInterval, granularity: ChartGranularity,
                         calendar: Calendar) -> DateInterval
    public func members(_ expenses: [ExpenseSnapshot], buckets: [ChartBucket], period: DateInterval,
                        granularity: ChartGranularity, calendar: Calendar) -> [ExpenseSnapshot]
    public func totals(_ members: [ExpenseSnapshot]) -> [CurrencyCode: Decimal]
}
```
- **Interval:** from the start of the first selected bucket to the start of the bucket after the last, or the period end for the last bucket, half-open. The members are the matching expenses whose payment date lies inside it. With the same filters the plotted currency's member total equals the sum of the selected bar heights (Property 29).
- **Axis labels (14.8, 33.1, 33.2):** `AxisMarks(values: .stride(by: .day))` for day buckets and `.stride(by: .month)` for month buckets, so every bar has a label (`.dateTime.day()` or `.dateTime.month(.abbreviated)`). A `@ScaledMetric` minimum label width (about 28 points at the default size) gives the number of bars that fit. When the period has more bars than fit, the chart uses `.chartScrollableAxes(.horizontal)` with `.chartXVisibleDomain(length:)` set to that many buckets. `.chartScrollPosition(initialX:)` starts so that the bar containing now, or the last bar of a past period, is the rightmost visible bar.
- **Gestures (33.5, 33.6, 33.8; amended 2026-12-26):** a custom `.chartGesture` takes only taps (`SpatialTapGesture`) and maps the location to a bucket with `ChartProxy.value(atX:)`. `ChartSelection.afterTap(on:current:)` in ExpenseCore decides the result: with nothing selected, the tapped bar; a tap on a selected bar clears; with one bar selected, a tap on another bar selects the range between them; with a range selected, a tap outside it selects that one bar. Drags are left to the chart's horizontal scrolling and the list's vertical scrolling. The Simulator check of task 21.4 showed that a held drag (`LongPressGesture.sequenced(before: DragGesture)`) scrolled the chart instead of selecting, even with scrolling turned off once the hold was recognized, so the owner chose tap-then-tap. Selected bars use the tint and the others use 30 % opacity.
- **Activity placement (33.3, 33.4, 33.14):** the chart is the first row of the Activity `List`, above the day sections and below the Pending Inbox link. Its row has a fixed height that reserves the Selection_Chip line and a compact currency menu when more than one currency matches. Selecting, clearing or changing the plotted currency therefore never changes the row height or moves the rows below.
- **State:** `ActivityModel` owns `chartSelection: ChartSelection?` and `chartCurrency`. A new Filter_State query clears the selection (33.8). Rows are built from `MerchantSearch` applied to the members (33.9). The chip reads "Mon 14 Dec · 6 payments · €42.50 · $9.00", or "14–20 Dec" for a range, with an ✕ button.
- **Accessibility (33.13):** each bar is an accessibility element ("Monday 14 December, €42.50") with the actions Show payments, Extend selection to next and Clear selection, so a range can be built without dragging. Sectors and cumulative days get the same labels. Swift Charts' audio graph stays available.
- **Insights donut (33.11, 33.12):** a `SectorMark` donut per currency over the category rows, using the category colors, with `.chartAngleSelection(value:)`. The centre shows the selected category's name, total and share and a Show payments button. The rows below stay, because they carry the exact amounts and counts.
- **Drill-down route (Requirement 34):**
```swift
struct ActivityFocus: Hashable, Sendable {
    var period: ExpensePeriod?               // nil keeps the current period
    var cardID: FilterChoice<UUID> = .keep   // .keep, .all or .only(id)
    var categoryID: FilterChoice<UUID> = .keep
    var search: String? = nil
    var selection: ChartSelection? = nil
    var opensPendingInbox = false
}
// AppRoute gains .activity(ActivityFocus); the router selects the Activity tab and hands the focus to
// the shell, which applies it to the shared Filter_State and to ActivityModel, then scrolls to the top.
```
  Insights category rows and sectors, card rows (not Unknown card), merchant rows and bars, plus Home top categories and summaries, all build a focus. Uncategorized sets `opensPendingInbox`. Applying a focus clears the search and selection it does not set (34.8).

### Notification category actions (Requirement 35)
```swift
/// ExpenseCore: which categories a pending notification offers.
public struct CategoryActionPlanner: Sendable {
    public static let maximumActions = 3
    public func actions(for expense: ExpenseSnapshot, suggestion: UUID?, quickSet: [UUID],
                        activeCategoryIDs: Set<UUID>) -> [UUID]   // empty for amountless or duplicate
}
```
- **Planning:** the result is `[suggestion] + quickSet` with archived categories dropped and duplicates removed, cut to 3 entries (Property 31). An expense without `money`, or with `isPossibleDuplicate`, gets no category actions.
- **Registration:** `NotificationClient` builds one `UNNotificationCategory` per distinct action list. The identifier is `pending.actions.` plus the category UUIDs joined by `.`, and the actions are `assign.<categoryUUID>` buttons titled with the category name, then `choose` with `.foreground`. The client merges the new category into the registered set with bounded `getNotificationCategories`/`setNotificationCategories` calls and keeps at most 24: the new one first, then those a shown or waiting notification uses, then the rest (the system returns categories unordered, so "most recent" is approximated by "in use"). With App Lock on, the assign actions carry `.authenticationRequired`. `NotificationCentering` gains `registeredCategories()`, `setCategories(_:)` and `categoryIdentifiersInUse()`, and the fake center records them. The capture intent posts through `SessionFallbackNotifier`, which uses the open store's client, because the action source needs the store.
- **Handling:** the notification delegate receives `assign.<uuid>` in the background. It opens the store through `AppSession.shared`, checks that the expense still exists and is pending and that the category is active, and calls the notifying repository's `assign`, which removes the notification and syncs the badge. It calls the completion handler within the existing `answer(within:)` bounds. If the expense is gone or already filed, it does nothing. If the category became inactive, it posts the notification again with fresh actions. `choose` and the default tap open the picker as before (9.4).
- **Privacy:** identifiers and `userInfo` hold UUIDs only. Button titles are category names chosen by the user, and they are shown only on this device.

### Backup, restore and CSV export (Requirement 36)
```swift
/// ExpenseCore: the file format. Version 1 has expenses, categories, cards and quick sets;
/// budgets (17.5) and merchant rules (18.4) raise the version and older files restore with those empty.
public struct BackupDocument: Codable, Equatable, Sendable {
    public static let currentVersion = 1
    public var formatVersion: Int
    public var createdAt: Date
    public var appVersion: String
    public var categories: [CategorySnapshot]
    public var cards: [CardSnapshot]                 // with every alias
    public var quickSets: QuickSetState
    public var expenses: [ExpenseSnapshot]           // amounts as canonical text through DecimalCodec
}
public enum BackupIssue: Error, Equatable, Sendable {
    case unreadable, newerVersion(Int), duplicateID(UUID), invalidAmount(UUID), missingCategory(UUID),
         missingCard(UUID), missingBuiltIn(String), duplicateAlias(String), invalidQuickSet
}
public struct BackupCodec: Sendable {
    public func encode(_ document: BackupDocument) throws -> Data          // sorted keys, ISO 8601 dates
    public func decodeAndValidate(_ data: Data) -> Result<BackupDocument, BackupIssue>
}
public struct CSVExporter: Sendable {
    public func csv(expenses: [ExpenseSnapshot], categories: [UUID: String], cards: [UUID: String],
                    timeZone: TimeZone) -> String                           // RFC 4180, formula-safe
}
```
- **Validation** runs entirely in ExpenseCore before the store is touched. The checks: the version is supported (otherwise `.newerVersion`); IDs are unique; amounts are positive and canonical; every referenced category and card exists; every built-in key is present; `CardRegistry(cards:).hasUniqueAliases` holds; and `QuickSetPolicy().isValid` passes.
- **Dates (amended 2026-12-29, task 23.1):** each date is written as the `Double` seconds since 2001 that `Date` holds (`timeIntervalSinceReferenceDate`), as the shortest JSON number that reads back to the same value. A probe on Linux showed that ISO 8601 with fractional seconds truncates and parses back up to 1 ms off for about 65 % of dates, and that seconds since 1970 differ for about 2 in 100,000 after adding 978,307,200; the reference-date form restored 301,006 random and extreme dates exactly. Core Data stores dates as that same `Double`, so restore returns exactly the stored records (36.11). The CSV export stays human-readable with ISO 8601 and the UTC offset.
- **Restore:** `DataManaging` gains `snapshotAll() -> BackupDocument` and `restore(_ document: BackupDocument, at:) -> DestructiveReceipt`. Restore runs in one `run` transaction: it deletes like `resetAllData`, then inserts the file's records. `DestructiveActionCoordinator.restore(_:)` then applies the reset side effects: pending and budget notifications are removed, the badge is recomputed and the filters follow. Preferences are not in the file and are kept.
- **UI (Data management, section "Backup"):**
  - Create backup uses `.fileExporter` with a `FileDocument` wrapper and a default name `TapSpend-backup-2026-12-26.json`. A successful save records `lastBackupAt` in `AppPreferences`.
  - Restore uses `.fileImporter` for `.json`, validates, then shows a confirmation dialog with the counts.
  - Export payments uses `.fileExporter` for a `.commaSeparatedText` document named `TapSpend-payments-2026-12-26.csv`.
  - Nothing is uploaded and no temporary file is kept after the exporter closes.
- **CSV columns:** `date,amount,currency,merchant,category,card,note,source,pending`. The date is ISO 8601 with the UTC offset of the device time zone. The amount is canonical (`12.50`), and `pending` is `yes` or `no`. A cell starting with `=`, `+`, `-` or `@` gets a leading apostrophe, and fields with commas, quotes or line breaks are quoted with doubled quotes.

### Budgets (Requirement 31)

```swift
public enum BudgetScope: Hashable, Codable, Sendable { case overall, category(UUID) }
public enum BudgetPeriodKind: String, Codable, CaseIterable, Sendable { case day, week, month, year }

public struct BudgetLimitRevision: Hashable, Sendable {
    public let limit: Decimal               // > 0
    public let effectiveAt: Date            // when the user saved it
}

public struct Budget: Identifiable, Hashable, Sendable {
    public let id: UUID
    public let scope: BudgetScope
    public let periodKind: BudgetPeriodKind
    public let currency: CurrencyCode
    public let createdAt: Date
    public var revisions: [BudgetLimitRevision]   // nonempty, ascending; first at createdAt
    public var notifiesAtLimit: Bool               // false on creation
    public var lastNotifiedPeriodStart: Date?
}

public struct BudgetEvaluation: Hashable, Sendable {
    public let budgetID: UUID
    public let interval: DateInterval
    public let limit: Decimal
    public let spent: Decimal
    public var remaining: Decimal { max(limit - spent, 0) }
    public var overLimit: Decimal { max(spent - limit, 0) }
}

public struct BudgetEvaluator: Sendable {
    public func periods(of budget: Budget, through now: Date, calendar: Calendar) -> [DateInterval]
    public func evaluate(_ budget: Budget, expenses: [ExpenseSnapshot],
                         through now: Date, calendar: Calendar) -> [BudgetEvaluation]
    public func current(_ budget: Budget, expenses: [ExpenseSnapshot],
                        now: Date, calendar: Calendar) -> BudgetEvaluation
    public func limitNotificationDue(_ budget: Budget, current: BudgetEvaluation) -> Bool
}
```

**One recurring definition.** A Budget is stored once and never copied per period. `periods` maps the kind to the Period_Resolver's "this" period (`.today`, `.thisWeek`, `.thisMonth`, `.thisYear`) evaluated at an instant. The first period is the one containing `createdAt`. Each next period is the one containing the previous period's end, until the period containing `now`. The device calendar, first weekday and time zone therefore apply, and daylight-saving days are handled as in Property 12.

**Editing and past periods.** Only the limit and the notification setting can change. Scope, period kind and currency are fixed; changing them means creating a new Budget. Saving a new limit at time `t` appends a revision with `effectiveAt = t`, or replaces the last revision when it was made in the same Budget_Period, so storage grows by at most one row per edited period. A period `P` uses the limit of the last revision with `effectiveAt < P.end`. An edit therefore changes the current period and all later ones, and every period that ended before the edit keeps the limit it had. The spent amount of every period, past or current, is recomputed from the expenses now in the store ("history-based"). Editing or deleting an old payment therefore updates the past evaluation, while the past limit stays the same.

**Spent amount.** `spent` is `InsightsAggregator.aggregate(expenses, query: InsightsQuery(interval, cardID: nil, categoryID: scope.categoryID), calendar).total(for: currency) ?? 0`. Reusing the aggregator keeps budget progress and Insights totals identical. The semantics follow from it: an overall budget includes pending payments that have an amount, a category budget includes only that category, and other currencies are ignored without conversion.

**Display.** Home and Insights show each Budget's current evaluation read-only: a `Gauge` with `.accessoryCircularCapacity` style on Home, and a `ProgressView(value:total:)` bar with spent, limit and remaining (or "over by") on Insights. Tapping one switches to the Settings tab and pushes that Budget on the Budgets page. The Budgets page is the only editor: a list, an add sheet (scope, period kind, currency defaulting to the Default_Currency, limit, notification switch that starts off), a detail page with the limit and notification switch and the last 12 evaluations, and delete with confirmation. A category Budget whose category is archived shows an "Archived" label and is still evaluated.

**Notifications.** `BudgetAlertCoordinator` runs after `session.dataDidChange()` and on app activation; there is no background task. For each Budget with `notifiesAtLimit`, it evaluates the current period. When `spent ≥ limit` and `lastNotifiedPeriodStart != current.interval.start`, it posts one notification with identifier `budget.<uuid>.<period start ISO date>`, `interruptionLevel = .passive` and no sound, then stores `lastNotifiedPeriodStart`. This allows at most one notification per Budget and period, even if the limit is later lowered or spending continues. Denied permission skips posting silently. Deleting a Budget removes its delivered notifications.

### Merchant rules (Requirement 30)

```swift
public struct MerchantRule: Identifiable, Hashable, Sendable {
    public let id: UUID
    public var merchant: String               // display text
    public let normalizedMerchant: String     // unique key
    public var categoryID: UUID
    public let createdAt: Date
    public var modifiedAt: Date
}

public struct MerchantRuleMatcher: Sendable {
    /// The category a capture is filed into automatically, or nil when it stays pending.
    public func autoCategory(for capture: ExpenseSnapshot, rule: MerchantRule?,
                             activeCategoryIDs: Set<UUID>) -> UUID?
    /// The picker suggestion: an active rule category wins over the history suggestion.
    public func suggestion(rule: MerchantRule?, history: UUID?, activeCategoryIDs: Set<UUID>) -> UUID?
}
```

- `autoCategory` returns the rule's category only when the rule exists, its category is active, the capture has a valid `money` and the capture is not a possible duplicate. Otherwise it returns nil.
- The capture transaction looks up at most one rule by the indexed, unique `normalizedMerchant`. It does not load all rules and runs no background work. When a category is returned, the transaction sets `categoryID` and `categorizedAt` and reports `filedByRuleCategoryID` in the receipt. The coordinator then skips the picker and the notification and returns the dialog "€12.40 at Lidl filed as Groceries". The badge is unaffected because the payment is not pending.
- Rules apply only to automated captures saved after the rule exists. Manual expenses, existing expenses and the picker's history suggestion are unchanged. Deleting a rule leaves the categories it assigned earlier in place.
- **Archived category:** the rule stays stored but is inactive. Captures stay pending, the picker uses the history suggestion, and the Merchant rules page shows "Inactive: category archived" with actions to pick another active category or delete the rule. Restoring the category makes the rule active again without any change to the rule itself.
- **Creating a rule from the picker:** while the payment has a merchant and no rule exists, the picker shows an "Always file ‹merchant› here" `Toggle`, off for every payment. If it is on when the user taps a category, `assign(categoryID:to:createRule:)` stores the assignment and the rule in one transaction. When a rule exists, the picker shows "Rule: ‹category›" read-only, with a link that switches to Settings › Merchant rules. The picker therefore never edits a rule.
- The Merchant rules page is the only editor: list, add sheet (merchant text and active category, with duplicate validation that links to the existing rule), change category, swipe to delete.

`PickerReducer` keeps its explicit-only rule: no reducer action except `choose(categoryID:)` sets a category. Property 9 is amended to cover rule filing at capture time.

## Information Architecture and Single Source of Truth

This section maps every setting and entity to its one Owning_Screen (Requirement 26). Other screens show values read-only or link to the owner.

```mermaid
flowchart TB
    Tabs[Tab bar] --> Home
    Tabs --> Activity
    Tabs --> Insights
    Tabs --> Settings
    Home --> Inbox[Pending Inbox]
    Activity --> Inbox
    Inbox --> Picker[Category Picker full-screen cover]
    Home --> Editor[Expense editor sheet]
    Activity --> Editor
    Insights -. drill-down .-> Activity
    Home -. drill-down .-> Activity
    Settings --> Categories
    Settings --> Quick[Quick categories]
    Settings --> Cards
    Settings --> Currency
    Settings --> Budgets
    Settings --> Rules[Merchant rules]
    Settings --> Guide[Automation guide]
    Settings --> Lock[App Lock]
    Settings --> Data[Data management]
    Settings --> About[About and signing]
    Data -. link .-> Cards
    Home -. budget link .-> Budgets
    Insights -. budget link .-> Budgets
    Picker -. rule link .-> Rules
```

### Tabs

- **Home:** setup reminder, empty-capture warning, reinstall reminder and pending banner when their conditions hold. Below them come the This month total per currency with the difference from Last month, the top 3 categories, budget progress (read-only, linking to Budgets), and the 5 most recent payments with "See all" switching to Activity. The toolbar has "+" for Add expense.
- **Activity:** Filter Row, a sectioned history `List` by day, merchant search, swipe actions (Change category, Delete), and a Pending Inbox link when payments are pending. Above the day sections, a Bucket_Chart whose bars select payments (one bar, or a held-and-dragged range) with the Selection_Chip. The toolbar has "+". Selecting a row opens the expense editor, and selecting a pending row opens the picker.
- **Insights:** Filter Row, then per-currency totals, charts and category and card breakdowns (reused from tasks 9.2 and 9.3), top merchants, average per day, budget progress (read-only), and per currency either the pace section with its cumulative chart (Current_Period) or the change from the preceding period (other periods). A category donut and the Bucket_Chart drill down to Activity.
- **Settings:** groups for Spending (Categories, Quick categories, Cards, Currency), Planning (Budgets, Merchant rules), Capture (Automation guide with the last capture time), Privacy (App Lock), Data (Data management) and About (Signing_Expiry and version).

`AppRouter` gains a `selectedTab`. `.settings` routes select the Settings tab instead of presenting a sheet, and `.budget(id)` and `.merchantRules` routes select Settings and push the page. The picker remains a full-screen cover over the `TabView`, so it appears over whichever tab is selected and returns there on close. On launch after onboarding, Home is selected. Each tab owns its `NavigationStack` path, so switching tabs keeps each tab's position.

### Mapping of the existing Overview pieces

| Existing piece (task) | New place |
|---|---|
| `OverviewFilterModel`, `PeriodChoice`, `CustomRangeSheet` (9.1) | Shared Filter_State behind the Filter Row on Activity and Insights |
| `InsightsSectionView`, `InsightsRows` (9.2) | Insights tab |
| `InsightsChartView` (9.3) | Replaced by `BucketChartView` on Insights and Activity (2026-12-26) |
| `InsightsPresenter+History`, `HistoryRowView` (9.3) | Activity `List` sections and rows |
| `InsightsEmptyView` (9.3) | Activity and Insights empty states |
| Live observation and launch defaults (9.4) | Unchanged; owned by the shell's shared Filter_State |
| `SetupReminderBanner`, `PendingBannerView`, `PendingInboxScreen` (7.2, 8.5) | Home banners; Pending Inbox pushed from Home and Activity |
| Signing reminder and expiry row (9.7) | Home reinstall reminder; Settings › About |

### Ownership map

| Setting or entity | Owning_Screen | Shown read-only or linked from |
|---|---|---|
| Expense fields (amount, currency, merchant, card, date, note) | Expense editor sheet | Home recent list, Activity rows, Insights aggregates |
| Expense category | Category assignment command, used by the picker (pending), the editor and the Activity swipe action | Activity rows, Insights breakdowns |
| Pending triage (Skip, Discard, missing amount and card) | Category Picker | Home banner, Pending Inbox, Activity link |
| Categories (name, symbol, color, archive) | Settings › Categories | Picker tiles, filter menu, breakdowns, budgets, rules |
| Default and per-card quick sets | Settings › Quick categories (onboarding embeds the same editor once) | Card detail shows "Custom" or "Default" with a link |
| Cards (display name, color, merge, delete) | Settings › Cards | Picker capsule, filter menu, card breakdown, Data management link |
| Card aliases | Created by payments; changed only by merge on Settings › Cards | Card list and detail |
| Default currency | Settings › Currency | Manual form default, new-budget default |
| Budgets (limit, notification, delete) | Settings › Budgets | Home and Insights progress, Insights pace section |
| Merchant rules | Settings › Merchant rules | Picker "Rule: ‹category›" with a link |
| Automation (external, in Shortcuts) | Settings › Automation guide (same component in onboarding) | Home setup reminder and empty-capture warning link to it |
| Last capture time and Empty_Capture status | Derived from captures; shown in Settings › Automation guide | Home warning |
| App Lock | Settings › App Lock (onboarding embeds the same toggle once) | none |
| Signing_Expiry | Derived from the profile; shown in Settings › About | Home reinstall reminder |
| Filter_State (period, card, category) | One shared model, edited through the Filter Row on Activity and Insights | Capsule labels |
| Bulk deletion and Reset all data | Settings › Data management | none |
| Backups, restore and CSV export | Settings › Data management | none |
| Chart_Selection | Activity Bucket_Chart (temporary) | Selection_Chip |

The expense category appears three times because assigning a category is a quick action on one field, not a configuration. All three paths call the same `assign` command, and none of them edits categories themselves.

### Visual system
All tabs share one style: `.largeTitle` navigation titles, the Text_Roles below for every text (amended 2026-12-29; it replaces "monospaced-digit `.title` amounts for totals, `.headline` section headers"), semantic colors, the existing category and card color tokens, SF Symbols, and the iOS 26 system materials provided by the tab bar and navigation bars. Content materials are used only for small, fixed-size elements. Visual variety comes from content type, as in common personal finance apps: a large total with a change chip, a compact category ranking with colored icons, ring or bar budget progress, Swift Charts bars, and plain lists for history. There is no custom chrome.
### Text roles (Requirement 37)
Apple's guidance is to build hierarchy from the built-in text styles, adjusting weight, size and color, to keep few typefaces, and to keep the relative hierarchy when the text size changes ([Typography](https://developer.apple.com/design/human-interface-guidelines/typography)). Finance interfaces add two rules: amounts use tabular (monospaced) digits so they line up, and a status or change never relies on color alone. TapSpend therefore uses SF Pro for words and SF Pro Rounded for money and figures, which gives numbers their own look without a third typeface. (Content was rephrased for compliance with licensing restrictions.)

| Text_Role | Text style and weight | Design | Level | Used for |
|---|---|---|---|---|
| Section_Title | `.title3`, bold | default | primary | Card titles on Home and Insights: Spending pace, Daily spending, By category, Recent payments |
| Eyebrow | `.caption`, semibold, uppercased with `textCase(.uppercase)` | default | secondary | The line above a Hero_Amount: currency code, "This month" |
| Hero_Amount | `.largeTitle`, bold; the picker uses a size scaled relative to `.largeTitle` | rounded, monospaced digits | primary | A card's total, the picker's amount |
| Key_Figure | `.title3`, semibold | rounded, monospaced digits | primary | Spent so far, Projected, Average per day, Previous period |
| Figure_Label | `.subheadline`, regular | default | secondary | The label above or beside a Key_Figure |
| Row_Title | `.headline` (body size, semibold) | default | primary | Merchant, category, card or setting name in a row |
| Row_Detail | `.subheadline`, regular | default | secondary | Category and card, count of payments, date |
| Row_Amount | `.body`, semibold | rounded, monospaced digits | primary | The trailing amount of a row |
| Row_Meta | `.footnote`, regular, monospaced digits | default | secondary | Time, percentage, rank |
| Body | `.body`, regular | default | primary | Sentences in guides, dialogs and forms |
| Hint | `.footnote`, regular | default | secondary | Chart hints, section footers, empty-state notes |
| Status | `.subheadline`, semibold, with an SF Symbol | default | words primary, symbol in the warning tone (orange) | Amount needs review, Possible duplicate |
| Change_Badge | `.subheadline`, semibold, with `arrow.up.right`, `arrow.down.right` or `equal` | rounded, monospaced digits | words primary; arrow in the tone on a 15 % tint of the tone, in a rounded rectangle that looks like a capsule on one line | Comparisons with a previous period |
| Link | the role it sits in, semibold | default | tint | See all, Show payments, links to an Owning_Screen |
| Chart_Label | `.caption`, monospaced digits | default | secondary | Axis labels and chart annotations |
| Step_Number | `.subheadline`, bold, in a tinted circle | rounded | white on tint | Step numbers in the Automation_Guide and onboarding |
| Control_Label | `.subheadline`, semibold | default | primary, or red for a blocking error | Picker tiles, banner titles, the selection chip and other short control captions (added in task 25.5) |
| Screen_Title | `.largeTitle`, bold | default | primary | The title of an onboarding step, which has no navigation bar (added in task 25.6) |

Validation messages that block saving use the Hint role at a red level (`TextLevel.error`), with the words naming the problem. A size scaled with `@ScaledMetric` relative to a role's text style, such as the picker's 60-point amount, uses `TextRole.font(scaledSize:)`.

Rules:
- **Emphasis by size or weight first.** Two roles shown together differ in size or weight; color is a third cue, never the only one (37.2).
- **One hero per card.** A Home or Insights card has one Hero_Amount; its other numbers are Key_Figures under Figure_Labels, laid out as a two-column grid that becomes one column at accessibility sizes (37.5, 37.14). A card section uses at most five roles and a row at most four (37.16).
- **Tones.** Orange or green text on a light background falls well below the 4.5:1 contrast that text needs, so the tone colors only the arrow, the warning symbol and the capsule, and the words stay primary (screenshot review in task 25.7). More spending: `.orange` with an up arrow. Less spending: `.green` with a down arrow. Same: `.secondary` with an equals sign. The words ("€12.00 more than last month") stay in the badge's accessibility label, so the meaning never depends on the color (37.6, 37.15).
- **Emphasized instructions.** The Automation_Guide's strings mark control and field names with Markdown `**…**`; `Text` renders them in semibold, and VoiceOver reads them as plain words (37.12).
- **Large text.** Roles keep their order of prominence at every size. Labels wrap; only Hero_Amounts and Key_Figures stay on one line with `minimumScaleFactor(0.5)` (37.14). Bold Text comes for free because every role is a text style.
- **Motion.** Figures use `.contentTransition(.numericText())` inside a value-keyed animation, which is skipped while Reduce Motion is on (37.18).
- **Lists and forms.** Settings, Data management and the forms keep the native grouped `List` section headers and footers; their row titles and details use Row_Title and Row_Detail only where a row has two lines (37.7).

```swift
/// TapSpendApp/Style/TextRole.swift: every Text_Role, built only from text styles (37.1, 37.17).
enum TextRole: CaseIterable, Sendable {
    case sectionTitle, eyebrow, heroAmount, keyFigure, figureLabel, rowTitle, rowDetail, rowAmount, rowMeta
    case body, hint, status, changeBadge, link, chartLabel, stepNumber
    var textStyle: Font.TextStyle { get }
    var weight: Font.Weight { get }
    var design: Font.Design { get }      // .rounded for money and figures
    var monospacedDigits: Bool { get }
    var level: TextLevel { get }         // primary, secondary, tint, warning, positive
}
extension View { func textRole(_ role: TextRole) -> some View }

/// ExpenseCore: the direction of a comparison, from the exact difference (37.6).
public enum ChangeDirection: Sendable, Equatable {
    case more, less, same
    public init(difference: Decimal)
}
/// App: a label and its value, and a comparison, as the presenters hand them to the views (37.4, 37.6).
struct FigureText: Equatable { let label: String; let value: String; var accessibilityLabel: String { get } }
struct ChangeText: Equatable { let direction: ChangeDirection; let text: String }
```

Components in `TapSpendApp/Style/`: `AmountText` (a formatted amount in an amount role), `FigureView` (Figure_Label above a Key_Figure, one accessibility element "label, value"), `ChangeBadge` (`ChangeText` as the badge), `StepBadge` (a Step_Number circle) and `SectionTitle`. `PaymentAmountText`, `PaymentMerchantText` and the picker header move onto these roles.

Presenter changes: `HomeSummary.changeText`, `InsightsExtras` change lines and the pace comparisons become `ChangeText`; `InsightsPaceText` spent, projection, previous and average become `FigureText`. The localized strings split into label keys (for example `insights.pace.spent.label` = "Spent so far") and value formatting, and the `catalogKeys` lists follow.

Guard: `scripts/ci/check-text-roles.sh` fails when a file under `TapSpendApp/` outside `Style/` calls `.font(`, `.fontWeight(` or `.system(size:`, except the listed SF Symbol illustrations (category icons and the onboarding pictures) in `scripts/ci/text-role-allowlist.txt`. `core.yml` runs it, and `scripts/tests/check-text-roles.test.sh` tests it.


## Data Models

### Core Data records

| Record | Important fields | Constraints and behavior |
|---|---|---|
| `ExpenseRecord` | `id`, `amountCanonical?`, `currencyCode?`, `rawAmountText?`, `merchant?`, `normalizedMerchant?`, `walletLabel?`, `paymentDate`, `createdAt`, `modifiedAt`, `categorizedAt?`, `source`, `cardID?`, `categoryID?`, `possibleDuplicate` | UUID unique; amount and currency are both present or both absent; manual records require amount and category; indexed by payment date, category ID, card ID and normalized merchant. |
| `CategoryRecord` | `id`, `builtInKey?`, `nameOverride?`, `customName?`, `symbolName`, `colorToken`, `isArchived`, `createdAt`, `modifiedAt` | Stable IDs for built-ins; effective active name unique after category normalization; archived records remain resolvable by historical expenses. |
| `CardRecord` | `id`, `walletName`, `normalizedWalletName`, `displayName`, `colorToken`, `createdAt`, `modifiedAt` | Normalized Wallet name unique and immutable unless explicitly edited through validated settings. |
| `QuickSetRecord` | `id`, `cardID?`, `createdAt`, `modifiedAt` | Exactly one record with nil card ID is the default; at most one per card. |
| `QuickSetEntryRecord` | `id`, `setID`, `categoryID`, `position`, `modifiedAt` | Unique `(setID, categoryID)` and `(setID, position)`; positions are compacted after mutation. |

Foreign keys are UUIDs rather than managed-object references. Repository queries resolve them into snapshots, which prevents managed objects from escaping their contexts and keeps records easy to sync in a later version. A launch-time integrity check after migrations removes dangling quick entries, deletes empty card sets, preserves archived category references on expenses and never permits an empty default set.

### Records added on 2026-12-20

| Record | Important fields | Constraints and behavior |
|---|---|---|
| `CardAliasRecord` | `id`, `cardID`, `walletName`, `normalizedWalletName`, `createdAt` | `normalizedWalletName` unique across all cards (the matching key); indexed by `cardID`; every card has at least one alias. |
| `CardRecord` (amended) | `walletName` and `normalizedWalletName` stay as the card's original Wallet name | The original name is always also one of the card's aliases, since aliases move only with a merge and the source card is deleted. The existing unique constraint therefore still holds and needs no change. Matching reads only `CardAliasRecord`. |
| `MerchantRuleRecord` | `id`, `merchant`, `normalizedMerchant`, `categoryID`, `createdAt`, `modifiedAt` | `normalizedMerchant` unique and indexed; the category reference survives archiving. |
| `BudgetRecord` | `id`, `scopeKind`, `categoryID?`, `periodKind`, `currencyCode`, `notifiesAtLimit`, `lastNotifiedPeriodStart?`, `createdAt`, `modifiedAt` | `(scopeKind, categoryID, periodKind, currencyCode)` unique, enforced by the repository because SQLite treats nil values as distinct; scope, kind and currency immutable after insert. |
| `BudgetLimitRecord` | `id`, `budgetID`, `limitCanonical`, `effectiveAt` | At least one per budget; at most one per Budget_Period, because an edit within the same period replaces it; deleted with the budget. |

The store moves to model version 2 with lightweight migration, which only adds entities. A one-time, idempotent repair step then inserts one `CardAliasRecord` for every card that has none, copying its `walletName`. The new records use UUID foreign keys like the existing ones. The integrity check also deletes alias, rule and budget records that point at missing cards or budgets.

New repository and preference surface:

- `capture` returns `completeness` and `filedByRuleCategoryID?` in its receipt.
- `assign(categoryID:to:createRule:at:)` and `mergeCard(_:into:at:)` are added.
- The `DataManaging` commands, budget commands and rule commands are added.
- `recent(limit:)` returns the newest payments for Home.
- The preference `tapspend.lastAutomatedCapture.wasEmpty` holds the Empty_Capture status.

### Canonical money encoding

`DecimalCodec` serializes a normalized, non-exponent base-10 string with no locale separators. Decoding requires a complete parse and positive value for expenses. Storing this string in Core Data means persistence never introduces binary floating-point drift.

### Store configuration

The SQLite store resides in the app's Application Support directory and enables lightweight migration. The App Intent and the UI run in the same app process and share one persistent container, so no cross-process history tracking is needed. Store files use `completeUntilFirstUserAuthentication`, allowing a capture after the first unlock following a restart while protecting data before that unlock. The main app owns migrations; capture code returns a localized persistence failure if the store cannot open rather than presenting an unsaved picker.

## Deferred: iCloud Sync

iCloud sync is out of scope for v1. When it is added, it will need the paid Apple Developer Program, an iCloud container identifier chosen once, and a sync engine evaluated at that time (`NSPersistentCloudKitContainer` or `CKSyncEngine`). If widgets or other extensions are added, the store will move to an App Group container through a one-time copy migration. The v1 model keeps stable UUIDs and modification timestamps to make both changes straightforward.

## Error Handling

| Condition | Behavior |
|---|---|
| Missing or malformed captured amount | Persist the raw text with no `Money`, show “Amount needs review,” and require a valid amount before categorization. |
| Missing merchant or card | Persist nil and show localized placeholders; offer card selection in the picker. |
| Duplicate-looking capture | Persist normally, mark as possible duplicate and show a warning with Discard; never auto-delete. |
| Core Data save failure | Return a localized intent error, do not attempt foreground presentation, and log only non-financial diagnostic metadata with `OSLog` privacy redaction. |
| Foreground continuation unavailable/fails | Keep the committed record and post its local notification. |
| Notification permission denied | Keep the record in Pending Inbox and show the Home pending count; do not repeatedly prompt. |
| Stale notification ID | Open Home without creating or mutating data. |
| Invalid category/card/quick-set edit | Keep the prior state and show a field-level validation message. |
| Reversed custom dates | Keep the previous valid period and show validation. |
| Cancelled/failed biometric authentication | Keep the privacy cover and offer Retry. |
| Store migration/open failure | Show a blocking recovery screen with Retry; never silently delete the user's store. |
| Empty_Capture (no amount, merchant or card) | Persist the pending payment as usual, record the Empty_Capture status and show the Home warning that links to the guide. |
| Unreadable amount text | Persist the raw text; the picker shows "Wallet sent: ‹text›" next to the amount editor. |
| Merge with the same card or a missing card | Reject with a validation message; nothing changes. |
| Destructive command save failure | Roll back the transaction, run no notification, badge or filter side effect, and show an alert with Retry. |
| Reset confirmation text differs from `RESET` | Keep the destructive button disabled. |
| Duplicate merchant rule or budget | Reject with a field message; the rule message links to the existing rule. |
| Budget limit not greater than zero | Keep the form open with a validation message. |
| Merchant rule whose category is archived | Treat the rule as inactive: captures stay pending, and Settings marks the rule with fix actions. |
| Budget notification permission denied | Keep showing progress; skip the notification without prompting. |
| Spending pace for a past or custom period | Hide the pace section and show the whole-period comparison (27.16). |
| Category_Action for a filed or deleted payment | Change nothing. |
| Category_Action for an archived category | Keep the payment pending and post its notification again with current actions. |
| Backup file that fails validation | Change nothing and show the `BackupIssue` as a message; a newer format version says to update the app. |
| Restore save failure | Roll back, run no side effect and show an alert with Retry. |
| Chart gesture inside the scrolling list | A tap selects, hold-and-drag selects a range, a swipe scrolls; VoiceOver uses the bar actions. |
| Merchant search with no match | Show `ContentUnavailableView.search` for the search text. |

Errors shown to users are localized and actionable. Logs use category names and error codes only; amounts, merchants, notes, card names and category names are private.

## Privacy and Resource Use

- `PrivacyInfo.xcprivacy` declares no tracking and no analytics collection.
- No location, contacts, photos, camera or microphone usage descriptions are present.
- No `UIBackgroundModes` entry is declared.
- The app requests no entitlement beyond what a free Apple ID can sign.
- There are no timers, polling loops, background refresh tasks or network sessions.
- App Intent execution and notification handling are bounded event-driven work.
- Runtime dependencies are Apple frameworks plus the local `ExpenseCore` module.
- App-switcher snapshots are covered whenever App Lock is enabled and the scene is not active.
- All user-facing strings, accessibility labels, intent dialogs and notification text live in `Localizable.xcstrings`.

## Build, Test, Install and Cleanup Tooling

### Continuous integration

- `core.yml` runs on an Ubuntu 24.04 runner inside the official Swift 6.4 container and executes `swift build` and `swift test` for `ExpenseCore` and `DevEnvironmentCore`.
- `ios.yml` runs on GitHub's `xcode-27` macOS runner, whose image includes Xcode 27 and the iOS Simulator. It downloads XcodeGen 2.49.1 with a verified checksum, generates the project, runs unit and UI tests in an iOS 27 Simulator, exports UI-test screenshots from the result bundle, builds an unsigned `iphoneos` app with code signing disabled, and uploads `TapSpend-unsigned.ipa` plus a zipped Simulator build.
- Workflows run only on pushes to `main` and manual `workflow_dispatch` events. Path filters keep documentation-only pushes from consuming macOS runner time.
- Every third-party action is pinned to a full commit SHA. Containers and downloaded tools are pinned to immutable versions or digests; downloaded binaries must pass a checked-in SHA-256 before execution.
- `scripts/repo-safety-check.sh` enumerates tracked files and workflow expressions. It fails with the offending path when it finds credentials, provisioning profiles, certificates, IPA/app archives, `.dev-env`, `install-kit`, expense databases, repository-secret references or nondeterministic personal fixtures.
- The public repository uses standard GitHub-hosted runners at no charge. No signing certificate, Apple ID, provisioning profile or repository secret enters CI.

GitHub's current Xcode 27 runner is documented in the [runner-images announcement](https://github.com/actions/runner-images/issues/15397). External documentation is summarized and rephrased for licensing compliance.

### Installing and refreshing TapSpend on the iPhone

During development, `scripts/install-on-iphone.sh` can download the latest successful `TapSpend-unsigned.ipa` artifact using the GitHub CLI. It then invokes the pinned xtool AppImage, which signs the app with the saved free Apple ID login and installs it through `usbmuxd` over the original USB cable. The workflow follows [xtool's Linux installation guidance](https://github.com/xtool-org/xtool/blob/main/Documentation/xtool.docc/Installation-Linux.md).

*xtool pin (amended 2026-12-20):* xtool 1.24.0 was pinned first. The pin now points to an AppImage built from the official xtool commit that contains the anisette fix (pull request 539), verified by its SHA-256 checksum. The script checks the pinned commit build instead of the 1.24.0 version string. That build reads the anisette server from `XTL_OMNISETTE_URL`, which defaults to `ani.sidestore.io`. The script passes the variable through unchanged and never stores it. The checked-in pin records the commit SHA, the download URL and the checksum. It is replaced by the next official xtool release that contains the fix. The parallel installer change owns `scripts/`; this design only fixes the behavior.

Before installation, the script verifies that exactly one paired, unlocked and trusted iPhone is visible; that its iOS version is at least 26; that the IPA source bundle ID equals `com.ppetrov.tapspend`; and that `xtool auth` is usable. It never accepts an Apple password as a command-line argument or stores credentials. xtool adds an account-specific prefix to free-account bundle identifiers; using the same saved xtool login and source bundle ID keeps the effective signed bundle ID stable. An early two-build reinstall smoke test writes a sentinel expense before the second install and confirms that iOS retained the application container.

A free provisioning profile expires after seven days. The app reads that profile and warns at 48 and 24 hours as described above. The refresh procedure is intentionally simple: connect and unlock the iPhone, then run `install-kit/install-on-iphone.sh`. No jailbreak, macOS VM, local iPhone emulator or paid Apple membership is used.

### Install Kit

`scripts/prepare-install-kit.sh` atomically creates the Git-ignored `install-kit/` only after verifying:

- the pinned xtool AppImage (the official-commit build with the anisette fix, see above) and its checked-in checksum,
- the latest tested `TapSpend-unsigned.ipa` and its SHA-256,
- a standalone install script that defaults to the local IPA and never requires `gh`, Swift or GitHub access; xtool still needs Internet access to Apple's signing services,
- a text file recording source bundle ID, commit SHA, build date and checksums,
- concise USB, Developer Mode, trust and weekly-refresh instructions.

The kit contains no Apple credential. xtool's login remains in `~/.config/xtool` and `usbmuxd` remains installed. The kit is tested from an isolated `PATH` that omits Swift and GitHub CLI before cleanup is allowed.

### Development setup and final cleanup

`scripts/dev-setup.sh` is idempotent. It records the pre-action state and retention policy of Swiftly/Swift, their required APT libraries, GitHub CLI/login, VS Code/Swift extension, `libimobiledevice-utils`, `usbmuxd`, xtool/login, caches and shell-profile additions. GitHub, editor and iPhone-install tooling is protected; only Swift-specific development items are removable. The script installs user-space tools only after checksum verification and prints one explicit sudo command for missing system packages. It never installs an iOS emulator; Simulator use is confined to the disposable GitHub runner.

`scripts/dev-cleanup.sh` defaults to dry-run. The real cleanup occurs only in the final task after all builds and device tests pass and the Install Kit passes its isolated reinstall check. `--apply` preserves the project, `.git`, Install Kit, GitHub CLI/login, VS Code/Swift extension, libimobiledevice utilities, xtool/login and usbmuxd, while removing only project-added Swift toolchains, swiftly and its exact `.profile` block, Swift APT libraries, SwiftPM caches and project build output. It reports removals, skips and failures. Afterward, a final USB reinstall from the retained kit proves the personal-use workflow still works.

### Automatic execution and Git protocol

The user explicitly authorizes the implementation run to commit each completed leaf task and push it directly to `main`. For each leaf task, the executor:

1. changes only the files required by that task;
2. runs the narrowest local validation available;
3. updates the task status and any PBT status;
4. stages explicit file paths, creates a commit named `task <id>: <summary>`, and pushes `main`;
5. watches the triggered GitHub Actions run when the task affects a workflow path, fixes failures in a new commit, and does not mark the task complete until required checks pass.

Generated projects, build artifacts, credentials, local manifests, Install Kit contents and personal test data are never committed. The approved spec is committed because the user explicitly chose to publish it.

### Viewing the app without a Mac

- CI UI tests capture every screen with deterministic demo data and upload screenshots from each workflow run.
- The zipped Simulator build may optionally be uploaded manually to a browser-based cloud simulator, but that transmits the build to a third party and is not required by the plan.
- The connected physical iPhone is the only environment that can validate the Wallet Transaction automation.

## Correctness Properties

Testing uses Swift Testing plus test-only [`swift-property-based`](https://github.com/x-sheep/swift-property-based) pinned exactly to `2.1.0`. Every property runs at least 100 generated cases; parser and aggregation properties run 500. Fixed seeds from failures are committed as regression tests.

### Property 1: Category validation invariant

For every generated category name and every active category collection, validation accepts a proposed name if and only if its trimmed grapheme count is 1 through 30 and no other active effective name is equal under case-insensitive comparison; every rejected mutation leaves the collection unchanged.

**Validates: Requirements 2.3, 2.4**

### Property 2: Quick-set state-machine invariant

For every valid initial quick-set state and every generated sequence of add, remove, reorder, archive and reset commands, every accepted resulting set contains only distinct active category IDs, every retained set contains 1 through 7 IDs, the default set is never empty, reordering preserves membership, archiving removes the category from all sets, and a card set that becomes empty is deleted; every rejected command leaves state unchanged.

**Validates: Requirements 3.1, 3.2, 3.3, 3.4, 3.6, 3.7, 4.4, 4.6**

### Property 3: Quick-category resolution

For every valid quick-set state and optional card ID, resolving categories returns that card's ordered override exactly when one exists and otherwise returns the ordered default set.

**Validates: Requirements 4.1, 4.2, 4.3**

### Property 4: Amount parser round trip

For every supported currency, positive amount whose scale does not exceed that currency's fraction digits, and Supported_Amount_Style, parsing the generated textual representation returns exactly the original `Decimal` and currency; omitting the indicator returns the supplied default currency without changing the amount.

**Validates: Requirements 7.1, 7.2, 7.4, 7.5, 7.10**

### Property 5: Invalid amount rejection

For every generated digit-free text, non-positive amount representation, or text containing indicators for two distinct currencies, the Amount Parser returns failure and never returns a `Money` value.

**Validates: Requirements 7.7, 7.8, 7.9**

### Property 6: Wallet and merchant normalization

For every Unicode name and every variant produced by adding surrounding whitespace, expanding internal whitespace, changing case or replacing letters with canonically diacritic-equivalent forms, wallet/merchant normalization yields the same value and normalizing that result again is idempotent; a card registry accepts at most one card for all such equivalent Wallet names.

**Validates: Requirements 8.3, 8.7**

### Property 7: Duplicate predicate equivalence

For every candidate/prior capture pair, duplicate detection returns true if and only if their card IDs, exact amounts, currencies and normalized merchants are equal and the prior timestamp is between 0 and 60 seconds before the candidate timestamp, inclusive; changing any required field or crossing the time boundary returns false.

**Validates: Requirements 6.8**

### Property 8: Category suggestion recency and visibility

For every generated expense history and merchant, the suggestion is nil when no categorized normalized match exists and otherwise equals the category of the matching expense with greatest `categorizedAt`; the picker projection contains that suggestion exactly once whether or not it already belongs to the applicable quick set.

**Validates: Requirements 10.7, 10.8**

### Property 9: No implicit category assignment (amended 2026-12-20)

For every pending payment, every generated set of Merchant_Rules (including rules whose category is archived) and every generated sequence of picker actions that excludes `choose(categoryID:)`, the payment remains uncategorized, and this includes toggling the rule switch and showing a rule suggestion. A category is set only by an explicit valid choose command or, at capture time only, by a user-created Merchant_Rule exactly as Property 20 specifies. No other path, including the history suggestion, sets a category.

*Originally:* for every pending payment and every generated sequence of picker actions that excludes `choose(categoryID:)`, the payment remains uncategorized; only an explicit valid choose command can set its category.

**Validates: Requirements 10.9, 30.15**

### Property 10: Discard/undo round trip

For every persisted pending expense snapshot, discarding and then undoing within the allowed window restores the same ID and every original persisted value.

**Validates: Requirements 10.14**

### Property 11: Pending ordering

For every generated collection of pending payments, the Pending Inbox result is a permutation of the input ordered by nondecreasing payment date, with stable UUID order for equal dates.

**Validates: Requirements 11.2**

### Property 12: Period boundary and adjacency invariants

For every generated instant, supported calendar/time zone and valid custom date pair, every resolved period is half-open with local-midnight date boundaries; Yesterday ends where Today starts, Last week ends where This week starts, Last month ends where This month starts, weeks begin on the calendar's first weekday, and a custom range ends at the start of the day following its selected end date, including across daylight-saving changes.

**Validates: Requirements 13.2, 13.3, 13.4, 13.5, 13.6, 13.7, 13.8**

### Property 13: Insights reference-model equivalence and conservation

For every generated expense collection, valid interval and card/category filters, the optimized Insights Aggregator equals a simple reference implementation for membership, per-currency totals, per-category amount/count/share, per-card totals and unknown/uncategorized grouping; amountless records contribute nothing, and the sum of each currency's category rows and card rows separately equals that currency's total without mixing currencies.

**Validates: Requirements 14.1, 14.2, 14.3, 14.4, 14.5, 14.6, 14.7, 14.11**

### Property 14: Insight bucket partition and ordering

For every generated query and matching expense collection, a period of at most 31 days produces day buckets and a longer period produces month buckets; every included amount appears in exactly one chart bucket, bucket totals conserve the per-currency total, and expense day groups are ordered newest first.

**Validates: Requirements 14.8, 14.9**

### Property 15: Exact decimal persistence round trip

For every generated positive `Decimal` supported by the currency metadata and storage precision, encoding to the canonical store representation, persisting, fetching and decoding returns exactly the original value and currency.

**Validates: Requirements 17.5**

### Property 16: Signing-expiry threshold invariant

For every generated provisioning-profile expiration date and current instant, extracting the profile returns the exact expiration date, and the reminder policy is hidden exactly when at least 48 hours remain, visible with the correct remaining duration when between zero and 48 hours remain, and expired at or after the expiration instant.

**Validates: Requirements 18.4, 19.6**

### Property 17: Cleanup selection and preservation invariant

For every valid generated Dev_Environment_Manifest and complete Install Kit, the cleanup plan selects every item marked `addedByProject/removable`, selects no item marked `preExisting` or `protected`, and specifically never selects the project source, Git repository, Install Kit, GitHub CLI/login, VS Code/Swift extension, libimobiledevice utilities, xtool/login or usbmuxd.

**Validates: Requirements 20.2, 20.6, 20.8**

### Property 18: Card alias resolution and merge conservation

For every card registry whose normalized aliases are pairwise distinct, every generated sequence of Wallet-name resolutions (with case, whitespace and diacritic variants) and every merge of two distinct existing cards, the following hold:

- every normalized alias belongs to exactly one card;
- a resolution creates a card exactly when no alias matches, and the new card's only alias is the received name;
- a name that resolved to card C before a merge resolves afterwards to C, or to the target when C was the source;
- a merge keeps the set of expense IDs unchanged, leaves no expense pointing at the source, keeps the target's display name and color, and moves the source's quick set exactly when the target had none.

**Validates: Requirements 8.3, 24.1, 24.2, 24.3, 24.4, 24.7, 24.8, 24.9, 24.10, 24.11, 24.12**

### Property 19: Empty-capture classification and warning

For every triple of optional amount, merchant and card-name texts (including Unicode whitespace-only values), the capture is classified Empty_Capture exactly when all three are missing or empty after trimming. For every generated sequence of captures, the Home warning is shown exactly when the last capture of the sequence is an Empty_Capture.

**Validates: Requirements 23.1, 23.3, 23.5, 23.6**

### Property 20: Merchant rule application

For every generated capture (valid, missing or unreadable amount; possible-duplicate flag set or not; merchant variants) and every rule set with unique normalized merchants and a generated active-category set:

- the capture is filed exactly when a rule's normalized merchant equals the capture's normalized merchant, the rule's category is active, the amount is valid and the capture is not a possible duplicate, and it is then filed into the rule's category;
- otherwise the capture stays pending;
- the picker suggestion equals the rule's category whenever such a rule has an active category, and otherwise equals the history suggestion of Property 8;
- archiving and then restoring a rule's category returns the outcome to the original one.

**Validates: Requirements 30.8, 30.10, 30.11, 30.12, 30.14**

### Property 21: Budget period inheritance

For every Budget with a generated creation time, every generated sequence of limit revisions and every evaluation instant:

- every evaluated Budget_Period uses the limit of the last revision made before that period ended;
- adding a revision at time t changes the limit of the period containing t and of every later period, and leaves every period that ended at or before t unchanged;
- the Budget remains a single definition, whose revision count never exceeds the number of periods in which an edit was made.

**Validates: Requirements 31.2, 31.7, 31.9, 31.10**

### Property 22: Exactly one evaluation per Budget_Period

For every Budget kind, creation time, current instant at or after creation and generated calendar (first weekday, time zone including daylight-saving zones):

- the evaluated periods are contiguous, non-overlapping half-open intervals;
- the first period contains the creation time and the last contains the current instant;
- each period equals the Period_Resolver's period of that kind containing the period's start;
- every instant from the first start to the current instant lies in exactly one evaluated period.

**Validates: Requirements 31.7, 31.8, 31.15**

### Property 23: Budget progress equals the aggregator total

For every Budget, every evaluated period and every generated expense collection with mixed currencies, categories, cards and pending states, the following hold:

- the spent amount equals the Insights Aggregator's total for that interval, all cards, the Budget's category (all categories for an overall Budget) and the Budget's currency, or zero when that currency is absent;
- `remaining + spent − overLimit = limit`, and at most one of `remaining` and `overLimit` is positive.

**Validates: Requirements 31.11, 31.12, 31.13, 31.14, 31.16, 31.18, 31.27**

### Property 24: At most one limit notification per Budget_Period

For every Budget with notifications on and every generated sequence of data-change and activation events with spent amounts and clocks across several periods:

- a notification is posted in a period exactly once if the spent amount reaches or exceeds the limit at some event in that period;
- it is posted at the first such event;
- no notification is posted in a period where the limit is never reached, or for a Budget with notifications off.

**Validates: Requirements 31.20, 31.21**

### Property 25: Spending pace arithmetic

For every Current_Period kind, current instant, generated calendar and time zone, spent amount, previous total and optional limit:

- elapsed days lie between 1 and the period's day count, and a daylight-saving day counts as one day;
- the displayed projection equals an integer minor-unit reference of spent × period days ÷ elapsed days, rounded half-up to the currency's fraction digits;
- the projection is at least the spent amount, and equals it when elapsed days equal the period's day count;
- the displayed remaining per day multiplied by the remaining days is at most max(limit − spent, 0), and is zero when spent reaches the limit.

**Validates: Requirements 32.2, 32.3, 32.5, 32.7, 32.8**

### Property 26: Bulk deletion removes exactly the chosen payments

For every persisted expense collection and every generated selection of IDs or interval, with payment dates generated on and around the interval boundaries:

- deletion by selection removes exactly the selected expenses;
- deletion by period removes exactly the expenses whose payment date lies in [start, end);
- every other expense remains with all values unchanged;
- the receipt's removed pending IDs equal the removed expenses that were pending.

**Validates: Requirements 25.3, 25.4, 25.14**

### Property 27: Merchant search

For every expense collection and search text, the result is the order-preserving subsequence of expenses whose normalized merchant contains the normalized search text. Empty or whitespace-only text returns all expenses, and a case, whitespace or diacritic variant of the search text returns the same result.

**Validates: Requirements 27.9**

### Property 28: Home and Insights projections

For every generated expense collection, period, current instant and calendar, each projection equals a simple reference implementation, per currency:

- the This month versus Last month comparison;
- the top 3 categories and the top 5 merchants, ordered by descending total with deterministic tie-breakers, where merchant totals sum to at most the currency total;
- the average per day, equal to the total ÷ the number of started local days;
- the change from the preceding period, whose interval ends exactly where the selected interval starts and has the same kind, or the same day count for a Custom range.

**Validates: Requirements 27.3, 27.5, 27.14, 27.15, 27.16, 32.4**

### Property 29: Chart_Selection membership
For every generated expense collection, filter query, calendar, time zone and contiguous range of chart buckets:
- the selection's interval runs from the first selected bucket's start to the next bucket's start, or the period end, and the intervals of all single buckets partition the period;
- the members are exactly the matching expenses whose payment date lies in that interval, in their original order;
- for each currency, the members' total equals the sum of the selected buckets' totals of that currency;
- a selection of all buckets has exactly the matching expenses.
**Validates: Requirements 33.5, 33.6, 33.7, 33.15**
### Property 30: Cumulative pace series
For every Current_Period kind, current instant, calendar and time zone, and generated expenses in the period and the preceding period:
- the running totals are non-decreasing, start with the first day's total, and the current series ends at the current day with the spent amount;
- the preceding series ends with the preceding period's total;
- the same-point difference equals the current running total minus the preceding running total at the same day index, capped at the preceding period's last day;
- every value equals a reference that sums integer minor units per local day.
**Validates: Requirements 32.10, 32.11, 32.12**
### Property 31: Notification category actions
For every generated expense, suggestion, quick set and set of active categories:
- the actions are the first three distinct active categories of the suggestion followed by the quick set, in that order;
- an expense without an amount, or a possible duplicate, gets no actions;
- applying an action to an expense that is not pending, or with an inactive category, changes no stored value.
**Validates: Requirements 35.1, 35.2, 35.3, 35.6, 35.7**
### Property 32: Backup round trip and validation
For every generated store content (Unicode merchants and notes, every currency, boundary amounts and dates, cards with several aliases, card quick sets, archived categories):
- restoring an encoded backup gives the same records as the original;
- a single corruption (a duplicate ID, a dangling category or card reference, a non-canonical or zero amount, a missing built-in category, an alias shared by two cards, an invalid quick set, a newer version) is rejected with its `BackupIssue`, and the store is unchanged.
**Validates: Requirements 36.2, 36.3, 36.4, 36.5, 36.6, 36.8, 36.11, 36.12**
### Property 33: CSV export
For every generated expense collection with names that contain commas, quotes, line breaks, emoji and leading `=`, `+`, `-` or `@`:
- an RFC 4180 reader in the test gets back one row per expense, newest first, with the header first;
- each field equals the expense's value after the apostrophe prefix rule, and amounts are canonical decimal text.
**Validates: Requirements 36.13, 36.14**
## Testing Strategy
### Cross-platform tests on Ubuntu and macOS

`ExpenseCoreTests` cover parsers, normalization, quick-set policies, duplicate detection, suggestions, periods, insights and provisioning-profile expiry logic. `DevEnvironmentCoreTests` cover manifest parsing and cleanup planning. In addition to the 28 property tests above (Properties 18 to 25, 27 and 28 also run here; Property 26 runs against an in-memory Core Data store on macOS), example tests cover the fixed symbol mapping, required amount strings, built-in category catalog, named period list, malformed or missing provisioning profiles and incomplete Install Kits. `swift test` is the primary Ubuntu validation command and also runs in the Ubuntu CI job.

### iOS unit and integration tests

- In-memory Core Data tests verify capture transactions, relationship resolution, category archive behavior, manual CRUD, exact persistence, live-change notifications and the launch-time integrity check.
- App Intents tests verify parameter metadata, successful capture, dialog results and foreground/fallback decisions. Xcode 27's App Intents test support is used where available; iOS 26 behavior receives direct coordinator tests plus a device smoke test.
- Injected notification, clock, haptic, router and authenticator clients test denied permissions, stale IDs, the five-second Undo window, the ten-minute picker-only lock session and failed authentication.
- Provisioning-profile fixtures and an injected notification client test exact expiry parsing, absent or malformed profiles, the 48-hour Home reminder, the 24-hour scheduling threshold, duplicate-notification replacement and Settings presentation.

These tests run on the GitHub macOS runner in the iOS Simulator.

### SwiftUI and UI tests

UI tests cover onboarding resume, automation-guide reuse, category picker states, manual validation, filters, empty states, pending navigation, privacy cover, Dynamic Type and VoiceOver identifiers. A screenshot tour test launches with `-demoData`, visits every screen in light and dark mode, and attaches screenshots that CI exports as an artifact. Visual assertions use native UI tests rather than a third-party snapshot framework. The category-picker launch performance test records the interval from routed scene activation to the picker accessibility element becoming hittable.

### Physical-device checks

A real iPhone is required to validate the Wallet Transaction automation, card field mappings, locked-device behavior, foreground continuation, fallback notifications, Face ID and energy use. The app is installed with `scripts/install-on-iphone.sh`, and device logs can be read on Ubuntu with `idevicesyslog`. The release checklist includes:

1. UBB, DSK or Revolut card selected in a personal Transaction automation.
2. Valid payment capture and one-tap category assignment.
3. Delayed or failed automation recovery through manual entry.
4. Locked-device notification path after first unlock following reboot.
5. Category picker visible within one second on the iPhone 11-or-newer test device.
6. A second install made with the same xtool login preserves a sentinel expense.
7. A profile expiring within 48 hours shows the Home and Settings state and schedules one notification.
8. The retained Install Kit can reinstall while Swift and GitHub CLI are absent from `PATH`.
9. No idle background activity and no unexpected permission prompts.
10. An automation recreated with the new guide (Create New Shortcut) delivers amount, merchant and card; an automation that runs a library shortcut produces the Home empty-capture warning.
11. A card appears after its first payment under its Wallet product name, and merging an auto-created card into another moves its payments.
12. With a long history (the 1,000-payment Debug fixture), Activity scrolls at 60/120 Hz without jumps when day sections appear; `idevicesyslog` or Instruments' hitch data is reviewed when available.
13. A budget with its notification on posts one passive notification when its limit is reached and none for further payments in the same period.

### Tests added by the 2026-12-20 amendment

- **Property tests:** Properties 18 to 28 are tagged `Feature: apple-pay-expense-tracker, Property N: <title>`, each in a single test that runs at least 100 cases. Properties 18, 22, 25 and 28 run 500 cases because they cover calendars and Unicode variants. Property 9's existing test from task 3.10 is updated to the amended statement.
- **Example and integration tests:** intent parameter-summary metadata; guide step order and notes; Empty_Capture flag writes; the picker's raw amount text; alias migration backfill; atomic merge and card deletion; Reset all data end state (seeded built-ins, default quick set, kept preferences); notification and badge cleanup through an injected notification center; filter reset after deletions; rule filing in the capture transaction and the skipped route and notification; budget repository round trips; budget notification identifiers and passive level; and pace for non-current periods.
- **UI tests:** tab order and launch selection; the Filter Row shared between Activity and Insights, the menu checkmarks, 44-point frames and horizontal scrolling at accessibility sizes; Activity search, swipe actions and scroll position after the editor; Home sections; Settings ownership (no editor outside the owning page); the Data management confirmations and `RESET` gating; the Budgets and Merchant rules pages; and the picker rule switch and read-only rule. These tests also cover the Overview cases of superseded task 9.5: filters, boundary dates, amountless pending exclusion, grouping, multi-currency, chart granularity, empty states, the editing route and live updates.
- **Smooth-scrolling UI test:** the app launches with a deterministic `-demoData longHistory` fixture of 1,000 payments over 365 days and swipes through the Activity list with fixed-velocity drags. After each drag it records the `minY` of several tracked row identifiers. While a row stays visible, its successive positions must change monotonically in the drag direction and by no more than the drag distance plus deceleration, so a reverse or extra movement fails as a Content_Offset_Jump. Returning to the top must restore the first row's original position. The test also runs `measure(metrics: [XCTOSSignpostMetric.scrollingAndDecelerationMetric])` and exports the hitch ratio as an artifact. Simulator timing is not representative, so only the jump assertion gates CI, and the 5 ms/s hitch target is checked on the device.

### Tests added by the 2026-12-26 amendment
- **Property tests:** Properties 29 to 33 run in ExpenseCore on Ubuntu and macOS. Properties 29, 30 and 32 run at least 500 cases, because they cover calendars, Unicode and boundary values; 31 and 33 run at least 200.
- **Integration tests:**
  - Chart_Selection through `ActivityModel` and the shared Filter_State, including clearing on filter change.
  - Every drill-down focus.
  - Notification category registration, background assign, and stale or inactive actions, through the fake notification center.
  - Restore through the coordinator: notifications, badge and filters, with rollback on a failed save.
  - The CSV and backup files written by the app.
- **UI tests:**
  - Every axis label exists for a 31-day month at the default size, and the chart scrolls at accessibility sizes.
  - Tap and hold-and-drag selection, the chip and clear on the Activity chart.
  - The donut's Show payments and the Insights bar opening Activity.
  - Home drill-downs.
  - The Backup section's confirmation counts and the invalid-file message, using bundled Debug fixture files, because the system file picker cannot be driven reliably.
- **Device checks:** the owner checks the chart gestures with a finger, a Category_Action from a real notification on the Lock Screen, and a backup saved to Files and restored after a reinstall.
### Testing added for text roles (2026-12-29)
- **Unit tests (ExpenseCore):** `ChangeDirection` for positive, negative and zero differences, including the smallest minor unit and differences that round to zero on display.
- **Unit tests (app):** every `TextRole` maps to a text style, money roles are rounded with monospaced digits, tones and symbols per `ChangeDirection`, and the presenters' `FigureText` and `ChangeText` values and accessibility labels.
- **Guard tests:** `check-text-roles.sh` flags a direct `.font(` or a fixed size outside `Style/` and passes the allow-list.
- **UI tests:** one launch reads the Home and Insights figure pairs as single elements with the label first ("Spent so far, €80.00"), and finds the Change_Badge with its words.
- **Screenshot review:** a Debug-only type specimen screen (`-tapspend.uiTest.typeSpecimen YES`) shows every role, and the screenshot tours capture it with Home, Insights, Activity, the picker and the Automation_Guide in light mode at the default size, dark mode at accessibility XL and light mode at AX5, checked for hierarchy and clipping.
- **Device check:** the owner reviews the screens at his own text size and with Bold Text on.
### Development environment
- **Ubuntu 24.04 (current):** Swift 6.4.3 and swiftly 1.2.0 were installed for this project and are recorded as project-added; `usbmuxd` was already present and is recorded as pre-existing. The listed Swift APT libraries, GitHub CLI and `libimobiledevice-utils` are still absent until `dev-setup.sh` guides their installation.
- **GitHub:** the public `pypetrov/TapSpend` repository already exists, `main` tracks `origin/main`, and the approved spec will be committed. The GitHub CLI authenticates only for Actions monitoring and artifact download; Git push already works and global Git configuration is not changed.
- **iPhone tooling on Ubuntu:** pinned xtool (official-commit build with the anisette fix, replacing 1.24.0), pre-existing `usbmuxd` and project-added `libimobiledevice-utils` sign, install and inspect the device. xtool credentials stay under `~/.config/xtool` and are preserved after cleanup.
- **Remote Simulator:** iOS Simulator exists only on the disposable GitHub `xcode-27` runner; no emulator, virtual machine or Xcode SDK is downloaded to the laptop.
- **Final state:** Swift, swiftly, project-added Swift APT libraries, SwiftPM caches and project build output are removed. The source repository, GitHub CLI/login, VS Code/Swift extension, libimobiledevice utilities, usbmuxd, xtool/login and ignored Install Kit remain.
- **Not viable:** a macOS virtual machine on this x86_64 laptop. Xcode 27 runs only on Apple-silicon Macs, and Apple's license permits macOS virtual machines only on Apple hardware. A rented Apple-silicon cloud Mac is the fallback if interactive Xcode is ever required.

## Requirement Traceability

| Requirement | Design coverage | Primary verification |
|---|---|---|
| 1 | Onboarding state machine, `UserDefaults` preferences | UI examples and lifecycle integration |
| 2 | Category records, seed migration, category validator | Unit/property and repository integration |
| 3 | `QuickSetPolicy`, ordered entries | Properties 2–3 and UI integration |
| 4 | Card override resolver | Properties 2–3 and repository integration |
| 5 | Automation Guide, App Intent discovery, capture timestamp | App Intents/UI integration |
| 6 | Capture Intent, coordinator and atomic repository command | Coordinator, persistence and Property 7 tests |
| 7 | `AmountParser`, currency metadata, exact `Decimal` | Properties 4–5 plus required examples |
| 8 | `TextNormalizer`, `CardMatcher`, unique store key (alias-based since 2026-12-20, see 24) | Properties 6 and 18 and repository integration |
| 9 | Dynamic foreground continuation, router, notifications | App Intent/UI integration and device performance |
| 10 | Picker view model, suggestion policy, explicit commands, Undo | Properties 8–10 and UI tests |
| 11 | Pending query, banner and badge coordinator | Property 11 and notification integration |
| 12 | Manual editor and repository commands | Core Data and UI integration |
| 13 | Calendar-injected `PeriodResolver` | Property 12 and invalid-range example |
| 14 | Pure `InsightsAggregator`, Charts and grouped list | Properties 13–14 and UI tests |
| 15 | `AppLockController`, privacy cover, limited picker session | LocalAuthentication/lifecycle integration |
| 16 | Event-driven architecture, privacy manifest, no paid-only capabilities | Static release checks and device energy smoke test |
| 17 | EUR preference, `MoneyFormatter`, `DecimalCodec`, String Catalog | Property 15, locale examples and localization checks |
| 18 | Foundation-only `ExpenseCore`, profile parser, reminder policy | Ubuntu/macOS build matrix and Property 16 |
| 19 | CI device artifact, USB installer, checksum-pinned xtool commit build with `XTL_OMNISETTE_URL`, stable signing identity, expiry UI, Install Kit | Script integration, Property 16 and two-build device smoke test |
| 20 | Setup manifest, `DevEnvironmentCore`, dry-run/apply cleanup and preservation rules | Property 17, sandboxed scripts and final cleanup audit |
| 21 | Repository guard, main/manual workflows, immutable pins, deterministic fixtures | Static and integration CI safety tests |
| 22 | Intent `parameterSummary`, rewritten `AutomationGuideStep` and notes | Metadata and guide UI tests, device check |
| 23 | `CaptureCompleteness`, Empty_Capture preference, Home warning, raw amount text in picker | Property 19 and picker tests |
| 24 | `CardAlias`, `CardRegistry.merging`, `CardAliasRecord`, Cards page | Property 18 and repository merge tests |
| 25 | `DataManaging` commands, `DestructiveActionCoordinator`, Data management page | Property 26 and notification/badge integration |
| 26 | Information architecture ownership map, shared visual system, `List`-based history | Settings ownership UI tests, screenshot review, smoothness test |
| 27 | Four-tab shell, `InsightsExtras`, `MerchantSearch`, `PeriodResolver.preceding` | Properties 27–28 and tab UI tests |
| 28 | `FilterRow` over the shared `OverviewFilterModel` | Filter Row UI tests |
| 29 | Sectioned `List` with row-level cells and swipe actions | Smooth-scrolling UI test and device check |
| 30 | `MerchantRule`, `MerchantRuleMatcher`, capture-time filing, Merchant rules page | Properties 9 and 20, capture integration |
| 31 | `Budget`, limit revisions, `BudgetEvaluator`, `BudgetAlertCoordinator`, Budgets page | Properties 21–24 and notification tests |
| 32 | `SpendingPaceCalculator` with the cumulative series, pace section on Insights (amended 2026-12-26) | Properties 25 and 30 and pace UI tests |
| 33 | `BucketChartView` axis rule and gestures, `ChartSelection`, Activity chart, Insights donut | Property 29 and chart UI tests |
| 34 | `AppRoute.activity(ActivityFocus)` and the shell's focus handling | Drill-down integration and UI tests |
| 35 | `CategoryActionPlanner`, notification categories, background assign | Property 31 and notification integration, device check |
| 36 | `BackupDocument`, `BackupCodec`, `CSVExporter`, `restore` command, Backup section | Properties 32–33, restore integration, device check |
| 37 | Text roles in `TapSpendApp/Style/`, `FigureText` and `ChangeText`, `ChangeDirection`, text-role guard | Role and presenter unit tests, guard test, figure-pair UI test, type specimen and screenshot review, device check |
