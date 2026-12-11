# Implementation Plan

## Overview

Implement TapSpend in dependency order: scaffold the package, XcodeGen project and CI; build and test the cross-platform core on Ubuntu; add local persistence and the Apple Pay capture path; validate capture early on the real iPhone; build the native user experience; then complete privacy, accessibility and device validation. Parent checklist items group related work; only their numbered leaf subtasks appear in the dependency graph.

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

- [ ] 2. Implement the ExpenseCore monetary domain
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

  - [ ] 2.5 Write property test for Property 5: Invalid amount rejection (PBT)
    Generate digit-free text, zero and negative representations and conflicting currency indicators for at least 100 iterations and verify that no `Money` is produced.
    - _Requirements: 7.7, 7.8, 7.9_

  - [ ] 2.6 Implement provisioning-profile expiry parsing and the reinstall reminder policy
    Add a Foundation-only parser that extracts `ExpirationDate` from an embedded mobile provisioning profile and a clock-injected policy for hidden, under-48-hour and expired states, including the 24-hour notification date.
    - _Requirements: 18.4, 19.6, 19.7, 19.8, 19.9_

  - [ ] 2.7 Add signing-expiry example and edge-case tests
    Cover absent profiles, malformed CMS/plist data, exact 48-hour and 24-hour boundaries, already-expired profiles and Simulator builds with no profile.
    - _Requirements: 19.6, 19.7, 19.9_

  - [ ] 2.8 Write property test for Property 16: Signing-expiry threshold invariant (PBT)
    Generate profile expiration dates, wrapper bytes and clocks for at least 500 iterations and verify exact extraction plus hidden, visible and expired policy states.
    - _Requirements: 18.4, 19.6_

- [ ] 3. Implement ExpenseCore normalization and categorization policies
  Add the pure policy layer used by capture, repositories and view models so platform code cannot duplicate business rules.
  - _Requirements: 2.3, 3.1, 4.1, 6.8, 8.3, 10.7, 11.2, 18.4_

  - [ ] 3.1 Implement the built-in category catalog, category validator, text normalization and card matching
    Define stable IDs and metadata for all built-in categories, validate trimmed grapheme length and active-name uniqueness, normalize Wallet and merchant text, and match cards by an immutable canonical Wallet name.
    - _Requirements: 2.1, 2.3, 2.4, 8.1, 8.2, 8.3, 8.4, 8.6, 8.7_

  - [ ] 3.2 Implement the Quick Set state machine and resolver
    Support add, remove, reorder, reset and archive commands; enforce 1–7 distinct active categories; protect the default set; delete empty card overrides; and resolve card-specific or default ordered categories.
    - _Requirements: 3.1, 3.2, 3.3, 3.4, 3.5, 3.6, 3.7, 4.1, 4.2, 4.3, 4.4, 4.5, 4.6_

  - [ ] 3.3 Implement duplicate detection, category suggestion, picker state reduction and pending sorting
    Add the exact 60-second duplicate predicate, newest-`categorizedAt` merchant suggestion, explicit-only picker assignment reducer and deterministic oldest-first pending order.
    - _Requirements: 6.8, 10.7, 10.8, 10.9, 11.2_

  - [ ] 3.4 Write property test for Property 1: Category validation invariant (PBT)
    Generate Unicode names and active catalogs for at least 100 iterations and verify the length, uniqueness and rejected-mutation invariants.
    - _Requirements: 2.3, 2.4_

  - [ ] 3.5 Write property test for Property 2: Quick-set state-machine invariant (PBT)
    Generate valid states and command sequences for at least 500 iterations and verify size, uniqueness, active membership, order preservation, archive cleanup and unchanged rejected state.
    - _Requirements: 3.1, 3.2, 3.3, 3.4, 3.6, 3.7, 4.4, 4.6_

  - [ ] 3.6 Write property test for Property 3: Quick-category resolution (PBT)
    Generate default sets, card overrides and optional card IDs for at least 100 iterations and verify exact override or fallback selection and ordering.
    - _Requirements: 4.1, 4.2, 4.3_

  - [ ] 3.7 Write property test for Property 6: Wallet and merchant normalization (PBT)
    Generate case, whitespace and diacritic variants for at least 500 iterations and verify equivalence, idempotence and canonical card uniqueness.
    - _Requirements: 8.3, 8.7_

  - [ ] 3.8 Write property test for Property 7: Duplicate predicate equivalence (PBT)
    Generate capture pairs and time offsets around the 60-second boundary for at least 500 iterations and compare the detector to the specified reference predicate.
    - _Requirements: 6.8_

  - [ ] 3.9 Write property test for Property 8: Category suggestion recency and visibility (PBT)
    Generate merchant histories and quick sets for at least 100 iterations and verify newest matching category selection and exactly-once picker visibility.
    - _Requirements: 10.7, 10.8_

  - [ ] 3.10 Write property test for Property 9: No implicit category assignment (PBT)
    Generate pending payments and picker action sequences without `choose` for at least 100 iterations and verify that the category always remains nil.
    - _Requirements: 10.9_

  - [ ] 3.11 Write property test for Property 11: Pending ordering (PBT)
    Generate pending payments with arbitrary and tied dates for at least 100 iterations and verify permutation preservation, oldest-first ordering and UUID tie-breaking.
    - _Requirements: 11.2_

