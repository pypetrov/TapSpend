# Implementation Plan

## Overview

Implement TapSpend in dependency order: scaffold the package, XcodeGen project and CI; build and test the cross-platform core on Ubuntu; add local persistence and the Apple Pay capture path; validate capture early on the real iPhone; build the native user experience; then complete privacy, accessibility and device validation. Parent checklist items group related work; only their numbered leaf subtasks appear in the dependency graph.

Amendment 2026-12-20 (after iPhone testing): groups 13 to 19 are inserted after group 9 and before App Lock (group 10). Existing task IDs are kept so history and commits stay traceable, so the groups appear in the order 1–9, 13–19, 10–12, 20. Not-started tasks 9.5 and 9.6 are superseded and folded into 15.10 and 19.1. Tasks 9.7 and 9.8 stay and build reusable signing components that the Home and Settings tabs host. The widget is group 20, to be discussed.

Amendment 2026-12-29 (text hierarchy, Requirement 37): group 25 is inserted after group 22 and before group 23, so the screens built in groups 23, 17, 18 and 10 use the Text_Roles from the start. Task 11.2 then only checks the roles on those later pages.
## Tasks

- [x] 1. Scaffold the project, build definitions and CI
  Create the project-local structure, the Swift package, the XcodeGen project definition and the GitHub Actions workflows.
  - _Requirements: 16.5, 16.8, 18.1_

  - [x] 1.1 Create the Swift packages, Git exclusions and toolchain check
    Preserve the existing `main` branch and `origin`; add a `.gitignore` covering SwiftPM/Xcode output, generated projects, credentials, provisioning files, device builds, `.dev-env`, `install-kit` and personal data; add `Package.swift` with `ExpenseCore`, development-only `DevEnvironmentCore`, the `dev-environment` executable and tests; pin `swift-property-based` exactly to `2.1.0`; add `.swift-version`; and add a non-mutating toolchain check.
    - _Requirements: 16.5, 18.1, 18.2, 20.2, 21.1_

  - [x] 1.2 Define the iOS project with XcodeGen
    Add `project.yml` for the TapSpend app, unit-test and UI-test targets with an iOS 26 deployment target, Swift 6 language mode, the local `ExpenseCore` package and App Intents metadata processing, plus `Config/Signing.xcconfig` holding the `com.ppetrov.tapspend` bundle identifier; declare no entitlements, capabilities or background modes.
    - _Requirements: 5.3, 16.3, 16.5, 16.8, 18.3_

  - [x] 1.3 Add baseline application resources and privacy configuration
    Create the asset catalog with an app icon placeholder, launch configuration, `Localizable.xcstrings`, `PrivacyInfo.xcprivacy`, a `UserDefaults` preference wrapper and Info.plist entries including `NSFaceIDUsageDescription`, while omitting analytics, tracking, background modes and unrelated permission keys.
    - _Requirements: 15.2, 16.1, 16.2, 16.3, 16.4, 17.6_

  - [x] 1.4 Add hardened GitHub Actions workflows
    Add `core.yml` for the full cross-platform Swift test suite and `ios.yml` on `xcode-27` for pinned XcodeGen generation, Simulator unit/UI tests, screenshot export and an unsigned device IPA artifact. Trigger only on pushes to `main` and manual runs, use path filters, pin every third-party action to a full commit SHA, verify downloaded tool checksums, use deterministic fixtures and reference no repository secret.
    - _Requirements: 18.2, 18.3, 19.1, 21.2, 21.3, 21.5, 21.6_

  - [x] 1.5 Implement the development environment manifest, planner and setup script
    Implement `DevEnvironmentCore` manifest models and cleanup planning, compile the helper to `.dev-env/bin`, and add idempotent `scripts/dev-setup.sh`. Record origin and retention for every item: Swiftly 1.2.0 and Swift 6.4.3 as project-added/removable, usbmuxd as pre-existing/protected, and GitHub CLI/login, VS Code/Swift extension, libimobiledevice utilities and xtool/login as protected regardless of origin. Verify user-space download checksums, print the explicit sudo command for missing APT packages, and install no local simulator, emulator or VM.
    - _Requirements: 20.1, 20.2, 20.3, 20.7, 20.8_

  - [x] 1.6 Write property test for Property 17: Cleanup selection and preservation invariant (PBT)
    Generate mixed origin/retention manifests and complete Install Kit states for at least 500 iterations and verify that every project-added/removable item is selected while every pre-existing or protected item—including GitHub, editor and iPhone tooling—is excluded.
    - _Requirements: 20.2, 20.6, 20.8_

  - [x] 1.7 Implement and test the public-repository safety guard
    Add `scripts/repo-safety-check.sh` and CI tests that scan tracked paths, workflow expressions and fixtures; fail with the exact offending path for credentials, certificates, provisioning profiles, IPA/app archives, local manifests, Install Kit contents, databases, personal data, unpinned actions, unverified downloads or repository-secret references.
    - _Requirements: 21.1, 21.3, 21.4, 21.5, 21.6_

- [x] 2. Implement the ExpenseCore monetary domain
  Add immutable `Sendable` domain values, exact money handling and the amount parser.
  - _Requirements: 6.3, 17.4, 18.4_

  - [x] 2.1 Implement domain values, currency metadata, exact decimal encoding and locale-aware display formatting
    Add immutable `Sendable` values for currency, money, expenses, cards, categories, quick sets and capture sources; add the checked-in ISO 4217 metadata table, symbol mappings, fraction digits, EUR default, canonical non-exponent `DecimalCodec`, and `MoneyFormatter` that never changes stored values.
    - _Requirements: 6.3, 7.3, 17.1, 17.4, 17.5, 18.4_

  - [x] 2.2 Implement the Amount Parser
    Detect symbols (longest match first) and ISO codes, resolve the default currency, apply the decimal and grouping separator rules, parse exact positive decimals, return typed failures and reject residual invalid text.
    - _Requirements: 7.1, 7.2, 7.3, 7.4, 7.5, 7.7, 7.8, 7.9, 7.10_

  - [x] 2.3 Add parser example and boundary tests
    Cover every required concrete amount string, all required symbol mappings, repeated same-currency indicators, malformed text, 0/2/3 fraction-digit boundaries and EUR fallback.
    - _Requirements: 7.3, 7.6_

  - [x] 2.4 Write property test for Property 4: Amount parser round trip (PBT)
    Generate supported currencies, positive scaled amounts and all Supported_Amount_Style variants for at least 500 iterations, then verify exact amount and currency round trips and default-currency behavior.
    - _Requirements: 7.1, 7.2, 7.4, 7.5, 7.10_

  - [x] 2.5 Write property test for Property 5: Invalid amount rejection (PBT)
    Generate digit-free text, zero and negative representations and conflicting currency indicators for at least 100 iterations and verify that no `Money` is produced.
    - _Requirements: 7.7, 7.8, 7.9_

  - [x] 2.6 Implement provisioning-profile expiry parsing and the reinstall reminder policy
    Add a Foundation-only parser that extracts `ExpirationDate` from an embedded mobile provisioning profile and a clock-injected policy for hidden, under-48-hour and expired states, including the 24-hour notification date.
    - _Requirements: 18.4, 19.6, 19.7, 19.8, 19.9_

  - [x] 2.7 Add signing-expiry example and edge-case tests
    Cover absent profiles, malformed CMS/plist data, exact 48-hour and 24-hour boundaries, already-expired profiles and Simulator builds with no profile.
    - _Requirements: 19.6, 19.7, 19.9_

  - [x] 2.8 Write property test for Property 16: Signing-expiry threshold invariant (PBT)
    Generate profile expiration dates, wrapper bytes and clocks for at least 500 iterations and verify exact extraction plus hidden, visible and expired policy states.
    - _Requirements: 18.4, 19.6_

- [x] 3. Implement ExpenseCore normalization and categorization policies
  Add the pure policy layer used by capture, repositories and view models so platform code cannot duplicate business rules.
  - _Requirements: 2.3, 3.1, 4.1, 6.8, 8.3, 10.7, 11.2, 18.4_

  - [x] 3.1 Implement the built-in category catalog, category validator, text normalization and card matching
    Define stable IDs and metadata for all built-in categories, validate trimmed grapheme length and active-name uniqueness, normalize Wallet and merchant text, and match cards by an immutable canonical Wallet name.
    - _Requirements: 2.1, 2.3, 2.4, 8.1, 8.2, 8.3, 8.4, 8.6, 8.7_

  - [x] 3.2 Implement the Quick Set state machine and resolver
    Support add, remove, reorder, reset and archive commands; enforce 1–7 distinct active categories; protect the default set; delete empty card overrides; and resolve card-specific or default ordered categories.
    - _Requirements: 3.1, 3.2, 3.3, 3.4, 3.5, 3.6, 3.7, 4.1, 4.2, 4.3, 4.4, 4.5, 4.6_

  - [x] 3.3 Implement duplicate detection, category suggestion, picker state reduction and pending sorting
    Add the exact 60-second duplicate predicate, newest-`categorizedAt` merchant suggestion, explicit-only picker assignment reducer and deterministic oldest-first pending order.
    - _Requirements: 6.8, 10.7, 10.8, 10.9, 11.2_

  - [x] 3.4 Write property test for Property 1: Category validation invariant (PBT)
    Generate Unicode names and active catalogs for at least 100 iterations and verify the length, uniqueness and rejected-mutation invariants.
    - _Requirements: 2.3, 2.4_

  - [x] 3.5 Write property test for Property 2: Quick-set state-machine invariant (PBT)
    Generate valid states and command sequences for at least 500 iterations and verify size, uniqueness, active membership, order preservation, archive cleanup and unchanged rejected state.
    - _Requirements: 3.1, 3.2, 3.3, 3.4, 3.6, 3.7, 4.4, 4.6_

  - [x] 3.6 Write property test for Property 3: Quick-category resolution (PBT)
    Generate default sets, card overrides and optional card IDs for at least 100 iterations and verify exact override or fallback selection and ordering.
    - _Requirements: 4.1, 4.2, 4.3_

  - [x] 3.7 Write property test for Property 6: Wallet and merchant normalization (PBT)
    Generate case, whitespace and diacritic variants for at least 500 iterations and verify equivalence, idempotence and canonical card uniqueness.
    - _Requirements: 8.3, 8.7_

  - [x] 3.8 Write property test for Property 7: Duplicate predicate equivalence (PBT)
    Generate capture pairs and time offsets around the 60-second boundary for at least 500 iterations and compare the detector to the specified reference predicate.
    - _Requirements: 6.8_

  - [x] 3.9 Write property test for Property 8: Category suggestion recency and visibility (PBT)
    Generate merchant histories and quick sets for at least 100 iterations and verify newest matching category selection and exactly-once picker visibility.
    - _Requirements: 10.7, 10.8_

  - [x] 3.10 Write property test for Property 9: No implicit category assignment (PBT)
    Generate pending payments and picker action sequences without `choose` for at least 100 iterations and verify that the category always remains nil.
    - _Requirements: 10.9_

  - [x] 3.11 Write property test for Property 11: Pending ordering (PBT)
    Generate pending payments with arbitrary and tied dates for at least 100 iterations and verify permutation preservation, oldest-first ordering and UUID tie-breaking.
    - _Requirements: 11.2_

