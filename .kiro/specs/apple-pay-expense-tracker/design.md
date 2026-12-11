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

`AppRouter` is `@MainActor` and stores an unconsumed route until a scene is ready. This avoids a race where iOS foregrounds the app before SwiftUI has installed its navigation hierarchy.

### Notifications and pending badge

`NotificationClient` wraps `UNUserNotificationCenter`. Each request identifier is `pending.<expense UUID>` and `userInfo` contains only that UUID. Notification title/body include localized amount, merchant and card placeholders as required. A notification response resolves the UUID through the repository; a stale ID routes to Home. Categorization or discard removes the delivered and pending request. Local notifications need no push capability, so they work with a free Apple ID.

`PendingBadgeCoordinator` derives the badge from the repository's pending count after capture, categorize, discard, restore and app activation. If authorization is denied, mutations still succeed and the Home pending banner remains the recovery path.

### SwiftUI application and visual system

The root contains three destinations:

- **Overview:** pending banner, setup reminder, period/card/category filters, per-currency totals, native Charts, category/card breakdowns and grouped expense list.
- **Add:** presents the manual expense editor as a sheet.
- **Settings:** categories, default and per-card quick sets, cards, default currency, automation guide, last capture and App Lock.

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

During development, `scripts/install-on-iphone.sh` can download the latest successful `TapSpend-unsigned.ipa` artifact using the GitHub CLI. It then invokes the pinned xtool 1.24.0 AppImage, which signs the app with the saved free Apple ID login and installs it through `usbmuxd` over the original USB cable. The workflow follows [xtool's Linux installation guidance](https://github.com/xtool-org/xtool/blob/main/Documentation/xtool.docc/Installation-Linux.md).

Before installation, the script verifies that exactly one paired, unlocked and trusted iPhone is visible; that its iOS version is at least 26; that the IPA source bundle ID equals `com.ppetrov.tapspend`; and that `xtool auth` is usable. It never accepts an Apple password as a command-line argument or stores credentials. xtool adds an account-specific prefix to free-account bundle identifiers; using the same saved xtool login and source bundle ID keeps the effective signed bundle ID stable. An early two-build reinstall smoke test writes a sentinel expense before the second install and confirms that iOS retained the application container.

A free provisioning profile expires after seven days. The app reads that profile and warns at 48 and 24 hours as described above. The refresh procedure is intentionally simple: connect and unlock the iPhone, then run `install-kit/install-on-iphone.sh`. No jailbreak, macOS VM, local iPhone emulator or paid Apple membership is used.

### Install Kit

`scripts/prepare-install-kit.sh` atomically creates the Git-ignored `install-kit/` only after verifying:

- `xtool-1.24.0-x86_64.AppImage` and its checked-in checksum,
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

### Property 9: No implicit category assignment

For every pending payment and every generated sequence of picker actions that excludes `choose(categoryID:)`, the payment remains uncategorized; only an explicit valid choose command can set its category.

**Validates: Requirements 10.9**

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

## Testing Strategy

### Cross-platform tests on Ubuntu and macOS

`ExpenseCoreTests` cover parsers, normalization, quick-set policies, duplicate detection, suggestions, periods, insights and provisioning-profile expiry logic. `DevEnvironmentCoreTests` cover manifest parsing and cleanup planning. In addition to the 17 property tests above, example tests cover the fixed symbol mapping, required amount strings, built-in category catalog, named period list, malformed or missing provisioning profiles and incomplete Install Kits. `swift test` is the primary Ubuntu validation command and also runs in the Ubuntu CI job.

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

### Development environment

- **Ubuntu 24.04 (current):** Swift 6.4.3 and swiftly 1.2.0 were installed for this project and are recorded as project-added; `usbmuxd` was already present and is recorded as pre-existing. The listed Swift APT libraries, GitHub CLI and `libimobiledevice-utils` are still absent until `dev-setup.sh` guides their installation.
- **GitHub:** the public `pypetrov/TapSpend` repository already exists, `main` tracks `origin/main`, and the approved spec will be committed. The GitHub CLI authenticates only for Actions monitoring and artifact download; Git push already works and global Git configuration is not changed.
- **iPhone tooling on Ubuntu:** pinned xtool 1.24.0, pre-existing `usbmuxd` and project-added `libimobiledevice-utils` sign, install and inspect the device. xtool credentials stay under `~/.config/xtool` and are preserved after cleanup.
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
| 8 | `TextNormalizer`, `CardMatcher`, unique store key | Property 6 and repository integration |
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
| 19 | CI device artifact, USB installer, stable signing identity, expiry UI, Install Kit | Script integration, Property 16 and two-build device smoke test |
| 20 | Setup manifest, `DevEnvironmentCore`, dry-run/apply cleanup and preservation rules | Property 17, sandboxed scripts and final cleanup audit |
| 21 | Repository guard, main/manual workflows, immutable pins, deterministic fixtures | Static and integration CI safety tests |