- [ ] 4. Implement ExpenseCore period and insights projections
  Add calendar-aware period values and immutable insights output models that drive SwiftUI without platform-specific calculation logic.
  - _Requirements: 13.1, 14.1, 18.4_

  - [ ] 4.1 Implement the Period Resolver
    Resolve all named and custom periods as local-calendar half-open intervals, use the configured first weekday, handle daylight-saving boundaries and return a typed error for reversed custom ranges.
    - _Requirements: 13.1, 13.2, 13.3, 13.4, 13.5, 13.6, 13.7, 13.8, 13.9_

  - [ ] 4.2 Implement the Insights Aggregator and reference implementation
    Filter by period, card and category; partition by currency; compute exact totals, shares and counts; group uncategorized and unknown records; select day or month chart granularity; and return deterministic breakdown and expense ordering.
    - _Requirements: 14.1, 14.2, 14.3, 14.4, 14.5, 14.6, 14.7, 14.8, 14.9, 14.11_

  - [ ] 4.3 Add period and insights example tests
    Cover all named periods, reversed custom ranges, DST examples, empty results, the 31/32-day chart boundary, selected-category pending exclusion and multi-currency examples.
    - _Requirements: 13.1, 13.3, 13.9, 14.8, 14.11, 14.12, 14.13_

  - [ ] 4.4 Write property test for Property 12: Period boundary and adjacency invariants (PBT)
    Generate instants, calendars, time zones and valid custom date pairs for at least 500 iterations and verify midnight, half-open, first-weekday and adjacent-period invariants.
    - _Requirements: 13.2, 13.3, 13.4, 13.5, 13.6, 13.7, 13.8_

  - [ ] 4.5 Write property test for Property 13: Insights reference-model equivalence and conservation (PBT)
    Generate expense collections and filter combinations for at least 500 iterations and compare membership, currency totals, breakdowns, counts, shares and conservation to the reference implementation.
    - _Requirements: 14.1, 14.2, 14.3, 14.4, 14.5, 14.6, 14.7, 14.11_

  - [ ] 4.6 Write property test for Property 14: Insight bucket partition and ordering (PBT)
    Generate periods and matching expenses for at least 500 iterations and verify granularity, exactly-one-bucket membership, total conservation and newest-first day groups.
    - _Requirements: 14.8, 14.9_

  - [ ] 4.7 Checkpoint: validate all cross-platform code on Ubuntu
    Run `swift build` and the complete `swift test` suite with Swift 6.4 on Ubuntu, including ExpenseCore and DevEnvironmentCore; fix all failures; and confirm that no Apple-only framework or runtime dependency enters either cross-platform target.
    - _Requirements: 16.5, 18.1, 18.2, 18.4, 20.2_