- [x] 4. Implement ExpenseCore period and insights projections
  Add calendar-aware period values and immutable insights output models that drive SwiftUI without platform-specific calculation logic.
  - _Requirements: 13.1, 14.1, 18.4_

  - [x] 4.1 Implement the Period Resolver
    Resolve all named and custom periods as local-calendar half-open intervals, use the configured first weekday, handle daylight-saving boundaries and return a typed error for reversed custom ranges.
    - _Requirements: 13.1, 13.2, 13.3, 13.4, 13.5, 13.6, 13.7, 13.8, 13.9_

  - [x] 4.2 Implement the Insights Aggregator and reference implementation
    Filter by period, card and category; partition by currency; compute exact totals, shares and counts; group uncategorized and unknown records; select day or month chart granularity; and return deterministic breakdown and expense ordering.
    - _Requirements: 14.1, 14.2, 14.3, 14.4, 14.5, 14.6, 14.7, 14.8, 14.9, 14.11_

  - [x] 4.3 Add period and insights example tests
    Cover all named periods, reversed custom ranges, DST examples, empty results, the 31/32-day chart boundary, selected-category pending exclusion and multi-currency examples.
    - _Requirements: 13.1, 13.3, 13.9, 14.8, 14.11, 14.12, 14.13_

  - [x] 4.4 Write property test for Property 12: Period boundary and adjacency invariants (PBT)
    Generate instants, calendars, time zones and valid custom date pairs for at least 500 iterations and verify midnight, half-open, first-weekday and adjacent-period invariants.
    - _Requirements: 13.2, 13.3, 13.4, 13.5, 13.6, 13.7, 13.8_

  - [x] 4.5 Write property test for Property 13: Insights reference-model equivalence and conservation (PBT)
    Generate expense collections and filter combinations for at least 500 iterations and compare membership, currency totals, breakdowns, counts, shares and conservation to the reference implementation.
    - _Requirements: 14.1, 14.2, 14.3, 14.4, 14.5, 14.6, 14.7, 14.11_

  - [x] 4.6 Write property test for Property 14: Insight bucket partition and ordering (PBT)
    Generate periods and matching expenses for at least 500 iterations and verify granularity, exactly-one-bucket membership, total conservation and newest-first day groups.
    - _Requirements: 14.8, 14.9_

  - [x] 4.7 Checkpoint: validate all cross-platform code on Ubuntu
    Run `swift build` and the complete `swift test` suite with Swift 6.4 on Ubuntu, including ExpenseCore and DevEnvironmentCore; fix all failures; and confirm that no Apple-only framework or runtime dependency enters either cross-platform target.
    - _Requirements: 16.5, 18.1, 18.2, 18.4, 20.2_

- [x] 5. Implement the local persistence foundation
  Create the programmatic Core Data model and repository boundary that keep managed objects private and expose only immutable ExpenseCore values.
  - _Requirements: 6.2, 12.1, 16.7, 17.5_

  - [x] 5.1 Configure the persistent store
    Build `PersistenceController` with the approved records and indexes in the app's Application Support directory, SQLite lightweight migration, automatic main-context merging, the launch-time integrity check, store-open recovery and `completeUntilFirstUserAuthentication` file protection.
    - _Requirements: 3.7, 4.6, 12.7, 16.7, 17.5_

  - [x] 5.2 Implement idempotent category and default quick-set seeding
    Seed all built-ins and the five suggested defaults with stable IDs and a seed version, preserve user edits during later seed upgrades, and guarantee one nonempty default quick set.
    - _Requirements: 1.3, 2.1, 3.1_

  - [x] 5.3 Implement the atomic automated capture transaction
    Parse or preserve the raw amount, normalize the merchant, register or match the card, calculate the possible-duplicate flag, insert a pending expense with timestamps and source, and update the last-capture timestamp in one command before returning its ID.
    - _Requirements: 5.4, 5.5, 6.2, 6.3, 6.4, 6.5, 6.6, 6.7, 6.8, 8.1, 8.2_

  - [x] 5.4 Implement repository commands and observable queries
    Add manual create, edit and delete; category assignment; category, card and quick-set mutations including archive cleanup; active and historical resolution; pending and filtered queries; modification and categorization timestamps; and main-context change propagation.
    - _Requirements: 2.2, 2.5, 2.6, 2.7, 3.4, 3.5, 3.7, 4.5, 4.6, 8.4, 8.5, 8.6, 10.4, 12.1, 12.5, 12.6, 12.7_

  - [x] 5.5 Implement discard and same-ID restoration
    Delete a pending expense while returning a full immutable snapshot, and restore that snapshot exactly through a repository command suitable for the five-second Undo flow.
    - _Requirements: 10.12, 10.13, 10.14_

  - [x] 5.6 Write property test for Property 10: Discard/undo round trip (PBT)
    Persist generated pending snapshots, discard and restore them for at least 100 iterations, and verify the same UUID and every original persisted field.
    - _Requirements: 10.14_

  - [x] 5.7 Write property test for Property 15: Exact decimal persistence round trip (PBT)
    Generate positive supported decimals and currencies for at least 500 iterations, persist, fetch and decode them through an in-memory Core Data store, and verify exact equality.
    - _Requirements: 17.5_

  - [x] 5.8 Add Core Data integration and failure-path tests
    Test capture ordering, invalid and missing fields, unique card constraints, archive preservation, live updates, CRUD validation, the integrity check, migration and store-save failure handling.
    - _Requirements: 2.5, 2.6, 6.2, 6.4, 6.5, 8.7, 12.1, 12.3, 12.4, 12.5, 12.6, 12.7, 16.7_

  - [x] 5.9 Checkpoint: validate persistence in the macOS CI job
    Run `ios.yml`, confirm the generated project builds without signing and all ExpenseCore and persistence tests pass, and fix schema, migration and strict-concurrency diagnostics.
    - _Requirements: 17.5, 18.3_

- [x] 6. Integrate the application shell and the Apple Pay capture path
  Establish the dependency container, app lifecycle, root navigation and the event-driven route from Shortcuts to a persisted pending expense, then validate it on the iPhone.
  - _Requirements: 5.3, 6.1, 9.1, 16.6_

  - [x] 6.1 Implement the app router, dependency container and root shell
    Add scene-ready route buffering, the Overview, Add and Settings destinations, modal and full-screen routing, app activation handling and the blocking retry screen for store-open failure.
    - _Requirements: 1.7, 9.4, 9.5, 12.7_

  - [x] 6.2 Implement localized capture presentation and private diagnostics
    Format valid and missing amount, merchant and card values consistently for intent dialogs and notifications, keep all text in the String Catalog, and redact financial values from `OSLog`.
    - _Requirements: 6.9, 9.2, 16.1, 17.4, 17.6_

  - [x] 6.3 Implement `LogApplePayPaymentIntent` and `CaptureCoordinator`
    Expose four optional text parameters, register the action in Shortcuts, persist through the repository, queue the picker route, use iOS 26 dynamic foreground continuation, fall back after denied or failed transitions, and return the localized amount and merchant dialog.
    - _Requirements: 5.3, 6.1, 6.2, 6.9, 9.1, 9.2, 9.3_

  - [x] 6.4 Implement local notifications, notification routing and pending badges
    Request the approved authorization options, post one UUID-addressed fallback notification, route valid and stale responses, remove notifications after resolution and derive the app badge from the pending count.
    - _Requirements: 1.4, 9.2, 9.3, 9.4, 9.5, 9.6, 11.4_

  - [x] 6.5 Add App Intent, coordinator, router and notification integration tests
    Verify intent metadata and discovery, persistence-before-presentation ordering, already-foreground behavior, denied and throwing continuation, notification denial, stale IDs, notification cleanup and badge updates.
    - _Requirements: 5.3, 6.1, 6.2, 6.9, 9.1, 9.2, 9.3, 9.4, 9.5, 9.6, 11.4_

  - [x] 6.6 Checkpoint: run an injected capture smoke test in CI
    In the macOS CI job, invoke the capture coordinator with representative Wallet fields in the Simulator, confirm durable pending data and correct picker or fallback routing, and rerun the iOS unit suite.
    - _Requirements: 6.2, 6.4, 8.1, 9.1, 9.2_

  - [x] 6.7 Implement and test the development-time iPhone installer
    Add `scripts/install-on-iphone.sh` with local-IPA and GitHub-artifact modes. Verify the IPA bundle ID, checksum, one unlocked/trusted iOS 26+ device, usbmuxd, pinned xtool 1.24.0 and saved authentication; never accept credentials as arguments; explain exact recovery for missing device or login; then sign and install over USB under a stable effective bundle ID. Add injected-probe shell tests for every preflight failure.
    - _Requirements: 19.2, 19.3, 19.4, 19.5, 21.1_

  - [x] 6.8 Validate USB installation, data retention and the Wallet automation early
    Download the CI artifact, install it over the original Apple cable, create a sentinel manual expense, install a second build with the same xtool login, and confirm that the sentinel remains. Then create Transaction automations for available UBB, DSK and Revolut cards, make small payments, verify pending capture and picker or notification routing, and add the observed Wallet field formats as parser regressions.
    - _Requirements: 5.1, 6.1, 6.4, 8.1, 9.1, 9.2, 19.2, 19.3_

