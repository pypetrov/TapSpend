# Requirements Document

## Introduction

TapSpend (working name) is a lightweight native iPhone app that turns every Apple Pay card payment into a categorized expense with one tap. After a payment with a card in Apple Wallet (for example UBB, DSK or Revolut), the app receives the amount, the card and the merchant, shows the user's favorite categories (up to 7), and files the payment into the tapped category. The app then shows spending per category, per card and per period.

Research findings that shape these requirements:

- iOS has no public API that lets a third-party app read Wallet payments for banks such as UBB, DSK or Revolut. FinanceKit only covers Apple Card, Apple Cash and Savings in the United States and selected UK institutions, and needs a managed entitlement ([FinanceKit](https://developer.apple.com/financekit/)). Sign in with Apple only returns a user identifier and optional name and email, and PassKit only exposes passes the app itself issued, so neither can link Wallet cards.
- The Shortcuts app's Transaction trigger ("When I tap a Wallet card or pass", iOS 17+) can run an app action immediately and pass the Card or Pass, Merchant, Amount and Name of the payment. Apps cannot create this automation on the user's behalf, so the user sets it up once with in-app guidance. Expense apps such as MoneyCoach and PayShare use this approach and report that Wallet sometimes reports a payment late and the automation does not always run ([MoneyCoach guide](https://moneycoach.ai/guides/how-to-import-apple-pay-wallet-transactions-to-moneycoach), [PayShare](https://apps.apple.com/us/app/expense-tracker-payshare/id6757592649)). Manual entry is therefore required as a fallback.
- iOS 26 App Intents let an action start in the background and bring the app to the foreground only when the system permits ([Apple documentation](https://developer.apple.com/documentation/appintents/configuring-the-runtime-behavior-of-your-app-intents)). The app needs no background process: iOS launches it only when a payment arrives.
- The trigger runs when a card is tapped and does not report whether the bank approved the payment, so the user can discard a captured payment.
- Bulgaria adopted the euro on 1 January 2026, so EUR is the default currency.

Decisions: the app is named TapSpend and is for the developer's personal use; no sign-in screen; all data stays on the iPhone; optional Face ID app lock; English user interface; minimum iOS 26 on an iPhone 11 or newer (the developer's iPhone meets this); UI built only with Apple's native components (SwiftUI with the iOS 26 design, Swift Charts, SF Symbols).

Build and installation: the code lives in the public GitHub repository pypetrov/TapSpend. GitHub's macOS machines build and test the app, and the developer installs it from the Ubuntu laptop over the USB cable with a free Apple ID, so the app uses no capability that requires the paid Apple Developer Program. Free signing lasts 7 days, so the app reminds the user to reinstall. When development ends, the development tools are removed from the laptop except a small install kit for the weekly reinstall.

Out of scope for this version: iCloud sync (planned for a later version), FinanceKit, bank APIs (PSD2 aggregators), capturing bank-app notifications, currency conversion, widgets, data export, iPad, Apple Watch, App Store submission and on-device re-signing tools such as SideStore.

## Glossary

- **TapSpend_App**: The iPhone application specified in this document, running on iOS 26 or later.
- **ExpenseCore**: The Swift package inside the project that holds platform-independent business logic and builds on both Linux and Apple platforms.
- **Transaction_Automation**: A personal automation the user creates once in Apple's Shortcuts app with the Transaction trigger, set to Run Immediately, that runs the Capture_Intent.
- **Capture_Intent**: The TapSpend_App action "Log Apple Pay Payment", exposed to Shortcuts through App Intents, that receives payment details from the Transaction_Automation.
- **Foreground_Continuation**: The App Intents mechanism that lets an action running in the background bring its app to the foreground when the system permits it.
- **Expense**: A recorded payment with an amount, a currency, a payment date, a source, and optionally a card, a merchant, a category and a note.
- **Pending_Payment**: An Expense that has no category yet.
- **Automated_Capture**: The source value of an Expense created by the Capture_Intent.
- **Manual_Entry**: The source value of an Expense created by the user inside the TapSpend_App.
- **Category_Library**: The set of built-in and custom categories, each with a name, an SF Symbol and a color, and each either active or archived.
- **Quick_Categories**: An ordered set of 1 to 7 distinct active categories shown in the Category_Picker.
- **Default_Quick_Set**: The Quick_Categories used for every card that has no Card_Quick_Set.
- **Card_Quick_Set**: A Quick_Categories set defined for one specific card.
- **Category_Picker**: The screen where the user assigns a category to a Pending_Payment.
- **Fallback_Notifier**: The TapSpend_App component that posts a local notification when the Category_Picker cannot be shown right after a capture.
- **Card_Registry**: The set of payment cards known to the TapSpend_App, each with a Wallet name used for matching, a display name and a color.
- **Wallet_Card_Name**: The Card or Pass value passed by the Transaction_Automation, equal to the card's name in Apple Wallet.
- **Normalized_Merchant**: The merchant text after trimming leading and trailing whitespace, collapsing internal whitespace runs to one space, and ignoring letter case and diacritics.
- **Amount_Parser**: The ExpenseCore component that converts amount text into an exact decimal amount and a currency.
- **Supported_Amount_Style**: An amount text layout with a currency symbol or ISO 4217 code placed before or after the number, with or without a space, using "." or "," as the decimal separator, and using ",", ".", space, non-breaking space, apostrophe or nothing as the grouping separator between groups of three integer digits, where the grouping separator differs from the decimal separator, and showing exactly the currency's number of fraction digits.
- **Default_Currency**: The currency assumed when amount text contains no currency indicator; EUR until the user changes it.
- **Period_Resolver**: The ExpenseCore component that computes the date interval of a period.
- **Insights_View**: The view that shows totals, breakdowns, charts and the expense list for the active filters.
- **Home_Screen**: The main screen of the TapSpend_App, showing the pending summary, the setup reminder and the Insights_View.
- **Pending_Inbox**: The list of all Pending_Payments.
- **Expense_Store**: The on-device database of the TapSpend_App, stored in the app's private container.
- **Automation_Guide**: The in-app, step-by-step instructions for creating the Transaction_Automation.
- **Onboarding_Flow**: The set of screens shown on first launch.
- **Settings_Screen**: The screen where the user changes preferences, cards and categories.
- **SF_Symbol**: An icon from Apple's built-in SF Symbols set.
- **String_Catalog**: Xcode's localization file format (.xcstrings) that holds every user-facing text and its translations.
- **App_Lock**: The optional protection that requires Face ID, Touch ID or the device passcode to view the TapSpend_App.
- **TapSpend_Repository**: The public GitHub repository pypetrov/TapSpend that holds the source code and the spec.
- **CI_Pipeline**: The GitHub Actions workflows of the TapSpend_Repository, running on GitHub's Ubuntu and macOS machines.
- **Install_Script**: The `scripts/install-on-iphone.sh` script that signs a TapSpend device build with the user's free Apple ID through xtool and installs it on the iPhone connected over USB.
- **Install_Kit**: The Git-ignored `install-kit/` folder that keeps xtool, the latest device build and a copy of the Install_Script after cleanup.
- **Signing_Expiry**: The expiration date of the provisioning profile embedded in the installed TapSpend_App, 7 days after an install signed with a free Apple ID.
- **Dev_Setup_Script**: The `scripts/dev-setup.sh` script that checks development tools, installs those that need no administrator rights, prints the command for those that do, and records additions in the Dev_Environment_Manifest.
- **Dev_Environment_Manifest**: The Git-ignored `.dev-env/manifest.tsv` file that lists every development tool, package, file and setting added outside the project folder, each marked as pre-existing or added by the project.
- **Cleanup_Script**: The `scripts/dev-cleanup.sh` script that removes the development items recorded in the Dev_Environment_Manifest.

## Requirements

### Requirement 1: Onboarding without sign-in

**User Story:** As a new user, I want to start using the app without creating an account, so that setup takes about a minute.

#### Acceptance Criteria

1. WHEN the TapSpend_App launches for the first time, THE Onboarding_Flow SHALL present these steps in order: privacy summary, Quick_Categories selection, notification permission, Automation_Guide, and the optional App_Lock choice.
2. THE TapSpend_App SHALL provide every feature without requiring the user to create or sign in to an account.
3. THE Onboarding_Flow SHALL pre-select Groceries, Food, Drinks, Cigarettes and Transport as the suggested Default_Quick_Set.
4. WHEN the user reaches the notification permission step, THE Onboarding_Flow SHALL request permission to show alerts, play sounds and set badges.
5. IF the user denies notification permission, THEN THE Onboarding_Flow SHALL explain that uncategorized payments will wait in the Pending_Inbox.
6. IF the user denies notification permission, THEN THE Onboarding_Flow SHALL continue to the next step.
7. WHEN the user completes the Onboarding_Flow, THE TapSpend_App SHALL open the Home_Screen on every subsequent launch.
8. IF the TapSpend_App closes before the Onboarding_Flow completes, THEN THE Onboarding_Flow SHALL resume at the first incomplete step on the next launch.

### Requirement 2: Category library

**User Story:** As a user, I want a ready-made library of expense categories and the option to add my own, so that every payment fits somewhere.

#### Acceptance Criteria

1. THE Category_Library SHALL include these built-in categories, each with a name, an SF_Symbol and a color: Groceries, Food, Coffee, Drinks, Cigarettes, Transport, Fuel, Shopping, Tech, Sport, Health, Beauty, Home, Bills, Subscriptions, Entertainment, Travel, Gifts, Pets, Kids, Education and Other.
2. WHEN the user creates a custom category with a name, an SF_Symbol and a color, THE Category_Library SHALL add it as an active category.
3. IF a new or edited category name is empty after trimming whitespace or longer than 30 characters, THEN THE Category_Library SHALL reject the change and display a validation message.
4. IF a new or edited category name equals the name of another active category when letter case is ignored, THEN THE Category_Library SHALL reject the change and display a validation message.
5. WHEN the user changes a category's name, SF_Symbol or color, THE TapSpend_App SHALL show the updated values for every Expense assigned to that category.
6. WHEN the user archives a category, THE Category_Library SHALL keep the category on existing Expenses and exclude it from the Category_Picker, the Quick_Categories selection and the manual expense form.
7. WHEN the user restores an archived category, THE Category_Library SHALL mark the category as active.

### Requirement 3: Default quick categories

**User Story:** As a user, I want to choose up to 7 favorite categories that appear after every payment, so that categorizing takes one tap without clutter.

#### Acceptance Criteria

1. THE TapSpend_App SHALL allow the Default_Quick_Set to contain between 1 and 7 distinct active categories.
2. IF the user tries to add an eighth category to a Quick_Categories set, THEN THE TapSpend_App SHALL keep the set unchanged and display a message that at most 7 categories are allowed.
3. IF the user tries to remove the last category from the Default_Quick_Set, THEN THE TapSpend_App SHALL keep the set unchanged and display a message that at least 1 category is required.
4. WHEN the user reorders the categories of a Quick_Categories set, THE TapSpend_App SHALL persist the new order.
5. WHEN the user changes the Default_Quick_Set, THE Category_Picker SHALL use the updated set for every Pending_Payment it presents afterwards.
6. IF the user tries to archive the only category of the Default_Quick_Set, THEN THE Category_Library SHALL reject the archive and display a message asking the user to choose another quick category first.
7. WHEN a category is archived, THE TapSpend_App SHALL remove the category from every Quick_Categories set.

### Requirement 4: Quick categories per card

**User Story:** As a user with several cards, I want different quick categories for each card, so that the picker after a payment shows the categories I actually use with that card.

#### Acceptance Criteria

1. WHERE a Card_Quick_Set is defined for a card, THE Category_Picker SHALL display that Card_Quick_Set for Pending_Payments linked to that card.
2. WHERE no Card_Quick_Set is defined for a card, THE Category_Picker SHALL display the Default_Quick_Set for Pending_Payments linked to that card.
3. THE Category_Picker SHALL display the Default_Quick_Set for Pending_Payments without a card.
4. THE TapSpend_App SHALL apply the rule of 1 to 7 distinct active categories to every Card_Quick_Set.
5. WHEN the user resets a card's quick categories, THE TapSpend_App SHALL delete that card's Card_Quick_Set.
6. IF archiving a category leaves a Card_Quick_Set empty, THEN THE TapSpend_App SHALL delete that Card_Quick_Set.

### Requirement 5: Wallet automation setup

**User Story:** As a user, I want clear guidance to connect Apple Pay to the app once, so that every payment reaches the app automatically.

#### Acceptance Criteria

1. THE Automation_Guide SHALL show step-by-step instructions to create a Transaction_Automation that selects the user's payment cards, uses Run Immediately, and runs the Capture_Intent with Card or Pass, Merchant, Amount and Name mapped to the matching parameters.
2. WHEN the user taps Open Shortcuts in the Automation_Guide, THE TapSpend_App SHALL open the Shortcuts app.
3. THE TapSpend_App SHALL register the Capture_Intent with Shortcuts so that it appears under the app's name in the Shortcuts action list without prior configuration.
4. WHILE no Automated_Capture has ever been received, THE Home_Screen SHALL display a setup reminder that opens the Automation_Guide.
5. THE Settings_Screen SHALL display the date and time of the most recent Automated_Capture.
6. WHEN the user opens the Automation_Guide from the Settings_Screen, THE TapSpend_App SHALL show the same instructions as in the Onboarding_Flow.

### Requirement 6: Capturing Apple Pay payments

**User Story:** As a user, I want each Apple Pay payment recorded with its amount, card and merchant automatically, so that I never type them in.

#### Acceptance Criteria

1. THE Capture_Intent SHALL accept four optional text parameters: amount, merchant, card name and wallet label.
2. WHEN the Capture_Intent is invoked, THE Capture_Intent SHALL persist a Pending_Payment in the Expense_Store before presenting any user interface.
3. WHEN the Capture_Intent persists a Pending_Payment, THE Capture_Intent SHALL record the invocation time as the payment date and Automated_Capture as the source.
4. WHEN the Capture_Intent receives an amount parameter that the Amount_Parser accepts, THE Capture_Intent SHALL store the amount and currency returned by the Amount_Parser.
5. IF the amount parameter is missing or the Amount_Parser rejects it, THEN THE Capture_Intent SHALL persist the Pending_Payment without an amount and keep the raw amount text.
6. IF the card name parameter is missing or empty, THEN THE Capture_Intent SHALL persist the Pending_Payment without a card.
7. IF the merchant parameter is missing or empty, THEN THE Capture_Intent SHALL persist the Pending_Payment without a merchant.
8. IF a new Pending_Payment has the same card, amount, currency and Normalized_Merchant as an Expense captured within the preceding 60 seconds, THEN THE Capture_Intent SHALL mark the new Pending_Payment as a possible duplicate.
9. WHEN the Capture_Intent finishes, THE Capture_Intent SHALL return a result whose dialog states the formatted amount and the merchant.

### Requirement 7: Amount parsing

**User Story:** As a user paying in different shops and countries, I want amounts read correctly whatever their format, so that my totals are accurate.

#### Acceptance Criteria

1. WHEN the amount text contains one currency symbol or ISO 4217 code before or after the number, THE Amount_Parser SHALL return the number and the corresponding currency.
2. WHEN the amount text contains no currency indicator, THE Amount_Parser SHALL return the number with the Default_Currency.
3. THE Amount_Parser SHALL map the symbols € to EUR, £ to GBP, $ to USD, лв and лв. to BGN, zł to PLN, Kč to CZK, Ft to HUF, lei to RON and ₺ to TRY.
4. THE Amount_Parser SHALL treat the last "." or "," as the decimal separator only when at least 1 and at most F digits follow it, where F is the number of fraction digits of the resulting currency.
5. THE Amount_Parser SHALL treat every ".", ",", space, non-breaking space and apostrophe that is not the decimal separator as a grouping separator.
6. THE Amount_Parser SHALL interpret "1.234,56 €", "€1,234.56", "1 234,56 EUR" and "1234.56" as 1234.56 EUR when the Default_Currency is EUR.
7. IF the amount text contains no digits, THEN THE Amount_Parser SHALL return a failure.
8. IF the parsed value is zero or negative, THEN THE Amount_Parser SHALL return a failure.
9. IF the amount text contains two or more different currency indicators, THEN THE Amount_Parser SHALL return a failure.
10. THE Amount_Parser SHALL return the original amount and currency for any text produced by writing a positive amount, with at most the currency's number of fraction digits, in a Supported_Amount_Style.

### Requirement 8: Cards

**User Story:** As a user with UBB, DSK and Revolut cards, I want each payment linked to the card I paid with, so that I can see spending per card.

#### Acceptance Criteria

1. WHEN the Capture_Intent receives a Wallet_Card_Name that matches no registered card, THE Card_Registry SHALL register a new card whose Wallet name and display name equal the received Wallet_Card_Name.
2. WHEN the Capture_Intent receives a Wallet_Card_Name that matches a registered card, THE Card_Registry SHALL link the Pending_Payment to that card.
3. THE Card_Registry SHALL treat two Wallet_Card_Names as matching when they are equal after trimming leading and trailing whitespace, collapsing internal whitespace runs to one space, and ignoring letter case and diacritics.
4. WHEN the user renames a card, THE Card_Registry SHALL change only the display name and keep the Wallet name used for matching.
5. WHEN the user changes a card's color, THE TapSpend_App SHALL use that color for the card in the Category_Picker and the Insights_View.
6. WHEN the user adds a card manually with a Wallet name, THE Card_Registry SHALL register the card so that later captures with a matching Wallet_Card_Name link to it.
7. IF the user enters a Wallet name that matches another registered card, THEN THE Card_Registry SHALL reject the change and display a validation message.

### Requirement 9: Showing the category picker after a payment

**User Story:** As a user, I want the category screen to appear right after I pay, so that I can file the payment immediately.

#### Acceptance Criteria

1. WHEN the Capture_Intent has persisted a Pending_Payment and iOS permits Foreground_Continuation, THE Capture_Intent SHALL bring the TapSpend_App to the foreground showing the Category_Picker for that Pending_Payment.
2. IF iOS does not permit Foreground_Continuation, THEN THE Fallback_Notifier SHALL post a local notification showing the formatted amount, the merchant and the card of the Pending_Payment.
3. IF the transition to the foreground fails after the Pending_Payment is persisted, THEN THE Fallback_Notifier SHALL post the local notification for that Pending_Payment.
4. WHEN the user taps the local notification, THE TapSpend_App SHALL open the Category_Picker for the corresponding Pending_Payment.
5. IF the Pending_Payment referenced by a tapped notification no longer exists, THEN THE TapSpend_App SHALL open the Home_Screen.
6. WHEN a Pending_Payment is categorized or discarded, THE Fallback_Notifier SHALL remove any delivered notification for that Pending_Payment.
7. WHEN the Capture_Intent brings the TapSpend_App to the foreground, THE TapSpend_App SHALL display the Category_Picker within 1 second on an iPhone 11 or newer.

### Requirement 10: Categorizing a payment

**User Story:** As a user, I want to tap one category to file the payment, so that tracking costs me about a second.

#### Acceptance Criteria

1. THE Category_Picker SHALL display the formatted amount, the merchant or "Unknown merchant", and the applicable Quick_Categories in their saved order.
2. WHILE the Pending_Payment is linked to a card, THE Category_Picker SHALL display the card's display name and color.
3. WHILE the Pending_Payment has no card, THE Category_Picker SHALL display a card selector listing the registered cards.
4. WHEN the user taps a category in the Category_Picker, THE TapSpend_App SHALL assign that category to the Pending_Payment.
5. WHEN the user taps a category in the Category_Picker, THE Category_Picker SHALL confirm the assignment with haptic feedback.
6. WHEN the user taps a category in the Category_Picker, THE Category_Picker SHALL close.
7. WHEN the Category_Picker displays a Pending_Payment whose Normalized_Merchant matches at least one categorized Expense, THE Category_Picker SHALL mark the category of the most recently categorized matching Expense as suggested.
8. WHILE the suggested category is not part of the applicable Quick_Categories, THE Category_Picker SHALL display the suggested category in addition to the Quick_Categories.
9. THE Category_Picker SHALL assign a category only after an explicit tap by the user.
10. WHEN the user taps More categories, THE Category_Picker SHALL list every active category of the Category_Library.
11. WHEN the user taps Skip, THE Category_Picker SHALL close and keep the payment as a Pending_Payment.
12. WHEN the user taps Discard, THE TapSpend_App SHALL delete the Pending_Payment.
13. WHEN the user taps Discard, THE TapSpend_App SHALL offer an Undo action for 5 seconds.
14. WHEN the user taps Undo after a discard, THE TapSpend_App SHALL restore the discarded payment as a Pending_Payment with its original values.
15. IF the Pending_Payment has no amount, THEN THE Category_Picker SHALL require a valid amount before it assigns a category.
16. WHILE the Pending_Payment is marked as a possible duplicate, THE Category_Picker SHALL display a duplicate warning next to the Discard action.

### Requirement 11: Pending payments inbox

**User Story:** As a user, I want to see payments I have not categorized yet, so that nothing is lost when I am busy.

#### Acceptance Criteria

1. WHILE at least one Pending_Payment exists, THE Home_Screen SHALL display the number of Pending_Payments with a link to the Pending_Inbox.
2. THE Pending_Inbox SHALL list every Pending_Payment ordered from oldest to newest payment date.
3. WHEN the user selects a Pending_Payment in the Pending_Inbox, THE TapSpend_App SHALL open the Category_Picker for that Pending_Payment.
4. WHERE notification permission is granted, THE TapSpend_App SHALL keep the app icon badge equal to the number of Pending_Payments.

### Requirement 12: Manual expenses and editing

**User Story:** As a user, I want to add, edit and delete expenses by hand, so that I can fix mistakes and record payments the automation missed.

#### Acceptance Criteria

1. WHEN the user saves a manual expense, THE Expense_Store SHALL persist it with the entered amount, currency, category, payment date, optional card, optional merchant and optional note, and with Manual_Entry as the source.
2. THE TapSpend_App SHALL pre-fill a new manual expense with the Default_Currency and the current date and time.
3. IF the user saves an expense whose amount is not a number greater than zero, THEN THE TapSpend_App SHALL keep the form open and display a validation message.
4. IF the user saves a manual expense without a category, THEN THE TapSpend_App SHALL keep the form open and display a validation message.
5. WHEN the user saves changes to an Expense's amount, currency, merchant, card, category, payment date or note, THE Expense_Store SHALL persist the changes and update the Expense's modification time.
6. WHEN the user confirms the deletion of an Expense, THE Expense_Store SHALL remove the Expense.
7. WHEN an Expense is created, changed or deleted, THE Insights_View SHALL reflect the change without an app restart.

### Requirement 13: Periods

**User Story:** As a user, I want to look at spending by day, week, month and custom ranges, so that I understand my habits over time.

#### Acceptance Criteria

1. THE Period_Resolver SHALL provide the periods Today, Yesterday, This week, Last week, This month, Last month, This year and Custom range.
2. THE Period_Resolver SHALL represent every period as a half-open interval that includes its start instant and excludes its end instant, in the device's current calendar and time zone.
3. THE Period_Resolver SHALL place every day boundary at local midnight, including on days with a daylight-saving transition.
4. THE Period_Resolver SHALL start each week on the first weekday of the device's current calendar.
5. THE Period_Resolver SHALL compute Yesterday as the day that ends at the start of Today.
6. THE Period_Resolver SHALL compute Last week as the week that ends at the start of This week.
7. THE Period_Resolver SHALL compute Last month as the month that ends at the start of This month.
8. THE Period_Resolver SHALL compute a Custom range from the start of the selected start date to the start of the day after the selected end date.
9. IF the selected custom start date is after the selected end date, THEN THE Insights_View SHALL keep the previous period and display a validation message.

### Requirement 14: Insights

**User Story:** As a user, I want to see totals per category and per card for a chosen period, so that I know where my money goes.

#### Acceptance Criteria

1. THE Insights_View SHALL filter Expenses by the selected period, by all cards or one selected card, and by all categories or one selected category.
2. THE Insights_View SHALL include an Expense only when its payment date lies within the selected period interval and the Expense matches the selected card and category filters.
3. THE Insights_View SHALL display, for each currency among the matching Expenses, a total equal to the sum of the amounts of the matching Expenses in that currency.
4. THE Insights_View SHALL display a per-category breakdown that shows each category's total, share of the currency total and number of Expenses, ordered by descending total.
5. THE Insights_View SHALL group Pending_Payments that have an amount into an Uncategorized entry of the per-category breakdown.
6. THE Insights_View SHALL exclude Pending_Payments without an amount from totals and breakdowns.
7. THE Insights_View SHALL display a per-card breakdown that shows each card's total ordered by descending total, with Expenses without a card grouped into an Unknown card entry.
8. THE Insights_View SHALL display a chart of daily totals for periods of up to 31 days and of monthly totals for longer periods.
9. THE Insights_View SHALL list the matching Expenses grouped by day, newest first.
10. WHEN the user selects an Expense in the list, THE TapSpend_App SHALL open that Expense for editing.
11. IF the matching Expenses use more than one currency, THEN THE Insights_View SHALL show totals and breakdowns separately for each currency without converting between currencies.
12. IF no Expense matches the active filters, THEN THE Insights_View SHALL display an empty state with an Add expense action.
13. WHEN the TapSpend_App launches, THE Insights_View SHALL select This month, all cards and all categories.

### Requirement 15: App lock

**User Story:** As a user, I want to protect my spending data with Face ID, so that other people using my phone cannot see it.

#### Acceptance Criteria

1. THE App_Lock SHALL be disabled until the user enables it in the Onboarding_Flow or the Settings_Screen.
2. WHERE App_Lock is enabled, THE TapSpend_App SHALL require authentication with Face ID, Touch ID or the device passcode each time it enters the foreground.
3. WHERE App_Lock is enabled, THE TapSpend_App SHALL hide expense content while it is not in the foreground, including in the app switcher.
4. WHERE App_Lock is enabled, WHEN the TapSpend_App opens the Category_Picker for a Pending_Payment captured within the preceding 10 minutes, THE TapSpend_App SHALL display the Category_Picker without requiring authentication.
5. WHERE App_Lock is enabled, WHEN the user leaves a Category_Picker that was displayed without authentication, THE TapSpend_App SHALL require authentication before showing any other screen.
6. IF authentication fails or is cancelled, THEN THE App_Lock SHALL keep expense content hidden and offer a retry action.
7. IF the device has no passcode set, THEN THE Settings_Screen SHALL disable the App_Lock setting and explain that a device passcode is required.

### Requirement 16: Privacy and resource usage

**User Story:** As a user, I want the app to be light and private, so that it does not drain my battery or share my financial data.

#### Acceptance Criteria

1. THE TapSpend_App SHALL NOT transmit expense data off the device.
2. THE TapSpend_App SHALL NOT include analytics, advertising or tracking code.
3. THE TapSpend_App SHALL NOT declare any background mode.
4. THE TapSpend_App SHALL NOT request access to location, contacts, photos, camera or microphone.
5. THE TapSpend_App SHALL use only Apple system frameworks and ExpenseCore at runtime.
6. WHILE the TapSpend_App is neither in the foreground nor running the Capture_Intent or a notification action, THE TapSpend_App SHALL perform no work.
7. THE Expense_Store SHALL keep its files readable and writable after the first device unlock following a restart, so that the Capture_Intent can save payments while the iPhone is locked.
8. THE TapSpend_App SHALL require no entitlement or capability that is unavailable to a free Apple ID.

### Requirement 17: Currency and formatting

**User Story:** As a user in Bulgaria, I want amounts in euro by default and formatted the way I read them, so that the app feels natural.

#### Acceptance Criteria

1. THE TapSpend_App SHALL use EUR as the Default_Currency until the user selects another currency on the Settings_Screen.
2. WHEN the user changes the Default_Currency, THE TapSpend_App SHALL apply it to later captures without a currency indicator and to new manual expenses.
3. WHEN the user changes the Default_Currency, THE TapSpend_App SHALL leave the currency of existing Expenses unchanged.
4. THE TapSpend_App SHALL display every amount in its Expense's currency using the formatting rules of the device's current locale.
5. THE Expense_Store SHALL store every amount as an exact decimal value.
6. THE TapSpend_App SHALL keep all user-facing text in a String_Catalog so that translations can be added without code changes.

### Requirement 18: Core logic that builds on Ubuntu

**User Story:** As the developer working on Ubuntu, I want the business logic in a package that builds and tests on Linux, so that I can develop and verify most of the logic without a Mac.

#### Acceptance Criteria

1. THE ExpenseCore package SHALL depend only on the Swift standard library and Foundation at runtime.
2. THE ExpenseCore package SHALL build and pass its full test suite with Swift 6.4 on Ubuntu 24.04.
3. THE ExpenseCore package SHALL build and pass its full test suite with Xcode 27 on macOS.
4. THE ExpenseCore package SHALL contain the Amount_Parser, the Period_Resolver, the Insights_View aggregation, the Quick_Categories validation, the Wallet_Card_Name matching, the duplicate detection, the category suggestion logic, and the Signing_Expiry reading and reminder timing.

### Requirement 19: Personal installation on the iPhone

**User Story:** As the only user of TapSpend, I want to install and refresh the app on my iPhone for free from my Ubuntu laptop over the USB cable, so that I can use it every day without the paid Apple Developer Program.

#### Acceptance Criteria

1. WHEN a build of the main branch succeeds, THE CI_Pipeline SHALL publish an unsigned TapSpend_App device build as a downloadable artifact.
2. WHEN the user runs the Install_Script with the iPhone connected over USB, THE Install_Script SHALL sign the selected device build with the user's free Apple ID and install it on the iPhone.
3. THE Install_Script SHALL install every build under the same bundle identifier so that iOS keeps the existing TapSpend_App data.
4. IF no unlocked iPhone that trusts the laptop is connected, THEN THE Install_Script SHALL stop and explain how to connect, unlock and trust the laptop.
5. IF the xtool login is missing or expired, THEN THE Install_Script SHALL stop and show the login command.
6. WHILE the Signing_Expiry is less than 48 hours away, THE Home_Screen SHALL display a reinstall reminder with the remaining time.
7. WHEN the TapSpend_App becomes active, THE TapSpend_App SHALL schedule one local notification 24 hours before the Signing_Expiry asking the user to reinstall.
8. THE Settings_Screen SHALL display the Signing_Expiry date.
9. IF the installed TapSpend_App contains no readable provisioning profile, THEN THE TapSpend_App SHALL hide the reinstall reminder and the Signing_Expiry date.
10. THE Install_Kit SHALL allow reinstalling the latest build without the Swift toolchain, the GitHub CLI or access to GitHub.

### Requirement 20: Development environment cleanup

**User Story:** As the developer, I want every development tool installed on my laptop recorded and removable at the end, so that the laptop returns to its earlier state except for what I need to refresh the app.

#### Acceptance Criteria

1. WHEN the Dev_Setup_Script installs or detects a development tool, package, file or setting outside the project folder, THE Dev_Setup_Script SHALL record it in the Dev_Environment_Manifest.
2. THE Dev_Environment_Manifest SHALL mark each recorded item as pre-existing or added by the project and as removable or protected.
3. THE Dev_Setup_Script SHALL NOT install any simulator, emulator or virtual machine on the laptop.
4. WHEN the user runs the Cleanup_Script without options, THE Cleanup_Script SHALL list every action it would take and change nothing.
5. IF the Install_Kit lacks xtool, the device build or the Install_Script, THEN THE Cleanup_Script SHALL stop before removing anything.
6. WHEN the user runs the Cleanup_Script with the apply option and confirms, THE Cleanup_Script SHALL remove every recorded item that is marked as both added by the project and removable.
7. THE Cleanup_Script SHALL treat as removable only the Swift toolchains, swiftly and its shell profile line, the Swift system libraries, the Swift package caches and the project build output.
8. THE Cleanup_Script SHALL NOT remove pre-existing items, protected items, the project source, the Git repository, the Install_Kit, the GitHub CLI or its login, VS Code or its Swift extension, libimobiledevice-utils, xtool or its login, or usbmuxd.
9. WHEN the Cleanup_Script finishes, THE Cleanup_Script SHALL report every item it removed and every item it could not remove.

### Requirement 21: Public repository safety

**User Story:** As the owner of a public repository, I want the repository and its builds to contain no secret or personal data, so that publishing the code exposes nothing about me.

#### Acceptance Criteria

1. THE TapSpend_Repository SHALL NOT contain credentials, Apple ID data, signing certificates, provisioning profiles, the Dev_Environment_Manifest, device builds or personal expense data.
2. THE CI_Pipeline SHALL run only for pushes to the main branch and for manual starts.
3. THE CI_Pipeline SHALL use no repository secrets.
4. IF a tracked file matches a forbidden file type, THEN THE CI_Pipeline SHALL fail the build and name the file.
5. THE CI_Pipeline SHALL use only deterministic demo data in tests and screenshots.
6. THE CI_Pipeline SHALL pin every third-party GitHub Action and downloaded development tool to an immutable version and verify downloaded tool checksums.