- [ ] 5. Implement the local persistence foundation
  Create the programmatic Core Data model and repository boundary that keep managed objects private and expose only immutable ExpenseCore values.
  - _Requirements: 6.2, 12.1, 16.7, 17.5_

  - [ ] 5.1 Configure the persistent store
    Build `PersistenceController` with the approved records and indexes in the app's Application Support directory, SQLite lightweight migration, automatic main-context merging, the launch-time integrity check, store-open recovery and `completeUntilFirstUserAuthentication` file protection.
    - _Requirements: 3.7, 4.6, 12.7, 16.7, 17.5_

  - [ ] 5.2 Implement idempotent category and default quick-set seeding
    Seed all built-ins and the five suggested defaults with stable IDs and a seed version, preserve user edits during later seed upgrades, and guarantee one nonempty default quick set.
    - _Requirements: 1.3, 2.1, 3.1_

  - [ ] 5.3 Implement the atomic automated capture transaction
    Parse or preserve the raw amount, normalize the merchant, register or match the card, calculate the possible-duplicate flag, insert a pending expense with timestamps and source, and update the last-capture timestamp in one command before returning its ID.
    - _Requirements: 5.4, 5.5, 6.2, 6.3, 6.4, 6.5, 6.6, 6.7, 6.8, 8.1, 8.2_

  - [ ] 5.4 Implement repository commands and observable queries
    Add manual create, edit and delete; category assignment; category, card and quick-set mutations including archive cleanup; active and historical resolution; pending and filtered queries; modification and categorization timestamps; and main-context change propagation.
    - _Requirements: 2.2, 2.5, 2.6, 2.7, 3.4, 3.5, 3.7, 4.5, 4.6, 8.4, 8.5, 8.6, 10.4, 12.1, 12.5, 12.6, 12.7_

  - [ ] 5.5 Implement discard and same-ID restoration
    Delete a pending expense while returning a full immutable snapshot, and restore that snapshot exactly through a repository command suitable for the five-second Undo flow.
    - _Requirements: 10.12, 10.13, 10.14_

  - [ ] 5.6 Write property test for Property 10: Discard/undo round trip (PBT)
    Persist generated pending snapshots, discard and restore them for at least 100 iterations, and verify the same UUID and every original persisted field.
    - _Requirements: 10.14_

  - [ ] 5.7 Write property test for Property 15: Exact decimal persistence round trip (PBT)
    Generate positive supported decimals and currencies for at least 500 iterations, persist, fetch and decode them through an in-memory Core Data store, and verify exact equality.
    - _Requirements: 17.5_

  - [ ] 5.8 Add Core Data integration and failure-path tests
    Test capture ordering, invalid and missing fields, unique card constraints, archive preservation, live updates, CRUD validation, the integrity check, migration and store-save failure handling.
    - _Requirements: 2.5, 2.6, 6.2, 6.4, 6.5, 8.7, 12.1, 12.3, 12.4, 12.5, 12.6, 12.7, 16.7_

  - [ ] 5.9 Checkpoint: validate persistence in the macOS CI job
    Run `ios.yml`, confirm the generated project builds without signing and all ExpenseCore and persistence tests pass, and fix schema, migration and strict-concurrency diagnostics.
    - _Requirements: 17.5, 18.3_