- [x] 7. Build onboarding, automation setup and settings management
  Implement the persistent first-run flow and native management screens without an account or non-Apple runtime dependency.
  - _Requirements: 1.1, 1.2, 5.1, 16.5_

  - [x] 7.1 Implement the resumable onboarding state machine and screens
    Present the privacy, quick-category, notification-permission, automation-guide and App Lock steps in order; save each completion; handle denied notifications; and route completed users to Home.
    - _Requirements: 1.1, 1.2, 1.3, 1.4, 1.5, 1.6, 1.7, 1.8_

  - [x] 7.2 Implement the reusable Automation Guide and setup state
    Show exact Transaction automation, card selection, Run Immediately and field-mapping instructions; open Shortcuts; reuse the guide from Settings; show the pre-capture Home reminder; and display the latest automated capture timestamp.
    - _Requirements: 5.1, 5.2, 5.4, 5.5, 5.6_

  - [x] 7.3 Implement category management UI
    List active and archived built-in and custom categories, add and edit validated name, symbol and color values, archive and restore with quick-set protection, and show category changes on historical expenses immediately.
    - _Requirements: 2.1, 2.2, 2.3, 2.4, 2.5, 2.6, 2.7, 3.6, 3.7_

  - [x] 7.4 Implement default and per-card Quick Category editors
    Provide selection, the 1–7 limits, drag ordering, validation messages, card override creation and reset, and default fallback previews.
    - _Requirements: 3.1, 3.2, 3.3, 3.4, 3.5, 4.1, 4.2, 4.3, 4.4, 4.5, 4.6_

  - [x] 7.5 Implement card and currency settings
    Add manual card registration, an immutable Wallet matching name with editable display name and color, duplicate-name validation, the EUR default and non-retroactive default-currency changes.
    - _Requirements: 8.4, 8.5, 8.6, 8.7, 17.1, 17.2, 17.3_

  - [x] 7.6 Add onboarding and settings integration and UI tests
    Test each persisted resume point, denied-permission continuation, no-account operation, guide reuse and Shortcuts URL, reminder lifecycle, category validation and archive behavior, quick-set editing, card matching fields and currency preservation.
    - _Requirements: 1.1, 1.2, 1.4, 1.5, 1.6, 1.7, 1.8, 2.3, 2.6, 3.2, 3.3, 4.5, 5.2, 5.4, 5.6, 8.7, 17.2, 17.3_

  - [x] 7.7 Checkpoint: validate first-run and configuration flows
    Run the onboarding and settings UI suite in CI from a clean store and from multiple partial states, then review the exported Dynamic Type and dark-mode screenshots.
    - _Requirements: 1.1, 1.7, 1.8, 5.1_

- [x] 8. Build payment categorization, pending recovery and manual editing
  Implement the focused one-tap payment experience and every recovery path over the shared repository.
  - _Requirements: 10.1, 11.1, 12.1_

  - [x] 8.1 Implement the Category Picker view model
    Project the formatted amount, merchant and card; resolve ordered card or default quick categories; add exactly-once suggestions; expose missing-card and missing-amount controls and the duplicate state; and keep category mutation behind an explicit choose command.
    - _Requirements: 4.1, 4.2, 4.3, 10.1, 10.2, 10.3, 10.7, 10.8, 10.9, 10.15, 10.16_

  - [x] 8.2 Implement the native full-screen Category Picker UI
    Build the large payment header, colored card capsule, adaptive 1–7 tile grid, Suggested badge, More Categories list, validation and duplicate warning with SwiftUI, SF Symbols and native materials.
    - _Requirements: 9.7, 10.1, 10.2, 10.3, 10.8, 10.10, 10.15, 10.16_

  - [x] 8.3 Implement one-tap assignment completion
    Persist the selected category, update `categorizedAt`, emit haptic confirmation, close the picker, remove its notification and refresh the pending badge and observed insights.
    - _Requirements: 10.4, 10.5, 10.6, 12.7_

  - [x] 8.4 Implement Skip, Discard and five-second Undo
    Keep skipped expenses pending, delete on explicit discard, present an injected-clock Undo action for exactly five seconds, restore original values when invoked and remove notifications at the correct transition.
    - _Requirements: 9.6, 10.11, 10.12, 10.13, 10.14_

  - [x] 8.5 Implement the Pending Inbox and Home pending recovery
    Show the pending count banner, list every pending expense oldest first, route a selection to the correct picker and keep the badge consistent.
    - _Requirements: 11.1, 11.2, 11.3, 11.4_

  - [x] 8.6 Implement manual expense creation and editing
    Add locale-aware amount input; currency, category, date, card, merchant and note fields; current-date and default-currency defaults; required validation; save, edit and delete confirmations; and live repository updates.
    - _Requirements: 12.1, 12.2, 12.3, 12.4, 12.5, 12.6, 12.7, 17.2, 17.4_

  - [x] 8.7 Add picker, pending and manual editor integration and UI tests
    Test card and default sets, suggested category placement, explicit-only assignment, missing fields, haptic invocation, close routing, Skip, Discard and Undo boundaries, the duplicate warning, pending order and navigation, and all manual validation and CRUD paths.
    - _Requirements: 9.6, 10.1, 10.2, 10.3, 10.4, 10.5, 10.6, 10.7, 10.8, 10.9, 10.10, 10.11, 10.12, 10.13, 10.14, 10.15, 10.16, 11.1, 11.2, 11.3, 11.4, 12.1, 12.3, 12.4, 12.5, 12.6, 12.7_

  - [x] 8.8 Checkpoint: validate the complete capture-to-category recovery path
    In CI, exercise injected valid, invalid, duplicate and missing-card captures through the picker, Skip, Pending Inbox, category assignment, Discard and Undo and the manual fallback, and rerun all affected tests.
    - _Requirements: 6.4, 6.5, 6.6, 6.7, 10.4, 10.11, 10.14, 11.3, 12.1_

- [ ] 9. Build the Overview and Insights experience
  Connect ExpenseCore projections to native filters, charts, breakdowns and editable history.
  - _Requirements: 13.1, 14.1, 14.13_

  - [x] 9.1 Implement period, card and category filter controls
    Provide all named and custom periods, keep the previous period after reversed custom dates, and apply all-or-one card and category selections.
    - _Requirements: 13.1, 13.9, 14.1, 14.2, 14.13_

  - [x] 9.2 Implement per-currency totals and category and card breakdowns
    Render exact aggregate results, shares and counts, Uncategorized and Unknown card rows, deterministic descending order and a separate section for every currency.
    - _Requirements: 14.3, 14.4, 14.5, 14.6, 14.7, 14.11_

  - [x] 9.3 Implement charts, grouped history, detail routing and the empty state
    Use Swift Charts for daily and monthly buckets, list matching expenses by newest day, open a selected expense in the editor and show an Add Expense action when no expense matches.
    - _Requirements: 14.8, 14.9, 14.10, 14.12_

  - [x] 9.4 Connect live observation and launch defaults
    Select This month, all cards and all categories on launch, and recompute the snapshot after capture, assignment, edit, delete or restore without restarting the app.
    - _Requirements: 12.7, 14.13_

  - [ ]* 9.5 Add Overview integration and UI tests
    Superseded (2026-12-20) because the Overview is redesigned as tabs; its coverage is folded into 15.10. Skip this task.
    - _Requirements: 13.9, 14.1, 14.2, 14.3, 14.4, 14.5, 14.6, 14.7, 14.8, 14.9, 14.10, 14.11, 14.12, 14.13_

  - [ ]* 9.6 Checkpoint: validate the complete local-first user journey
    Superseded (2026-12-20) and folded into checkpoint 19.1, which runs the same journey through the new tabs. Skip this task.
    - _Requirements: 1.7, 10.4, 12.7, 14.10, 14.13_

  - [x] 9.7 Integrate signing-expiry status, Home reminder and local notification
    Read `embedded.mobileprovision` on activation and hide all expiry UI when unavailable. Build the reinstall reminder and the "About and signing" expiry row as reusable views that 15.6 places on the Home tab and 15.9 in Settings › About. Replace one `signing-expiry` notification 24 hours before expiry, or schedule it at once inside that window.
    - _Requirements: 19.6, 19.7, 19.8, 19.9, 27.4, 27.17_

  - [x] 9.8 Add signing-expiry UI and notification integration tests
    Inject profiles and clocks to verify the hidden, 48-hour, 24-hour and expired states, the exact expiry-row formatting, single-notification replacement and no expiry UI in unsigned Simulator builds.
    - _Requirements: 19.6, 19.7, 19.8, 19.9_