- [ ] 6. Integrate the application shell and the Apple Pay capture path
  Establish the dependency container, app lifecycle, root navigation and the event-driven route from Shortcuts to a persisted pending expense, then validate it on the iPhone.
  - _Requirements: 5.3, 6.1, 9.1, 16.6_

  - [ ] 6.1 Implement the app router, dependency container and root shell
    Add scene-ready route buffering, the Overview, Add and Settings destinations, modal and full-screen routing, app activation handling and the blocking retry screen for store-open failure.
    - _Requirements: 1.7, 9.4, 9.5, 12.7_

  - [ ] 6.2 Implement localized capture presentation and private diagnostics
    Format valid and missing amount, merchant and card values consistently for intent dialogs and notifications, keep all text in the String Catalog, and redact financial values from `OSLog`.
    - _Requirements: 6.9, 9.2, 16.1, 17.4, 17.6_

  - [ ] 6.3 Implement `LogApplePayPaymentIntent` and `CaptureCoordinator`
    Expose four optional text parameters, register the action in Shortcuts, persist through the repository, queue the picker route, use iOS 26 dynamic foreground continuation, fall back after denied or failed transitions, and return the localized amount and merchant dialog.
    - _Requirements: 5.3, 6.1, 6.2, 6.9, 9.1, 9.2, 9.3_

  - [ ] 6.4 Implement local notifications, notification routing and pending badges
    Request the approved authorization options, post one UUID-addressed fallback notification, route valid and stale responses, remove notifications after resolution and derive the app badge from the pending count.
    - _Requirements: 1.4, 9.2, 9.3, 9.4, 9.5, 9.6, 11.4_

  - [ ] 6.5 Add App Intent, coordinator, router and notification integration tests
    Verify intent metadata and discovery, persistence-before-presentation ordering, already-foreground behavior, denied and throwing continuation, notification denial, stale IDs, notification cleanup and badge updates.
    - _Requirements: 5.3, 6.1, 6.2, 6.9, 9.1, 9.2, 9.3, 9.4, 9.5, 9.6, 11.4_

  - [ ] 6.6 Checkpoint: run an injected capture smoke test in CI
    In the macOS CI job, invoke the capture coordinator with representative Wallet fields in the Simulator, confirm durable pending data and correct picker or fallback routing, and rerun the iOS unit suite.
    - _Requirements: 6.2, 6.4, 8.1, 9.1, 9.2_

  - [ ] 6.7 Implement and test the development-time iPhone installer
    Add `scripts/install-on-iphone.sh` with local-IPA and GitHub-artifact modes. Verify the IPA bundle ID, checksum, one unlocked/trusted iOS 26+ device, usbmuxd, pinned xtool 1.24.0 and saved authentication; never accept credentials as arguments; explain exact recovery for missing device or login; then sign and install over USB under a stable effective bundle ID. Add injected-probe shell tests for every preflight failure.
    - _Requirements: 19.2, 19.3, 19.4, 19.5, 21.1_

  - [ ] 6.8 Validate USB installation, data retention and the Wallet automation early
    Download the CI artifact, install it over the original Apple cable, create a sentinel manual expense, install a second build with the same xtool login, and confirm that the sentinel remains. Then create Transaction automations for available UBB, DSK and Revolut cards, make small payments, verify pending capture and picker or notification routing, and add the observed Wallet field formats as parser regressions.
    - _Requirements: 5.1, 6.1, 6.4, 8.1, 9.1, 9.2, 19.2, 19.3_