- [ ] 13. Improve capture reliability
  Make the Shortcuts setup self-explanatory, warn about empty captures, create cards only from payments with aliases and merge, and show unreadable amounts.
  - _Requirements: 22.1, 23.1, 24.1_

  - [x] 13.1 Add the Capture Intent parameter summary
    Declare `parameterSummary` "Log ‹Amount› at ‹Merchant› with ‹Card Name›" with Wallet Label in the expanded list, keep the parameter titles stable, localize the summary and add a metadata test.
    - _Requirements: 22.1, 22.2_

  - [x] 13.2 Rewrite the reusable Automation Guide
    Replace `AutomationGuideStep` with the eight confirmed steps (Create New Shortcut, Receive transaction as input, the four connections, Show/Open When Run off). Add the library-shortcut warning, the Wallet product-name and first-payment notes and the collapsed same-name advanced note, and keep one component for onboarding and Settings.
    - _Requirements: 5.2, 5.6, 22.3, 22.4, 22.5, 22.6, 22.7_

  - [x] 13.3 Classify empty captures and record the result
    Add `CaptureCompleteness.classify` to ExpenseCore, return it in the capture receipt, write `tapspend.lastAutomatedCapture.wasEmpty` with the last-capture time, and expose `showsEmptyCaptureWarning` in `AutomationSetupState`.
    - _Requirements: 18.5, 23.1, 23.2, 23.6_

  - [x] 13.4 Write property test for Property 19: Empty-capture classification and warning (PBT)
    Generate optional texts with Unicode whitespace and capture sequences for at least 100 iterations, and verify the classification and that the warning follows the last capture.
    - _Requirements: 23.1, 23.3, 23.5, 23.6_

  - [x] 13.5 Show the empty-capture warning on Home
    Add a warning banner that says the automation is not sending payment details, with a button that opens the Automation Guide; show it only while the latest capture was empty and add view-model tests.
    - _Requirements: 23.3, 23.4, 23.5_

  - [x] 13.6 Add card aliases and merge planning to the Card Registry
    Give `CardSnapshot` a nonempty alias list, match a name against every alias, create a card only when none matches, and add `merging(_:into:targetHasQuickSet:)` and `removing(_:)`, keeping the app target compiling until 13.8 and 13.9 adopt them.
    - _Requirements: 8.3, 18.5, 24.1, 24.2, 24.3, 24.4, 24.7, 24.8, 24.9, 24.10, 24.11, 24.12_

  - [x] 13.7 Write property test for Property 18: Card alias resolution and merge conservation (PBT)
    Generate disjoint-alias registries, Wallet-name variants, expenses and merge sequences for at least 500 iterations, and verify unique alias ownership, resolution before and after merge, expense conservation and target attributes.
    - _Requirements: 8.3, 24.1, 24.2, 24.3, 24.4, 24.7, 24.8, 24.9, 24.10, 24.11, 24.12_

  - [x] 13.8 Persist card aliases and the atomic merge
    Add model version 2 with `CardAliasRecord` (unique normalized name), backfill one alias per existing card idempotently, match captures through aliases, and add a one-transaction `mergeCard` that moves expenses, aliases and the quick set, with migration and rollback tests.
    - _Requirements: 6.6, 24.1, 24.3, 24.4, 24.7, 24.8, 24.10, 24.11, 24.12_

  - [x] 13.9 Rebuild the Cards page around payment-created cards
    Remove manual registration, together with the superseded manual-add and Wallet-name-edit registry APIs. List cards with display name, color, aliases and payment count, keep name and color editing, add "Merge into…" with a confirmation that states the count, and add the empty state and the same-name limitation note.
    - _Requirements: 8.4, 8.5, 24.5, 24.6, 24.9, 24.13, 24.14, 25.13_

  - [x] 13.10 Show unreadable amount text in the Category Picker
    When `rawAmountText` exists, show "Wallet sent: ‹text›" next to the amount editor, keep the valid-amount requirement and add picker view-model tests.
    - _Requirements: 10.15, 23.7_

  - [x] 13.11 Add capture-reliability integration and UI tests
    Cover the intent summary, guide order and notes in onboarding and Settings, empty and partial injected captures, the Home warning lifecycle, alias matching after merge, the Cards page and the raw-amount picker state.
    - _Requirements: 22.1, 22.3, 22.4, 23.2, 23.3, 23.5, 23.6, 23.7, 24.4, 24.5, 24.12, 24.13_

  - [ ] 13.12 Checkpoint: validate capture reliability in CI and on the iPhone
    Run Ubuntu and macOS suites; on the iPhone, recreate the automation with the new guide, confirm a real payment arrives with amount, merchant and card, and confirm a library-shortcut automation triggers the warning. Ensure all tests pass, ask the user if questions arise.
    - _Requirements: 22.3, 23.3, 24.1, 24.4_

- [x] 14. Build data management
  Add the administrative delete and reset actions with confirmations and consistent notifications, badge and filters.
  - _Requirements: 25.1, 25.13_

  - [x] 14.1 Implement bulk deletion, card deletion and reset commands
    Add `DataManaging` with `countExpenses(in:)`, `deleteExpenses(ids:)`, `deleteExpenses(in:)`, `deleteCard` and `resetAllData`, each in one transaction that returns a `DestructiveReceipt`. Reset reseeds built-ins and the default quick set and keeps preferences.
    - _Requirements: 25.3, 25.4, 25.6, 25.7, 25.8, 25.9, 25.10, 25.11, 25.18_

  - [x] 14.2 Write property test for Property 26: Bulk deletion removes exactly the chosen payments (PBT)
    Persist generated expenses in an in-memory store and delete generated selections and boundary intervals for at least 100 iterations; verify exact removal, unchanged survivors and the removed pending IDs.
    - _Requirements: 25.3, 25.4, 25.14_

  - [x] 14.3 Keep notifications, badge and filters consistent after destructive actions
    Add `DestructiveActionCoordinator`, which runs only after commit. It removes the pending notifications of removed payments (all `pending.*` and `budget.*` after a reset, never `signing-expiry`), recomputes the badge, resets filters that point at removed cards or categories, and signals a data change.
    - _Requirements: 25.14, 25.15, 25.16, 25.17_

  - [x] 14.4 Build the Data management page
    Add the Settings link and sections for multi-select deletion, period deletion with the count shown first, the link to Cards, and Reset all data gated by typing `RESET`. Use destructive confirmation dialogs that state the item count.
    - _Requirements: 25.1, 25.3, 25.4, 25.5, 25.12, 25.13_

  - [x] 14.5 Add card deletion to the Cards page
    Add "Delete card" to the card detail page with a confirmation that states how many payments become Unknown card, and route it through the coordinator.
    - _Requirements: 24.6, 25.6, 25.7, 25.13, 25.16_

  - [x] 14.6 Add data-management integration and UI tests
    Cover each command's end state, rollback on save failure, notification and badge cleanup with an injected center, filter resets, `RESET` gating and confirmation counts.
    - _Requirements: 25.2, 25.3, 25.4, 25.6, 25.7, 25.8, 25.9, 25.10, 25.11, 25.12, 25.13, 25.14, 25.15, 25.16, 25.17, 25.18_

  - [x] 14.7 Checkpoint: validate data management
    Run all suites in CI and resolve failures. Ensure all tests pass, ask the user if questions arise.
    - _Requirements: 25.8, 25.14, 25.15_

- [x] 15. Introduce tab navigation, the one-row Filter Row and smooth history
  Replace the single Overview with Home, Activity, Insights and Settings tabs that reuse the 9.1–9.4 pieces, and make history scrolling native and jump-free.
  - _Requirements: 26.1, 27.1, 28.1, 29.1_

  - [x] 15.1 Replace the Overview shell with four tabs
    Add a `TabView` with Home, Activity, Insights and Settings, each with its own `NavigationStack`. Add `selectedTab` and tab routes to `AppRouter`, keep the picker as a full-screen cover over any tab, and open Add expense as a sheet.
    - _Requirements: 26.3, 27.1, 27.2, 27.18, 27.19_

  - [x] 15.2 Add Home and Insights projections and merchant search to ExpenseCore
    Implement `MerchantSearch`, `PeriodResolver.preceding`, and `InsightsExtras` comparisons, top categories, top merchants and average per day, each with deterministic ordering.
    - _Requirements: 18.5, 27.3, 27.5, 27.9, 27.14, 27.15, 27.16_

  - [x] 15.3 Write property test for Property 27: Merchant search (PBT)
    Generate merchants, search texts and normalization variants for at least 100 iterations and verify order-preserving containment filtering.
    - _Requirements: 27.9_

  - [x] 15.4 Write property test for Property 28: Home and Insights projections (PBT)
    Generate expenses, periods, clocks and calendars for at least 500 iterations and compare comparisons, rankings, averages and preceding intervals with a reference implementation.
    - _Requirements: 27.3, 27.5, 27.14, 27.15, 27.16, 32.4_

  - [x] 15.5 Build the one-row Filter Row
    Replace `OverviewFilterBar` with three capsule `Menu`s over one shared `OverviewFilterModel`: inline pickers with checkmarks, 44-point targets, a horizontal-scroll fallback, and the custom range sheet.
    - _Requirements: 13.9, 14.1, 14.13, 28.1, 28.2, 28.3, 28.4, 28.5, 28.6, 28.7_

  - [x] 15.6 Build the Home tab
    Show the reminders, the empty-capture warning, the reinstall reminder and the pending banner, then This month versus Last month, the top 3 categories and the 5 recent payments with "See all". Add the "+" action.
    - _Requirements: 11.1, 19.6, 27.3, 27.4, 27.5, 27.6, 27.18, 27.20_

  - [x] 15.7 Build the Activity tab with a native sectioned List
    Use a `List` with a day `Section` per day and one cell per payment, with no material. Add `.searchable` merchant search, swipe Change category and Delete, the Pending Inbox link, editor and picker routes, and identity-diffed live updates.
    - _Requirements: 14.9, 14.10, 14.12, 25.2, 27.8, 27.9, 27.10, 27.11, 27.12, 27.20, 29.1, 29.2, 29.3, 29.5, 29.6_

  - [x] 15.8 Build the Insights tab from the existing sections
    Move the per-currency totals, breakdowns and charts under the Filter Row, and add top merchants, average per day and the change from the preceding period.
    - _Requirements: 14.3, 14.4, 14.7, 14.8, 14.11, 27.13, 27.14, 27.15, 27.16_

  - [x] 15.9 Build the Settings tab and apply the ownership map
    Group the pages as in the design and show the last capture time and the expiry row. Make every non-owning screen read-only or a link, following the ownership map.
    - _Requirements: 5.5, 19.8, 26.1, 26.2, 26.4, 26.5, 27.17_

  - [x] 15.10 Add tab, Filter Row, Home, Activity and Insights UI tests
    Cover tab order and launch, the shared filters, menus and large-type scrolling, search, swipes, scroll position and Home sections, plus every case of superseded 9.5 (filters, boundaries, grouping, currencies, charts, empty states, editing, live updates).
    - _Requirements: 13.9, 14.1, 14.2, 14.5, 14.6, 14.7, 14.8, 14.10, 14.11, 14.12, 14.13, 26.2, 27.1, 27.2, 27.9, 27.10, 28.3, 28.4, 28.5, 28.6, 29.5, 29.6_

  - [x] 15.11 Add the long-history smooth-scrolling UI test
    Add a deterministic 1,000-payment, 365-day `-demoData longHistory` fixture. Drag the Activity list at a fixed velocity, assert monotonic tracked-row positions with no reverse or extra movement, and export the hitch-ratio metric as an artifact.
    - _Requirements: 26.8, 29.3, 29.4_

  - [x] 15.12 Checkpoint: validate navigation and smoothness in CI and on the iPhone
    Run all suites in CI. On the iPhone with the long-history Debug fixture, scroll Activity across many day sections and confirm there are no jumps or visible hitches at 60/120 Hz. Ensure all tests pass, ask the user if questions arise.
    - _Requirements: 26.8, 26.9, 29.3, 29.4_

- [x] 21. Make the charts interactive and label every day
  Label every bar, add the Activity chart with one-bar and range selection, add the Insights donut, and open the payments behind every Home and Insights figure.
  - _Requirements: 33.1, 34.1_
  - [x] 21.1 Label every bar and scroll the chart when the labels do not fit
    Replace `InsightsChartView` with a reusable `BucketChartView`: `AxisMarks(values: .stride(by: .day))` (or `.month`), a `@ScaledMetric` minimum label width, horizontal scrolling with a visible domain of the bars that fit, and an initial position that shows the current or last bar. Check light default and dark accessibility XL screenshots for a 31-day month.
    - _Requirements: 14.8, 33.1, 33.2_
  - [x] 21.2 Implement `ChartSelection` in ExpenseCore
    Map a contiguous bucket range to its half-open interval, its member expenses in original order and its per-currency totals, reusing the aggregator's buckets.
    - _Requirements: 18.5, 33.5, 33.6, 33.7, 33.15_
  - [x] 21.3 Write property test for Property 29: Chart_Selection membership (PBT)
    Generate expenses, filter queries, calendars, daylight-saving time zones and bucket ranges for at least 500 iterations and compare with a reference; check the partition, membership, totals and the all-buckets case.
    - _Requirements: 33.5, 33.6, 33.7, 33.15_
  - [x] 21.4 Add the Activity chart with one-bar and range selection
    The Simulator showed that a hold-and-drag cannot share the scrolling chart inside the `List`, so a range is made by tapping a first and a last bar (owner decision 2026-12-26). Add the chart as the list's first row with a fixed height. Add the plotted-currency menu, the Selection_Chip with clear, selection cleared on any Filter_State change, search applied within the selection, and VoiceOver bar actions (Show payments, Extend selection to next, Clear selection).
    - _Requirements: 27.9, 33.3, 33.4, 33.5, 33.6, 33.7, 33.8, 33.9, 33.13, 33.14_
  - [x] 21.5 Add the Insights category donut with sector selection
    Add a `SectorMark` donut per currency in the category colors with `chartAngleSelection`, a centre label with name, total and share, and a Show payments action; keep the exact breakdown rows below.
    - _Requirements: 33.11, 33.12, 33.13_
  - [x] 21.6 Add drill-down from Home and Insights to Activity
    Add `AppRoute.activity(ActivityFocus)`. Apply a focus to the shared Filter_State and the Activity model, clear what it does not set and scroll to the top. Wire the Insights bars, category rows and sectors, card rows (not Unknown card), merchant rows and Uncategorized (Pending Inbox), and the Home top categories and summaries.
    - _Requirements: 33.10, 34.1, 34.2, 34.3, 34.4, 34.5, 34.6, 34.7, 34.8, 34.9_
  - [x] 21.7 Add chart and drill-down unit and UI tests
    Cover every axis label of a 31-day month at the default size and scrolling at accessibility XL, one-bar and tap-then-tap range selection with the chip and its totals, clearing on filter change, search within a selection, the donut's Show payments, and each drill-down source.
    - _Requirements: 14.8, 33.1, 33.2, 33.5, 33.6, 33.7, 33.8, 33.9, 33.10, 33.12, 34.1, 34.3, 34.5, 34.6, 34.7, 34.8_
  - [x] 21.8 Checkpoint: validate the charts in CI and on the iPhone
    Run all suites in CI. On the iPhone, select one bar and a range with a finger, scroll the chart and the list, and drill down from Home and Insights. Ensure all tests pass, ask the user if questions arise.
    - _Requirements: 33.2, 33.6, 33.14, 34.8_
- [x] 16. Add Spending pace to Insights (amended 2026-12-26)
  Show spent so far, the linear projection, the same-point comparison with the previous period, a cumulative chart and the budget remaining per day inside each currency section of Insights, without a separate page.
  - _Requirements: 32.9_
  - [x] 16.1 Implement the Spending Pace Calculator and the cumulative series
    Count period and elapsed local days with the injected calendar, compute `spent × periodDays ÷ elapsedDays` in `Decimal` (multiplying first, `.plain` display rounding), compute remaining per day rounded down when a limit is supplied, and build the running totals of the period and the preceding period with the same-point difference.
    - _Requirements: 18.5, 32.3, 32.5, 32.7, 32.8, 32.10, 32.12_
  - [x] 16.2 Write property test for Property 25: Spending pace arithmetic (PBT)
    Generate period kinds, clocks, daylight-saving time zones, amounts and limits for at least 500 iterations and compare the results with an integer minor-unit reference.
    - _Requirements: 32.2, 32.3, 32.5, 32.7, 32.8_
  - [x] 16.3 Write property test for Property 30: Cumulative pace series (PBT)
    Generate Current_Period kinds, clocks, calendars and expenses in both periods for at least 500 iterations and compare the running totals and the same-point difference with a minor-unit reference.
    - _Requirements: 32.10, 32.11, 32.12_
  - [x] 16.4 Add the pace section to the Insights currency sections
    For a Current_Period show spent, the projection, the previous total and the difference, the same-point comparison, and the cumulative chart (current solid, previous dashed, projection dotted, touch to read both running totals) using the 21.1 axis rule. For other periods hide the section and show the 27.16 comparison. Budget remaining per day is added in 17.7.
    - _Requirements: 27.16, 32.2, 32.3, 32.4, 32.9, 32.10, 32.11, 32.12, 32.13, 32.14_
  - [x] 16.5 Add Spending pace unit and UI tests
    Cover day, week, month and year periods, a daylight-saving day, the first and last day of a period, a shorter preceding month, multiple currencies, the touched-day readout, and the hidden section with the 27.16 line for periods that are not current.
    - _Requirements: 32.2, 32.3, 32.4, 32.8, 32.11, 32.12, 32.13_
- [x] 22. Categorize payments from the notification
  Add up to three category buttons and Choose to the fallback notification, and file the payment in the background with the same command as the picker.
  - _Requirements: 35.1, 35.5_
  - [x] 22.1 Implement the `CategoryActionPlanner` in ExpenseCore
    Return the first three distinct active categories of the suggestion followed by the card's quick set, and none for a payment without a valid amount or a possible duplicate.
    - _Requirements: 18.5, 35.1, 35.2, 35.3_
  - [x] 22.2 Write property test for Property 31: Notification category actions (PBT)
    Generate expenses, suggestions, quick sets and active-category sets for at least 200 iterations and verify the order, the limit, the exclusions and that a stale action changes nothing.
    - _Requirements: 35.1, 35.2, 35.3, 35.6, 35.7_
  - [x] 22.3 Register notification categories and attach them when posting
    Extend `NotificationCentering` with bounded `registeredCategories()` and `setCategories(_:)`, build one category per action list (`pending.actions.<ids>`, `assign.<uuid>` buttons and a foreground `choose`), keep the 24 most recent, and use current categories and quick sets for every new notification.
    - _Requirements: 35.1, 35.3, 35.4, 35.9, 35.10_
  - [x] 22.4 Handle category actions in the background
    In the notification delegate, open the store through the shared session, assign through the notifying repository only while the payment is pending and the category active, post again with fresh actions when the category became inactive, do nothing for filed or deleted payments, and complete within the `answer(within:)` bounds.
    - _Requirements: 27.11, 35.5, 35.6, 35.7_
  - [x] 22.5 Add notification action integration tests and the device check
    Cover registration, background assign with badge and notification removal, stale and inactive actions, amountless and duplicate payments and changed quick sets through the fake center. On the iPhone, file a real payment from its Lock Screen notification. Ensure all tests pass, ask the user if questions arise.
    - _Requirements: 35.1, 35.3, 35.5, 35.6, 35.7, 35.10_