- [ ] 7. Build onboarding, automation setup and settings management
  Implement the persistent first-run flow and native management screens without an account or non-Apple runtime dependency.
  - _Requirements: 1.1, 1.2, 5.1, 16.5_

  - [ ] 7.1 Implement the resumable onboarding state machine and screens
    Present the privacy, quick-category, notification-permission, automation-guide and App Lock steps in order; save each completion; handle denied notifications; and route completed users to Home.
    - _Requirements: 1.1, 1.2, 1.3, 1.4, 1.5, 1.6, 1.7, 1.8_

  - [ ] 7.2 Implement the reusable Automation Guide and setup state
    Show exact Transaction automation, card selection, Run Immediately and field-mapping instructions; open Shortcuts; reuse the guide from Settings; show the pre-capture Home reminder; and display the latest automated capture timestamp.
    - _Requirements: 5.1, 5.2, 5.4, 5.5, 5.6_

  - [ ] 7.3 Implement category management UI
    List active and archived built-in and custom categories, add and edit validated name, symbol and color values, archive and restore with quick-set protection, and show category changes on historical expenses immediately.
    - _Requirements: 2.1, 2.2, 2.3, 2.4, 2.5, 2.6, 2.7, 3.6, 3.7_

  - [ ] 7.4 Implement default and per-card Quick Category editors
    Provide selection, the 1–7 limits, drag ordering, validation messages, card override creation and reset, and default fallback previews.
    - _Requirements: 3.1, 3.2, 3.3, 3.4, 3.5, 4.1, 4.2, 4.3, 4.4, 4.5, 4.6_

  - [ ] 7.5 Implement card and currency settings
    Add manual card registration, an immutable Wallet matching name with editable display name and color, duplicate-name validation, the EUR default and non-retroactive default-currency changes.
    - _Requirements: 8.4, 8.5, 8.6, 8.7, 17.1, 17.2, 17.3_

  - [ ] 7.6 Add onboarding and settings integration and UI tests
    Test each persisted resume point, denied-permission continuation, no-account operation, guide reuse and Shortcuts URL, reminder lifecycle, category validation and archive behavior, quick-set editing, card matching fields and currency preservation.
    - _Requirements: 1.1, 1.2, 1.4, 1.5, 1.6, 1.7, 1.8, 2.3, 2.6, 3.2, 3.3, 4.5, 5.2, 5.4, 5.6, 8.7, 17.2, 17.3_

  - [ ] 7.7 Checkpoint: validate first-run and configuration flows
    Run the onboarding and settings UI suite in CI from a clean store and from multiple partial states, then review the exported Dynamic Type and dark-mode screenshots.
    - _Requirements: 1.1, 1.7, 1.8, 5.1_

- [ ] 8. Build payment categorization, pending recovery and manual editing
  Implement the focused one-tap payment experience and every recovery path over the shared repository.
  - _Requirements: 10.1, 11.1, 12.1_

  - [ ] 8.1 Implement the Category Picker view model
    Project the formatted amount, merchant and card; resolve ordered card or default quick categories; add exactly-once suggestions; expose missing-card and missing-amount controls and the duplicate state; and keep category mutation behind an explicit choose command.
    - _Requirements: 4.1, 4.2, 4.3, 10.1, 10.2, 10.3, 10.7, 10.8, 10.9, 10.15, 10.16_

  - [ ] 8.2 Implement the native full-screen Category Picker UI
    Build the large payment header, colored card capsule, adaptive 1–7 tile grid, Suggested badge, More Categories list, validation and duplicate warning with SwiftUI, SF Symbols and native materials.
    - _Requirements: 9.7, 10.1, 10.2, 10.3, 10.8, 10.10, 10.15, 10.16_

  - [ ] 8.3 Implement one-tap assignment completion
    Persist the selected category, update `categorizedAt`, emit haptic confirmation, close the picker, remove its notification and refresh the pending badge and observed insights.
    - _Requirements: 10.4, 10.5, 10.6, 12.7_

  - [ ] 8.4 Implement Skip, Discard and five-second Undo
    Keep skipped expenses pending, delete on explicit discard, present an injected-clock Undo action for exactly five seconds, restore original values when invoked and remove notifications at the correct transition.
    - _Requirements: 9.6, 10.11, 10.12, 10.13, 10.14_

  - [ ] 8.5 Implement the Pending Inbox and Home pending recovery
    Show the pending count banner, list every pending expense oldest first, route a selection to the correct picker and keep the badge consistent.
    - _Requirements: 11.1, 11.2, 11.3, 11.4_

  - [ ] 8.6 Implement manual expense creation and editing
    Add locale-aware amount input; currency, category, date, card, merchant and note fields; current-date and default-currency defaults; required validation; save, edit and delete confirmations; and live repository updates.
    - _Requirements: 12.1, 12.2, 12.3, 12.4, 12.5, 12.6, 12.7, 17.2, 17.4_

  - [ ] 8.7 Add picker, pending and manual editor integration and UI tests
    Test card and default sets, suggested category placement, explicit-only assignment, missing fields, haptic invocation, close routing, Skip, Discard and Undo boundaries, the duplicate warning, pending order and navigation, and all manual validation and CRUD paths.
    - _Requirements: 9.6, 10.1, 10.2, 10.3, 10.4, 10.5, 10.6, 10.7, 10.8, 10.9, 10.10, 10.11, 10.12, 10.13, 10.14, 10.15, 10.16, 11.1, 11.2, 11.3, 11.4, 12.1, 12.3, 12.4, 12.5, 12.6, 12.7_

  - [ ] 8.8 Checkpoint: validate the complete capture-to-category recovery path
    In CI, exercise injected valid, invalid, duplicate and missing-card captures through the picker, Skip, Pending Inbox, category assignment, Discard and Undo and the manual fallback, and rerun all affected tests.
    - _Requirements: 6.4, 6.5, 6.6, 6.7, 10.4, 10.11, 10.14, 11.3, 12.1_