- [ ] 25. Differentiate text with shared text roles
  Give headings, amounts, labels, values, details, statuses, hints and links their own Text_Role, split label-and-value sentences into separate texts, and show comparisons as Change_Badges on every existing screen.
  - _Requirements: 26.6, 26.7, 37.1, 37.2_
  - [x] 25.1 Implement `ChangeDirection` in ExpenseCore
    Derive more, less or the same from an exact `Decimal` difference, and use it where the presenters now pick between the "more", "less" and "same" strings.
    - _Requirements: 37.6_
  - [x] 25.2 Build the text roles and shared text components
    Add `TapSpendApp/Style/` with `TextRole` and `.textRole(_:)` per the design's Text roles table, `AmountText`, `FigureView`, `ChangeBadge`, `StepBadge` and `SectionTitle`, the numeric content transition with Reduce Motion, and a Debug-only type specimen screen behind `-tapspend.uiTest.typeSpecimen YES`. Unit-test the role mapping, the amount roles' rounded monospaced digits and the badge tones and symbols.
    - _Requirements: 37.1, 37.2, 37.3, 37.6, 37.14, 37.15, 37.17, 37.18_
  - [x] 25.3 Split labels and values in the presenters
    Return `FigureText` and `ChangeText` from the Home summary, the Insights totals and extras, the pace section and the chart readouts instead of sentences; split the String Catalog keys into labels and formats, keep combined accessibility labels with the label first, and update the `catalogKeys` lists and the model tests.
    - _Requirements: 37.4, 37.6, 37.13_
  - [x] 25.4 Apply the text roles to Home and Insights
    One Hero_Amount with an Eyebrow per card, Key_Figures in a two-column grid that stacks at accessibility sizes, Change_Badges, Section_Titles, ranking rows with Row_Title, Row_Detail, Row_Amount and Row_Meta, Chart_Labels and Hints under the charts, and Links for See all and Show payments.
    - _Requirements: 37.5, 37.6, 37.7, 37.8, 37.10, 37.11, 37.13, 37.14, 37.16_
  - [x] 25.5 Apply the text roles to Activity, the Pending Inbox, the picker and the expense form
    Rows show the merchant as Row_Title, category and card as Row_Detail, the amount as Row_Amount and the time as Row_Meta; day headers, the chart and its selection chip, the picker header's Hero_Amount, and Status for Amount needs review and Possible duplicate; missing merchant and card at the secondary level.
    - _Requirements: 37.3, 37.8, 37.9, 37.13, 37.14_
  - [x] 25.6 Apply the text roles to Settings, its pages, the Automation_Guide and onboarding
    Native section headers and footers with Hint footers, two-line rows with Row_Title and Row_Detail on the Cards, Categories, Quick categories and Data management pages, numbered Step_Number badges and Markdown-emphasized control and field names in the Automation_Guide and onboarding, and Links to Owning_Screens.
    - _Requirements: 37.7, 37.8, 37.10, 37.11, 37.12_
  - [x] 25.7 Add the text-role guard and the text hierarchy UI checks
    Add `scripts/ci/check-text-roles.sh` with its allow-list and shell test, run it in `core.yml` and the local checks of `workflow.md`, add one UI test that reads the figure pairs and a Change_Badge, and capture the type specimen and the main screens in the screenshot tours in light mode at the default size, dark mode at accessibility XL and light mode at AX5; fix any clipping or lost hierarchy.
    - _Requirements: 37.1, 37.4, 37.6, 37.14, 37.17_
  - [ ] 25.8 Checkpoint: review the text hierarchy on the iPhone
    Run all suites in CI. On the iPhone, the owner looks at Home, Insights, Activity, the picker, a pending notification's picker and the Automation_Guide at his usual text size, then with Bold Text and a larger text size. Ensure all tests pass, ask the user if questions arise.
    - _Requirements: 37.2, 37.5, 37.14_
- [ ] 23. Back up, restore and export
  Let the user save a Backup_File, restore it after validation in one transaction, and export payments as CSV, all through the system file exporter.
  - _Requirements: 36.1, 36.15_
  - [ ] 23.1 Implement `BackupDocument`, `BackupCodec` and `CSVExporter` in ExpenseCore
    Encode format version 1 with sorted keys, ISO 8601 dates and canonical amounts; decode and validate everything before returning a `BackupIssue`; write RFC 4180 CSV with the formula prefix rule.
    - _Requirements: 18.5, 36.3, 36.4, 36.5, 36.6, 36.12, 36.13, 36.14_
  - [ ] 23.2 Write property test for Property 32: Backup round trip and validation (PBT)
    Generate store contents with Unicode text, boundary amounts and dates, multi-alias cards and card quick sets for at least 500 iterations; verify the round trip and that each single corruption is rejected with its issue.
    - _Requirements: 36.2, 36.3, 36.4, 36.5, 36.6, 36.11, 36.12_
  - [ ] 23.3 Write property test for Property 33: CSV export (PBT)
    Generate expenses with commas, quotes, line breaks, emoji and formula-like text for at least 200 iterations and read the CSV back with a reference RFC 4180 reader.
    - _Requirements: 36.13, 36.14_
  - [ ] 23.4 Add `snapshotAll` and `restore` to the repository and the coordinator
    Read every record into a `BackupDocument`, and restore by deleting like reset and inserting the file's records in one transaction; then apply the reset side effects through `DestructiveActionCoordinator`. Add a store round-trip test against a real temporary SQLite store.
    - _Requirements: 36.2, 36.8, 36.9, 36.10, 36.11_
  - [ ] 23.5 Build the Backup section of Data management
    Add Create backup and Export payments through `.fileExporter`, Restore through `.fileImporter` with validation messages and a confirmation dialog that states both counts, and the date of the last saved backup.
    - _Requirements: 25.13, 36.1, 36.5, 36.6, 36.7, 36.15, 36.16_
  - [ ] 23.6 Add backup, restore and export integration and UI tests
    Cover restore rollback on a failed save, notification and badge after restore, invalid and newer-version files, the confirmation counts and the CSV contents, using Debug-only bundled fixture files instead of the system file picker.
    - _Requirements: 36.4, 36.5, 36.6, 36.7, 36.8, 36.9, 36.10, 36.13_
  - [ ] 23.7 Checkpoint: back up, reinstall and restore on the iPhone
    Run all suites in CI. On the iPhone, save a backup to Files, reinstall, restore it and compare the counts; open an exported CSV in Numbers. Ensure all tests pass, ask the user if questions arise.
    - _Requirements: 36.2, 36.8, 36.11, 36.13_
- [ ] 17. Add optional budgets
  Add recurring overall or per-category limits configured only in Settings › Budgets, with read-only progress and gentle optional notifications.
  - _Requirements: 31.1, 31.5_

  - [ ] 17.1 Implement budgets, limit history and the Budget Evaluator
    Add `Budget`, `BudgetLimitRevision`, `BudgetEvaluator` periods and evaluations through the Period_Resolver and the Insights Aggregator, validation (limit > 0, unique scope/kind/currency) and `limitNotificationDue`.
    - _Requirements: 18.5, 31.2, 31.3, 31.4, 31.7, 31.8, 31.9, 31.10, 31.11, 31.12, 31.13, 31.14, 31.15, 31.16, 31.27_

  - [ ] 17.2 Write property test for Property 21: Budget period inheritance (PBT)
    Generate creation times, revision sequences and evaluation instants for at least 100 iterations and verify the limit in force per period and that edits leave ended periods unchanged.
    - _Requirements: 31.2, 31.7, 31.9, 31.10_

  - [ ] 17.3 Write property test for Property 22: Exactly one evaluation per Budget_Period (PBT)
    Generate kinds, calendars, first weekdays and daylight-saving zones for at least 500 iterations and verify contiguous, non-overlapping periods that match the Period_Resolver.
    - _Requirements: 31.7, 31.8, 31.15_

  - [ ] 17.4 Write property test for Property 23: Budget progress equals the aggregator total (PBT)
    Generate mixed-currency, mixed-category and pending expenses for at least 500 iterations and compare spent, remaining and over-limit with the Insights Aggregator.
    - _Requirements: 31.11, 31.12, 31.13, 31.14, 31.16, 31.18, 31.27_

  - [ ] 17.5 Persist budgets and extend Reset all data
    Add `BudgetRecord` and `BudgetLimitRecord` with same-period revision replacement, repository commands and integrity cleanup. Make reset delete all budgets. Add budgets with their limit history to the Backup_File (format version 2; version-1 files restore with no budgets).
    - _Requirements: 25.8, 31.2, 31.9, 31.24, 31.25, 36.2, 36.12_

  - [ ] 17.6 Build the Budgets page in Settings
    Add the list, an add sheet (scope, kind, currency defaulting to the Default_Currency, limit, notification off), a detail page with the editable limit and notification and the last 12 evaluations, delete with confirmation, and archived labels.
    - _Requirements: 25.13, 31.2, 31.3, 31.4, 31.5, 31.19, 31.24, 31.25, 31.26_

  - [ ] 17.7 Show read-only budget progress on Home and Insights and in the pace section
    Add Home rings and Insights bars with spent, limit and remaining or over-limit amounts that link to the Budget's page, the budget remaining per day in the Insights pace section, and the limit as a horizontal rule on the cumulative chart.
    - _Requirements: 26.2, 27.7, 31.6, 31.17, 31.18, 32.5_

  - [ ] 17.8 Implement budget limit notifications
    Add `BudgetAlertCoordinator` on data changes and activation. Post `budget.<id>.<period>` passive, silent notifications once per period, store `lastNotifiedPeriodStart`, and remove notifications on delete and reset.
    - _Requirements: 25.17, 31.20, 31.21, 31.22, 31.23, 31.25_

  - [ ] 17.9 Write property test for Property 24: At most one limit notification per Budget_Period (PBT)
    Generate event sequences, spent amounts and clocks across periods for at least 100 iterations with an injected notification client, and verify one notification at the first event that reaches the limit and none otherwise.
    - _Requirements: 31.20, 31.21_

  - [ ] 17.10 Add budget integration and UI tests
    Cover the no-budget app, validation, editing limits mid-period, past evaluations, archived categories, progress links, notification permission denial and reset.
    - _Requirements: 31.1, 31.3, 31.4, 31.6, 31.9, 31.10, 31.17, 31.19, 31.22, 31.25, 31.26_

  - [ ] 17.11 Checkpoint: validate Spending pace and budgets
    Run all suites on Ubuntu and in CI and resolve failures. Ensure all tests pass, ask the user if questions arise.
    - _Requirements: 31.8, 31.16, 32.3, 32.5_

- [ ] 18. Add optional merchant rules
  Let the user create "Always file ‹merchant› as ‹category›" rules from the picker or Settings, edited only in Settings › Merchant rules.
  - _Requirements: 30.6, 30.15_

  - [ ] 18.1 Implement the Merchant Rule matcher and validation
    Add `MerchantRule` and `MerchantRuleMatcher.autoCategory`/`suggestion` (active category, valid amount, not a possible duplicate) and unique normalized-merchant validation, and feed the rule suggestion into `PickerReducer`.
    - _Requirements: 18.5, 30.7, 30.8, 30.10, 30.11, 30.12, 30.14_

  - [ ] 18.2 Write property test for Property 20: Merchant rule application (PBT)
    Generate captures, rule sets, merchant variants and active-category sets for at least 100 iterations and verify filing, pending outcomes, the suggestion and archive/restore behavior.
    - _Requirements: 30.8, 30.10, 30.11, 30.12, 30.14_

  - [ ] 18.3 Update the property test for amended Property 9: No implicit category assignment (PBT)
    Extend the task 3.10 test with generated rule sets, the rule switch and rule suggestions for at least 100 iterations, and verify that only `choose` or capture-time rule filing sets a category.
    - _Requirements: 10.9, 30.15_

  - [ ] 18.4 Persist rules and apply them in the capture transaction
    Add `MerchantRuleRecord` with a unique index, look up one rule per capture, set the category and `categorizedAt`, report `filedByRuleCategoryID`, skip the picker and notification with a category dialog, and make reset delete all rules. Add rules to the Backup_File (next format version; older files restore with no rules).
    - _Requirements: 25.8, 30.8, 30.9, 30.10, 30.12, 30.16, 30.17, 36.2, 36.12_

  - [ ] 18.5 Add rule creation and the read-only rule to the Category Picker
    Show an "Always file ‹merchant› here" toggle that starts off for every payment and creates the rule in the same transaction as `assign`. When a rule exists, show "Rule: ‹category›" read-only with a link to Settings › Merchant rules.
    - _Requirements: 30.2, 30.3, 30.4, 30.11_

  - [ ] 18.6 Build the Merchant rules page in Settings
    Add the list, an add sheet with duplicate validation that links to the existing rule, category change, swipe delete, and an inactive state with fix actions when the rule's category is archived.
    - _Requirements: 30.5, 30.6, 30.7, 30.13, 30.17_

  - [ ] 18.7 Add merchant rule integration and UI tests
    Cover filing a captured payment, amountless and duplicate captures, archived and restored categories, rule creation from the picker, the read-only rule link, duplicates and deletion that keeps past categories.
    - _Requirements: 30.2, 30.3, 30.4, 30.7, 30.8, 30.9, 30.10, 30.12, 30.13, 30.14, 30.17_

- [ ] 19. Validate the complete amended journey
  Prove the redesigned app end to end in CI and on the iPhone before App Lock and hardening.
  - _Requirements: 26.1, 27.1_

  - [ ] 19.1 Checkpoint: run the full amended journey in CI
    Run Simulator UI tests from onboarding through complete, partial and empty captures, the picker and rule filing, Activity search, swipes and chart selection, drill-down, Insights and pace, notification category actions, budgets, merging, deletion, reset, backup and restore, including the journey of superseded 9.6. Ensure all tests pass, ask the user if questions arise.
    - _Requirements: 1.7, 10.4, 12.7, 14.10, 14.13, 23.3, 24.7, 25.8, 27.1, 30.8, 31.17, 32.2_

  - [ ] 19.2 Checkpoint: validate the amended journey on the iPhone
    Install the CI build, make real payments with UBB, Revolut and the meal voucher card, verify cards from payments and a merge, a rule-filed payment, a budget notification and smooth Activity scrolling. Ensure all tests pass, ask the user if questions arise.
    - _Requirements: 22.3, 24.1, 24.7, 26.9, 29.4, 30.9, 31.20_

- [ ] 10. Implement App Lock and the privacy cover
  Add an injectable LocalAuthentication adapter and lock state machine that never blocks background capture.
  - _Requirements: 15.1, 15.2, 16.6_

  - [ ] 10.1 Implement App Lock availability, settings and foreground authentication
    Keep the lock disabled by default, authenticate with device-owner authentication on every foreground transition, offer Retry after cancellation or failure, and disable the setting with an explanation when no device passcode exists. While the lock is on, register the notification Category_Actions with `.authenticationRequired`.
    - _Requirements: 15.1, 15.2, 15.6, 15.7, 35.8_

  - [ ] 10.2 Implement the privacy cover and the recent-capture picker-only session
    Cover inactive and background snapshots, allow only the picker for a pending expense captured within ten minutes, end that limited session on navigation and require authentication before any other content.
    - _Requirements: 15.3, 15.4, 15.5_

  - [ ] 10.3 Add App Lock lifecycle and edge-case tests
    Inject supported, unavailable, success, failure and cancellation results; test every scene transition, the exact ten-minute boundary, picker departure and uninterrupted locked-device capture persistence.
    - _Requirements: 15.2, 15.3, 15.4, 15.5, 15.6, 15.7, 16.7_

- [ ] 11. Harden privacy, repository safety, accessibility and device behavior
  Complete release-quality code and test work while keeping App Store submission out of scope.
  - _Requirements: 9.7, 16.1, 16.2, 16.3, 16.4, 16.5, 16.6, 16.8, 21.1_

  - [ ] 11.1 Enforce privacy, entitlement, repository and resource-use constraints
    Audit linked packages and frameworks, the privacy manifest, Info.plist, entitlements, background modes, network clients and tracked files; confirm free-Apple-ID signing; verify private `OSLog` interpolation; and run the repository safety guard, immutable-pin checks and forbidden-fixture tests in CI.
    - _Requirements: 16.1, 16.2, 16.3, 16.4, 16.5, 16.6, 16.8, 21.1, 21.3, 21.4, 21.5, 21.6_

  - [ ] 11.2 Complete native visual and accessibility polish
    Apply the shared visual system on every screen, including the four tabs, the Filter Row, the charts and the pace section, and the Budgets, Merchant rules, Cards and Data management pages. Check that the screens built after group 25 use the Text_Roles of Requirement 37 and pass the text-role guard. Add VoiceOver labels and order, Dynamic Type layouts, Reduce Motion, dark mode and minimum hit targets.
    - _Requirements: 1.1, 9.7, 10.1, 14.8, 17.6, 26.6, 26.7, 28.4, 37.1_

  - [ ] 11.3 Add the deterministic screenshot tour UI test
    Launch with fixed `-demoData` and visit every tab and Settings page, the picker states, the charts with a selection, the pace section and the data management and backup flows in light and dark mode at default and large Dynamic Type. Attach named screenshots for CI export and verify that reruns use no personal or random data.
    - _Requirements: 1.1, 10.1, 14.4, 14.8, 21.5, 26.6, 27.1_

  - [ ] 11.4 Complete the full UI regression suite
    Cover onboarding, the Automation Guide, injected and empty captures, fallback routing, the picker and merchant rules, the Pending Inbox, manual CRUD, the four tabs and Filter Row, Activity scrolling, chart selection and drill-down, budgets, pace, Cards merge, data management, backups and App Lock, using deterministic fixtures.
    - _Requirements: 1.1, 9.4, 10.4, 11.3, 12.1, 14.10, 15.2, 22.3, 23.3, 24.7, 25.8, 27.1, 28.5, 29.3, 30.8, 31.17, 32.2_

  - [ ] 11.5 Validate the complete app and signing reminders on the iPhone
    On iOS 26 or later, verify mapped fields and one-tap categorization with real payments, locked-device fallback, the one-second picker, Face ID, data kept after reinstall, the Signing_Expiry reminders, cards from payments, smooth Activity scrolling and a budget notification; check idle activity with `idevicesyslog`.
    - _Requirements: 6.4, 8.1, 9.1, 9.2, 9.7, 10.4, 15.2, 16.6, 16.7, 19.3, 19.6, 19.7, 19.8, 22.3, 24.1, 26.9, 29.4, 31.20_

  - [ ]* 11.6 Add Bulgarian localization
    Translate the String Catalog, automation instructions, intent dialogs, notification text, validation messages and accessibility labels into Bulgarian, then run localization completeness and truncation checks.
    - _Requirements: 17.6_

  - [ ] 11.7 Pre-cleanup checkpoint: run all required product and repository validation
    Run every required property, unit, integration and UI test; build all cross-platform targets on Ubuntu and TapSpend in macOS CI; verify no unapproved runtime dependency, entitlement, permission, secret or personal artifact; and resolve every required check before preparing cleanup.
    - _Requirements: 9.7, 16.1, 16.2, 16.3, 16.4, 16.5, 16.6, 16.8, 17.6, 18.2, 18.3, 21.1, 21.3, 21.4, 21.5, 21.6_