- [ ] 9. Build the Overview and Insights experience
  Connect ExpenseCore projections to native filters, charts, breakdowns and editable history.
  - _Requirements: 13.1, 14.1, 14.13_

  - [ ] 9.1 Implement period, card and category filter controls
    Provide all named and custom periods, keep the previous period after reversed custom dates, and apply all-or-one card and category selections.
    - _Requirements: 13.1, 13.9, 14.1, 14.2, 14.13_

  - [ ] 9.2 Implement per-currency totals and category and card breakdowns
    Render exact aggregate results, shares and counts, Uncategorized and Unknown card rows, deterministic descending order and a separate section for every currency.
    - _Requirements: 14.3, 14.4, 14.5, 14.6, 14.7, 14.11_

  - [ ] 9.3 Implement charts, grouped history, detail routing and the empty state
    Use Swift Charts for daily and monthly buckets, list matching expenses by newest day, open a selected expense in the editor and show an Add Expense action when no expense matches.
    - _Requirements: 14.8, 14.9, 14.10, 14.12_

  - [ ] 9.4 Connect live observation and launch defaults
    Select This month, all cards and all categories on launch, and recompute the snapshot after capture, assignment, edit, delete or restore without restarting the app.
    - _Requirements: 12.7, 14.13_

  - [ ] 9.5 Add Overview integration and UI tests
    Cover every filter, boundary dates, amountless pending exclusion, Uncategorized and Unknown grouping, multi-currency separation, chart granularity, ordering, the empty state, the editing route and live updates.
    - _Requirements: 13.9, 14.1, 14.2, 14.3, 14.4, 14.5, 14.6, 14.7, 14.8, 14.9, 14.10, 14.11, 14.12, 14.13_

  - [ ] 9.6 Checkpoint: validate the complete local-first user journey
    Run Simulator UI tests in CI from onboarding through automated and manual expense creation, categorization, filtering, editing and deletion, and verify that insights update without relaunch.
    - _Requirements: 1.7, 10.4, 12.7, 14.10, 14.13_

  - [ ] 9.7 Integrate signing-expiry status, Home reminder and local notification
    Read `embedded.mobileprovision` on activation, hide all expiry UI when unavailable, show remaining signing time on Home inside 48 hours, display the date in Settings, and replace one `signing-expiry` local notification scheduled 24 hours before expiration or immediately when already inside that window.
    - _Requirements: 19.6, 19.7, 19.8, 19.9_

  - [ ] 9.8 Add signing-expiry UI and notification integration tests
    Inject profiles and clocks to verify hidden, 48-hour, 24-hour and expired states; exact Settings formatting; single-notification replacement; and no expiry UI in unsigned Simulator builds.
    - _Requirements: 19.6, 19.7, 19.8, 19.9_

- [ ] 10. Implement App Lock and the privacy cover
  Add an injectable LocalAuthentication adapter and lock state machine that never blocks background capture.
  - _Requirements: 15.1, 15.2, 16.6_

  - [ ] 10.1 Implement App Lock availability, settings and foreground authentication
    Keep the lock disabled by default, authenticate with device-owner authentication on every foreground transition, offer Retry after cancellation or failure, and disable the setting with an explanation when no device passcode exists.
    - _Requirements: 15.1, 15.2, 15.6, 15.7_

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
    Apply consistent materials, spacing, semantic colors and SF Symbols; add VoiceOver labels and ordering, Dynamic Type layouts, Reduce Motion behavior, dark mode and minimum hit targets on every screen.
    - _Requirements: 1.1, 9.7, 10.1, 14.8, 17.6_

  - [ ] 11.3 Add the deterministic screenshot tour UI test
    Launch with fixed `-demoData`, visit every screen in light and dark mode at default and large Dynamic Type, attach named screenshots for CI export, and verify that reruns use no personal or random data.
    - _Requirements: 1.1, 10.1, 14.4, 14.8, 21.5_

  - [ ] 11.4 Complete the full UI regression suite
    Cover onboarding, settings, automation guidance, injected capture, fallback notification routing, category selection, the Pending Inbox, manual CRUD, insights and App Lock with deterministic launch fixtures.
    - _Requirements: 1.1, 5.1, 9.4, 10.4, 11.3, 12.1, 14.10, 15.2_

  - [ ] 11.5 Validate the complete app and signing reminders on the iPhone
    On iOS 26 or later, verify mapped fields and one-tap categorization with real payments, locked-device fallback after first unlock, the one-second picker target, Face ID, stable data after reinstall, readable Signing_Expiry and the 48/24-hour reminder states; check idle activity with `idevicesyslog`.
    - _Requirements: 5.1, 6.4, 8.1, 9.1, 9.2, 9.7, 10.4, 15.2, 16.6, 16.7, 19.3, 19.6, 19.7, 19.8_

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
    Add `scripts/prepare-install-kit.sh`; verify the pinned xtool AppImage checksum and latest tested IPA checksum; copy xtool, the local-only installer, IPA, build metadata and instructions atomically into ignored `install-kit/`; include no credential; and fail without every required component.
    - _Requirements: 19.10, 20.5, 20.8, 21.1_

  - [ ] 12.2 Implement the dry-run-first cleanup script
    Add `scripts/dev-cleanup.sh` using the compiled cleanup plan. Default to no-change output; require `--apply` plus typed confirmation; verify the Install Kit first; simulate APT removals and skip unsafe dependency cascades; remove only project-added/removable Swift toolchains, swiftly/profile block, Swift APT libraries, SwiftPM caches and project build output; explicitly preserve GitHub CLI/login, VS Code/Swift extension, libimobiledevice utilities, xtool/login and usbmuxd; and report removed, skipped and failed items.
    - _Requirements: 20.4, 20.5, 20.6, 20.7, 20.8, 20.9_

  - [ ] 12.3 Add sandboxed setup and cleanup integration tests
    Run setup and cleanup against temporary fake home, package-manager and command adapters; verify manifest origin/retention completeness, no emulator installation, default dry run, every incomplete-kit case, Swift-only removal selection, unsafe-APT refusal, preservation of GitHub/editor/iPhone tooling and complete success/failure reports.
    - _Requirements: 20.1, 20.2, 20.3, 20.4, 20.5, 20.6, 20.7, 20.8, 20.9_

  - [ ] 12.4 Validate the standalone Install Kit before cleanup
    Use an isolated `PATH` without Swift or GitHub CLI to run the retained installer preflight without contacting GitHub, then connect the iPhone and reinstall the local IPA through Apple's signing service; confirm the same effective bundle identity and preserved sentinel expense.
    - _Requirements: 19.3, 19.10, 20.5_

  - [ ] 12.5 Final checkpoint: apply cleanup with explicit user confirmation
    Present the real cleanup dry run and risk summary, wait for explicit confirmation, run `dev-cleanup.sh --apply`, verify Swift/compiler, Swift-specific libraries/caches and build output are gone, verify source/Git/spec/history, GitHub CLI/login, VS Code/Swift extension, libimobiledevice utilities, usbmuxd, xtool/login and Install Kit remain, and perform one final USB reinstall from the kit.
    - _Requirements: 19.10, 20.4, 20.5, 20.6, 20.7, 20.8, 20.9_