- [ ] 12. Build the retained Install Kit and clean the development environment
  Preserve the minimum weekly USB reinstall capability, then safely remove only the development items added for TapSpend.
  - _Requirements: 19.10, 20.4, 20.5, 20.6, 20.8_

  - [ ] 12.1 Implement and run Install Kit preparation
    Add `scripts/prepare-install-kit.sh`. Verify the checksum of the pinned xtool AppImage (the official-commit build with the PR #539 anisette fix, replacing 1.24.0) and of the latest tested IPA. Copy xtool, the local installer, the IPA, metadata recording the xtool commit, and instructions (including `XTL_OMNISETTE_URL`, default ani.sidestore.io) atomically into ignored `install-kit/`. Include no credential and fail without every component.
    - _Requirements: 19.10, 19.11, 19.12, 20.5, 20.8, 21.1_

  - [ ] 12.2 Implement the dry-run-first cleanup script
    Add `scripts/dev-cleanup.sh` using the compiled cleanup plan. Default to no-change output; require `--apply` plus typed confirmation; verify the Install Kit first; simulate APT removals and skip unsafe dependency cascades; remove only project-added/removable Swift toolchains, swiftly/profile block, Swift APT libraries, SwiftPM caches and project build output; explicitly preserve GitHub CLI/login, VS Code/Swift extension, libimobiledevice utilities, xtool/login and usbmuxd; and report removed, skipped and failed items.
    - _Requirements: 20.4, 20.5, 20.6, 20.7, 20.8, 20.9_

  - [ ] 12.3 Add sandboxed setup and cleanup integration tests
    Run setup and cleanup against temporary fake home, package-manager and command adapters; verify manifest origin/retention completeness, no emulator installation, default dry run, every incomplete-kit case, Swift-only removal selection, unsafe-APT refusal, preservation of GitHub/editor/iPhone tooling and complete success/failure reports.
    - _Requirements: 20.1, 20.2, 20.3, 20.4, 20.5, 20.6, 20.7, 20.8, 20.9_

  - [ ] 12.4 Validate the standalone Install Kit before cleanup
    Use an isolated `PATH` without Swift or GitHub CLI to run the retained installer preflight, including the pinned xtool commit-build check, without contacting GitHub. Then connect the iPhone and reinstall the local IPA through Apple's signing service, and confirm the same effective bundle identity and the preserved sentinel expense.
    - _Requirements: 19.3, 19.10, 19.11, 19.12, 20.5_

  - [ ] 12.5 Final checkpoint: apply cleanup with explicit user confirmation
    Present the real cleanup dry run and risk summary, wait for explicit confirmation, run `dev-cleanup.sh --apply`, verify Swift/compiler, Swift-specific libraries/caches and build output are gone, verify source/Git/spec/history, GitHub CLI/login, VS Code/Swift extension, libimobiledevice utilities, usbmuxd, xtool/login and Install Kit remain, and perform one final USB reinstall from the kit.
    - _Requirements: 19.10, 20.4, 20.5, 20.6, 20.7, 20.8, 20.9_

- [ ] 24. Recurring payments (to be discussed)
  Placeholder only. Detect payments to the same merchant with a similar amount at a regular interval, list them with the next expected date and flag price changes. Do not implement until its scope, requirements and design are agreed with the user and added to the spec.
  - _Requirements: to be defined_
- [ ] 20. Home Screen widget (to be discussed)
  Placeholder only. Do not implement until its scope, requirements and design are agreed with the user and added to the spec; check first whether a widget extension and shared store work with free Apple ID signing.
  - _Requirements: to be defined_

## Notes

- Swift 6.4.3 and swiftly 1.2.0 were installed for this project; usbmuxd was already present. The initial manifest must record those origins and mark only Swift-specific items removable.
- `gh` and the VS Code Swift extension are not currently on `PATH` or installed according to the latest probe. If setup adds them, they are protected and remain after cleanup, along with any future GitHub login.
- The public GitHub repository `pypetrov/TapSpend` already exists. The user explicitly authorized committing each completed leaf task, including the spec, and pushing directly to `main`; each push must be followed by required GitHub Actions checks before task completion.
- iOS Simulator runs only on GitHub's disposable `xcode-27` runner. No local emulator, macOS VM or Xcode SDK is installed on Ubuntu.
- Device tasks 6.8, 11.5, 12.4, 12.5, 13.12, 15.12, 19.2, 21.8, 22.5 and 23.7 need the iPhone connected over USB, pre-existing usbmuxd, pinned xtool and Developer Mode. Free Apple ID builds must be refreshed every 7 days.
- Task 11.6 is optional, and superseded tasks 9.5 and 9.6 are marked optional so that they are skipped. All other leaf tasks are required. Task 12.5 is an autopilot pause: deleting development tools requires a final dry-run review and explicit confirmation. Task 20 is also a pause: the widget is to be discussed and must not be implemented yet.
- Amendment 2026-12-20: groups 13–19 implement Requirements 22–32 and keep their IDs out of numeric order so that existing IDs 10–12 stay stable. Completed tasks are unchanged. Completed task 7.5 built manual card registration, which 13.9 removes (criteria 8.6 and 8.7 are superseded).
- The xtool pin moves from 1.24.0 to a checksum-pinned build of the official commit with the anisette fix (PR #539, `XTL_OMNISETTE_URL`, default ani.sidestore.io) until the next official release. The installer script change (task 6.7) is handled separately; 12.1 and 12.4 carry the new pin into the Install Kit.
- iCloud sync, SideStore/on-device re-signing and App Store submission are out of scope.
- Amendment 2026-12-26: groups 21 (interactive charts and drill-down), 22 (notification category actions) and 23 (backup, restore and CSV export) implement Requirements 33 to 36. Group 16 now builds the Spending pace section on Insights instead of a page (16.3 to 16.5 renumbered). The groups run in the order they appear in this file: 21, 16, 22, 23, 17, 18, 19, 10, 11, 12, then the discussion pauses 24 (recurring payments) and 20 (widget).
- Device tasks added by the 2026-12-26 amendment: 21.8, 22.5 and 23.7. Task 24 is a pause like task 20.

## Task Dependency Graph

```json
{
  "waves": [
    { "id": 0, "tasks": ["1.1", "1.2", "1.3"] },
    { "id": 1, "tasks": ["1.4", "1.5", "2.1"] },
    { "id": 2, "tasks": ["1.6", "1.7", "2.2", "2.6", "3.1", "4.1"] },
    { "id": 3, "tasks": ["2.3", "2.4", "2.5", "2.7", "2.8", "3.2", "3.3", "4.2"] },
    { "id": 4, "tasks": ["3.4", "3.5", "3.6", "3.7", "3.8", "3.9", "3.10", "3.11", "4.3", "4.4", "4.5", "4.6"] },
    { "id": 5, "tasks": ["4.7"] },
    { "id": 6, "tasks": ["5.1"] },
    { "id": 7, "tasks": ["5.2"] },
    { "id": 8, "tasks": ["5.3", "5.4"] },
    { "id": 9, "tasks": ["5.5", "5.7", "5.8"] },
    { "id": 10, "tasks": ["5.6"] },
    { "id": 11, "tasks": ["5.9"] },
    { "id": 12, "tasks": ["6.1", "6.2"] },
    { "id": 13, "tasks": ["6.3", "6.4"] },
    { "id": 14, "tasks": ["6.5"] },
    { "id": 15, "tasks": ["6.6"] },
    { "id": 16, "tasks": ["6.7", "7.2", "7.3", "7.4", "7.5"] },
    { "id": 17, "tasks": ["6.8", "7.1"] },
    { "id": 18, "tasks": ["7.6"] },
    { "id": 19, "tasks": ["7.7"] },
    { "id": 20, "tasks": ["8.1", "8.5", "8.6"] },
    { "id": 21, "tasks": ["8.2"] },
    { "id": 22, "tasks": ["8.3", "8.4"] },
    { "id": 23, "tasks": ["8.7"] },
    { "id": 24, "tasks": ["8.8"] },
    { "id": 25, "tasks": ["9.1", "9.2"] },
    { "id": 26, "tasks": ["9.3"] },
    { "id": 27, "tasks": ["9.4"] },
    { "id": 28, "tasks": ["9.5"] },
    { "id": 29, "tasks": ["9.6"] },
    { "id": 30, "tasks": ["9.7"] },
    { "id": 31, "tasks": ["9.8"] },
    { "id": 32, "tasks": ["13.1", "13.3", "13.6"] },
    { "id": 33, "tasks": ["13.2", "13.4", "13.7", "13.8"] },
    { "id": 34, "tasks": ["13.5"] },
    { "id": 35, "tasks": ["13.9"] },
    { "id": 36, "tasks": ["13.10"] },
    { "id": 37, "tasks": ["13.11"] },
    { "id": 38, "tasks": ["13.12"] },
    { "id": 39, "tasks": ["14.1"] },
    { "id": 40, "tasks": ["14.2", "14.3"] },
    { "id": 41, "tasks": ["14.4"] },
    { "id": 42, "tasks": ["14.5"] },
    { "id": 43, "tasks": ["14.6"] },
    { "id": 44, "tasks": ["14.7"] },
    { "id": 45, "tasks": ["15.1", "15.2"] },
    { "id": 46, "tasks": ["15.3", "15.4", "15.5"] },
    { "id": 47, "tasks": ["15.7"] },
    { "id": 48, "tasks": ["15.8"] },
    { "id": 49, "tasks": ["15.6"] },
    { "id": 50, "tasks": ["15.9"] },
    { "id": 51, "tasks": ["15.10", "15.11"] },
    { "id": 52, "tasks": ["15.12"] },
    { "id": 53, "tasks": ["21.1", "21.2"] },
    { "id": 54, "tasks": ["21.3", "21.4"] },
    { "id": 55, "tasks": ["21.5"] },
    { "id": 56, "tasks": ["21.6"] },
    { "id": 57, "tasks": ["21.7"] },
    { "id": 58, "tasks": ["21.8"] },
    { "id": 59, "tasks": ["16.1"] },
    { "id": 60, "tasks": ["16.2", "16.3", "16.4"] },
    { "id": 61, "tasks": ["16.5"] },
    { "id": 62, "tasks": ["22.1"] },
    { "id": 63, "tasks": ["22.2", "22.3"] },
    { "id": 64, "tasks": ["22.4"] },
    { "id": 65, "tasks": ["22.5"] },
    { "id": 66, "tasks": ["23.1"] },
    { "id": 67, "tasks": ["23.2", "23.3", "23.4"] },
    { "id": 68, "tasks": ["23.5"] },
    { "id": 69, "tasks": ["23.6"] },
    { "id": 70, "tasks": ["23.7"] },
    { "id": 71, "tasks": ["17.1"] },
    { "id": 72, "tasks": ["17.2", "17.3", "17.4", "17.5"] },
    { "id": 73, "tasks": ["17.6"] },
    { "id": 74, "tasks": ["17.7"] },
    { "id": 75, "tasks": ["17.8"] },
    { "id": 76, "tasks": ["17.9", "17.10"] },
    { "id": 77, "tasks": ["17.11"] },
    { "id": 78, "tasks": ["18.1"] },
    { "id": 79, "tasks": ["18.2", "18.3", "18.4"] },
    { "id": 80, "tasks": ["18.5"] },
    { "id": 81, "tasks": ["18.6"] },
    { "id": 82, "tasks": ["18.7"] },
    { "id": 83, "tasks": ["19.1"] },
    { "id": 84, "tasks": ["19.2"] },
    { "id": 85, "tasks": ["10.1"] },
    { "id": 86, "tasks": ["10.2"] },
    { "id": 87, "tasks": ["10.3"] },
    { "id": 88, "tasks": ["11.1", "11.2"] },
    { "id": 89, "tasks": ["11.3", "11.4", "11.5", "11.6"] },
    { "id": 90, "tasks": ["11.7"] },
    { "id": 91, "tasks": ["12.1", "12.2"] },
    { "id": 92, "tasks": ["12.3"] },
    { "id": 93, "tasks": ["12.4"] },
    { "id": 94, "tasks": ["12.5"] },
    { "id": 95, "tasks": ["24"] },
    { "id": 96, "tasks": ["20"] }
  ]
}
```