## Notes

- Swift 6.4.3 and swiftly 1.2.0 were installed for this project; usbmuxd was already present. The initial manifest must record those origins and mark only Swift-specific items removable.
- `gh` and the VS Code Swift extension are not currently on `PATH` or installed according to the latest probe. If setup adds them, they are protected and remain after cleanup, along with any future GitHub login.
- The public GitHub repository `pypetrov/TapSpend` already exists. The user explicitly authorized committing each completed leaf task, including the spec, and pushing directly to `main`; each push must be followed by required GitHub Actions checks before task completion.
- iOS Simulator runs only on GitHub's disposable `xcode-27` runner. No local emulator, macOS VM or Xcode SDK is installed on Ubuntu.
- Device tasks 6.8, 11.5, 12.4 and 12.5 need the iPhone connected over USB, pre-existing usbmuxd, pinned xtool and Developer Mode. Free Apple ID builds must be refreshed every 7 days.
- Task 11.6 is optional. All other leaf tasks are required. Task 12.5 is deliberately the only autopilot pause: deleting development tools requires a final dry-run review and explicit confirmation.
- iCloud sync, SideStore/on-device re-signing and App Store submission are out of scope.

## Task Dependency Graph

```json
{
  "waves": [
    { "id": 0, "tasks": ["1.1", "1.2", "1.3"] },
    { "id": 1, "tasks": ["1.4", "1.5", "2.1"] },
    { "id": 2, "tasks": ["1.6", "1.7", "2.2", "2.6", "3.1", "4.1"] },
    { "id": 3, "tasks": ["2.3", "2.4", "2.5", "2.7", "2.8", "3.2", "3.3", "4.2"] },
    { "id": 4, "tasks": ["3.4", "3.5", "3.6", "3.7", "3.8", "3.9", "3.10", "3.11", "4.3", "4.4", "4.5", "4.6"] },
    { "id": 5, "tasks": ["4.7", "5.1"] },
    { "id": 6, "tasks": ["5.2"] },
    { "id": 7, "tasks": ["5.3", "5.4"] },
    { "id": 8, "tasks": ["5.5", "5.7", "5.8"] },
    { "id": 9, "tasks": ["5.6", "6.1", "6.2"] },
    { "id": 10, "tasks": ["5.9", "6.3", "6.4"] },
    { "id": 11, "tasks": ["6.5", "6.7"] },
    { "id": 12, "tasks": ["6.6", "7.2", "7.3", "7.4", "7.5", "8.1", "8.5", "8.6", "9.1", "9.2", "10.1"] },
    { "id": 13, "tasks": ["6.8", "7.1", "8.2", "9.3", "9.7"] },
    { "id": 14, "tasks": ["7.6", "8.3", "8.4", "9.4", "9.8", "10.2"] },
    { "id": 15, "tasks": ["7.7", "8.7", "9.5", "10.3"] },
    { "id": 16, "tasks": ["8.8", "9.6"] },
    { "id": 17, "tasks": ["11.1", "11.2"] },
    { "id": 18, "tasks": ["11.3", "11.4", "11.5", "11.6"] },
    { "id": 19, "tasks": ["11.7"] },
    { "id": 20, "tasks": ["12.1", "12.2"] },
    { "id": 21, "tasks": ["12.3"] },
    { "id": 22, "tasks": ["12.4"] },
    { "id": 23, "tasks": ["12.5"] }
  ]
}
```
