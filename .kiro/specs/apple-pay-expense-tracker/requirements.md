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

Out of scope for this version: iCloud sync (planned for a later version), FinanceKit, bank APIs (PSD2 aggregators), capturing bank-app notifications, currency conversion, cloud backup, iPad, Apple Watch, App Store submission and on-device re-signing tools such as SideStore. A Home Screen widget is to be discussed; it has no requirements yet and is the last task group.

### Amendment 2026-12-20: findings from iPhone testing

Testing with real Apple Pay payments showed four problems, and the user agreed the changes in Requirements 22 to 32:

- Payments arrived without amount, merchant or card. The automation ran an existing library shortcut whose action fields were not connected to the transaction. The working setup creates the shortcut with Create New Shortcut inside the Wallet automation, so the shortcut receives the transaction as input and the fields can be connected. The Shortcuts action showed only its title, which hid the empty fields (Requirements 22 and 23).
- Apple Wallet names cards by product, for example "Debit Mastercard" for a UBB card, "Revolut Visa" and "Ваучер Храна", so typing a Wallet name by hand is unusable. Cards now come only from payments and can be merged (Requirement 24). iOS passes only the card name, so two Wallet cards with the same name cannot be told apart, and iOS does not tell apps which cards an automation includes.
- The Overview history hitched and jumped when a new day section scrolled into view (Requirement 29).
- The vertically stacked filter menus and the single Overview screen are replaced by one filter row and four tabs (Requirements 27 and 28).

The amendment also adds data management for testing and later use (Requirement 25), a single source of truth for every setting (Requirement 26), optional merchant rules (Requirement 30), optional budgets (Requirement 31) and a spending pace page (Requirement 32). Criteria replaced by the amendment are kept and marked "Superseded by X.Y (2026-12-20)".

Assumptions recorded with the amendment:

- The Home_Screen spending summary always compares This month with Last month and ignores the Filter_State, which applies only to the Activity_Screen and the Insights_Screen.
- Single source of truth covers settings and entity definitions. Assigning a category to one Expense is a quick action available in the Category_Picker, the expense editor and the Activity_Screen swipe action; all three use the same command.
- The Onboarding_Flow steps for quick categories, the Automation_Guide and App_Lock reuse the components of their Settings pages and edit the same stored values, once, during first run.
- A Budget's scope, period kind and currency are fixed after creation; only its limit and its notification setting can be edited.
- A Merchant_Rule files a capture automatically only when the capture has a valid amount and is not a possible duplicate; otherwise the payment stays pending with the rule's category suggested.
- Reset all data keeps the preferences (Default_Currency, App_Lock, onboarding completion) and the automation status (most recent Automated_Capture time and its Empty_Capture status).
### Amendment 2026-12-26: interactive charts, notification actions and backups
After using the four-tab build, the user asked for charts that lead to their payments, a label for every day on the charts, categories on the payment notification and a way to back up the data. This amendment adds Requirements 33 to 36 and changes Requirements 14, 27 and 32:
- Every chart labels every day or month on its axis. A chart whose labels do not fit scrolls sideways instead of skipping labels (Requirement 33).
- The Activity_Screen gets a chart whose bars select payments: one bar, or a range by tapping a first and a last bar (Requirement 33; originally holding and dragging). Every total and ranking on Home and Insights opens the payments behind it (Requirement 34).
- Spending pace becomes a section of the Insights_Screen with a cumulative chart. It replaces the separate page, so no figure is shown twice (Requirement 32, amended).
- The fallback notification offers category buttons, so a payment can be filed without opening the app (Requirement 35).
- The user can save a backup file, restore it and export payments as CSV, because the data lives only on this iPhone and the app is reinstalled every week (Requirement 36).
- Recurring-payment detection was discussed and deferred; it has no requirements yet.
Assumptions recorded with this amendment:
- The Activity chart plots one currency at a time. Selecting bars narrows the list by date, across all currencies.
- A Chart_Selection is temporary. It is not saved, and it is cleared when the Filter_State changes.
- Category_Actions are offered only for a Pending_Payment with a valid amount that is not a possible duplicate, because the picker's amount entry and duplicate warning must not be skipped.
- A restore replaces the data and keeps the preferences, like Reset all data. Backup files leave the iPhone only through the system file exporter.
### Amendment 2026-12-29: text hierarchy
After using the build with charts and notification buttons, the user found that almost every text looks the same: one font, similar sizes and the same weight, so a screen reads like plain text. This amendment adds Requirement 37 and refines criteria 26.6 and 26.7:
- Every text has a Text_Role: a heading, an amount, a label, a value, a detail, a status, a hint or a link each look different, through size, weight, font design and color level ([Apple: Typography, "Conveying hierarchy"](https://developer.apple.com/design/human-interface-guidelines/typography)).
- Amounts use the rounded system font with monospaced digits, so money stands out from words and lines up in lists.
- A label and its value are shown as two texts, not as one sentence. A comparison with a previous period is a Change_Badge with an arrow, not a sentence.
- Every Text_Role is built on a Dynamic Type text style, so the hierarchy holds at every text size and with Bold Text.
Assumptions recorded with this amendment:
- Spending more than in the previous period uses the warning tone (orange) and spending less uses the positive tone (green); the user confirmed these tones. The arrow and the words carry the meaning either way.
- Screens built later (backups, budgets, merchant rules, App Lock) use the Text_Roles from the start.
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
- **Card_Registry**: The set of payment cards known to the TapSpend_App, each with one or more Card_Aliases used for matching, a display name and a color (amended 2026-12-20; originally one Wallet name per card).
- **Card_Alias**: A Wallet_Card_Name, stored with its normalized form, that links payments to one card. A card has one or more Card_Aliases, starting with the Wallet_Card_Name of the payment that created it.
- **Card_Merge**: The operation that moves every Expense, Card_Alias and, where the target has none, the Card_Quick_Set of a source card to a target card, then deletes the source card.
- **Cards_Screen**: The page of the Settings_Screen that lists the registered cards and is the Owning_Screen for card display names, colors, Card_Merges and card deletions.
- **Wallet_Card_Name**: The Card or Pass value passed by the Transaction_Automation, equal to the card's name in Apple Wallet.
- **Normalized_Merchant**: The merchant text after trimming leading and trailing whitespace, collapsing internal whitespace runs to one space, and ignoring letter case and diacritics.
- **Amount_Parser**: The ExpenseCore component that converts amount text into an exact decimal amount and a currency.
- **Supported_Amount_Style**: An amount text layout with a currency symbol or ISO 4217 code placed before or after the number, with or without a space, using "." or "," as the decimal separator, and using ",", ".", space, non-breaking space, apostrophe or nothing as the grouping separator between groups of three integer digits, where the grouping separator differs from the decimal separator, and showing exactly the currency's number of fraction digits.
- **Default_Currency**: The currency assumed when amount text contains no currency indicator; EUR until the user changes it.
- **Period_Resolver**: The ExpenseCore component that computes the date interval of a period.
- **Insights_View**: The views that show totals, breakdowns, charts and the expense list for the active filters (amended 2026-12-20: the totals, breakdowns and charts appear on the Insights_Screen and the expense list on the Activity_Screen).
- **Home_Screen**: The Home tab of the TapSpend_App, showing reminders and warnings, the pending banner, the This month spending summary, top categories, recent Expenses and budget progress (amended 2026-12-20; originally the single Overview screen that also contained the Insights_View).
- **Tab_Bar**: The native iOS tab bar of the TapSpend_App with the tabs Home, Activity, Insights and Settings.
- **Activity_Screen**: The Activity tab, which lists the Expenses matching the Filter_State grouped by day, with merchant search, swipe actions and a link to the Pending_Inbox.
- **Insights_Screen**: The Insights tab, which shows totals, breakdowns, charts, top merchants, averages, trends, budget progress and the Spending_Pace_Section for the Filter_State (amended 2026-12-26; originally linked to a Spending_Pace_Page).
- **Filter_State**: The one shared model that holds the selected period, card filter and category filter of the Activity_Screen and the Insights_Screen.
- **Filter_Row**: One horizontal row of compact capsule buttons for the period, card and category filters, each opening a native menu.
- **Current_Period**: A selected period that contains the current time: Today, This week, This month or This year.
- **Owning_Screen**: The one screen where a given setting or entity can be created, changed or deleted.
- **Content_Offset_Jump**: A change of a scroll view's content offset, or of a visible row's position on screen, that neither the user's gesture nor the scroll deceleration caused.
- **Hitch_Time_Ratio**: The total time by which frames were delivered late during scrolling, in milliseconds per second of scrolling, as measured by Apple's hitch metrics.
- **Pending_Inbox**: The list of all Pending_Payments.
- **Expense_Store**: The on-device database of the TapSpend_App, stored in the app's private container.
- **Automation_Guide**: The in-app, step-by-step instructions for creating the Transaction_Automation.
- **Onboarding_Flow**: The set of screens shown on first launch.
- **Settings_Screen**: The Settings tab, whose pages are the Owning_Screens for preferences, categories, quick categories, cards, budgets and merchant rules, and which opens the Automation_Guide and the Data_Management_Screen (amended 2026-12-20).
- **Empty_Capture**: An Automated_Capture whose amount, merchant and card name parameters are all missing or empty after trimming whitespace.
- **Data_Management_Screen**: The page of the Settings_Screen with the administrative actions for deleting Expenses and resetting all data.
- **Destructive_Action**: An action that deletes one or more Expenses, cards, Merchant_Rules or Budgets, or that resets all data.
- **Merchant_Rule**: A rule created by the user that files Automated_Captures with one Normalized_Merchant into one category.
- **Merchant_Rules_Screen**: The page of the Settings_Screen that is the Owning_Screen for Merchant_Rules.
- **Budget**: An optional, recurring spending limit defined once, with a scope (overall or one category), a period kind (day, week, month or year), a currency, a limit history and a limit notification setting.
- **Budget_Period**: One occurrence of a Budget's period kind, as resolved by the Period_Resolver.
- **Budget_Evaluator**: The ExpenseCore component that computes, for each Budget_Period of a Budget, the limit in force and the amount spent.
- **Budgets_Screen**: The page of the Settings_Screen that is the Owning_Screen for Budgets.
- **Spending_Pace_Page**: Superseded by Spending_Pace_Section (2026-12-26).
- **Spending_Pace_Section**: The section of the Insights_Screen, for each currency, that shows the amount spent so far, the projection to the end of the period, the comparison with the same point of the preceding period, a cumulative chart and the budget remaining per day.
- **Spending_Pace_Calculator**: The ExpenseCore component that computes the values and the cumulative series of the Spending_Pace_Section.
- **Bucket_Chart**: A bar chart with one bar per day of the selected period, or one bar per month for periods longer than 31 days, plotting the total of one currency per bar.
- **Chart_Selection**: One bar or a contiguous range of bars of the Activity_Screen's Bucket_Chart that narrows the Activity list to the Expenses paid in those bars' days or months.
- **Selection_Chip**: The compact label under the Activity Bucket_Chart that names the Chart_Selection, states its number of Expenses and totals, and clears it.
- **Drill_Down**: Opening the Activity_Screen with the filters, search text or Chart_Selection that show exactly the Expenses behind a figure the user chose on the Home_Screen or the Insights_Screen.
- **Category_Action**: A button on the Fallback_Notifier's notification that assigns one category to its Pending_Payment without opening the TapSpend_App.
- **Backup_File**: A JSON file created by the TapSpend_App on request that holds every Expense, category, card, Card_Alias, quick set, Budget and Merchant_Rule, and that the TapSpend_App can restore.
- **Text_Role**: One of the named text styles in the design document's Text roles table, for example Section_Title, Hero_Amount, Key_Figure, Figure_Label, Row_Title, Row_Detail, Status or Hint. Each combines a Dynamic Type text style, a weight, a font design and a color level.
- **Hero_Amount**: The largest text of a Home or Insights card: the card's total, in the rounded system font with monospaced digits.
- **Key_Figure**: A value shown under its own Figure_Label, such as the amount of "Spent so far", in a smaller size than the Hero_Amount.
- **Change_Badge**: A compact label that shows how a figure compares with a previous period, with an arrow SF_Symbol, the difference and a tone color.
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

1. THE Automation_Guide SHALL show step-by-step instructions to create a Transaction_Automation that selects the user's payment cards, uses Run Immediately, and runs the Capture_Intent with Card or Pass, Merchant, Amount and Name mapped to the matching parameters. **Superseded by 22.3 and 22.4 (2026-12-20):** the guide now prescribes Create New Shortcut inside the automation and warns against existing library shortcuts.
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
6. WHEN the user adds a card manually with a Wallet name, THE Card_Registry SHALL register the card so that later captures with a matching Wallet_Card_Name link to it. **Superseded by 24.1 (2026-12-20):** cards are created only from payments, because Wallet card names are product names that the user cannot be expected to type.
7. IF the user enters a Wallet name that matches another registered card, THEN THE Card_Registry SHALL reject the change and display a validation message. **Superseded by 24.3 (2026-12-20):** the user no longer enters Wallet names; uniqueness now holds across all Card_Aliases.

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
9. THE Category_Picker SHALL assign a category only after an explicit tap by the user. **Superseded by 30.15 (2026-12-20):** a category is still assigned only by an explicit user action, or by a Merchant_Rule the user created.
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
8. THE Insights_View SHALL display a chart of daily totals for periods of up to 31 days and of monthly totals for longer periods (amended 2026-12-26: every day or month is labeled, see criteria 33.1 and 33.2).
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
5. THE ExpenseCore package SHALL contain the Empty_Capture classification, the Card_Alias matching and Card_Merge planning, the merchant search, the Home_Screen and Insights_Screen projections, the Merchant_Rule matching, the Budget_Evaluator and the Spending_Pace_Calculator, and (amended 2026-12-26) the Chart_Selection membership, the cumulative pace series, the Category_Action planning, the Backup_File encoding and validation, and the CSV export.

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
11. THE Install_Script SHALL use an xtool AppImage pinned by SHA-256 checksum to a build of the official xtool commit that contains the anisette fix of pull request 539, until an official xtool release that contains the fix replaces the pin (amended 2026-12-20; xtool 1.24.0 was pinned before).
12. THE Install_Script SHALL keep the anisette server configurable through the XTL_OMNISETTE_URL environment variable read by the pinned xtool build, with ani.sidestore.io as the default.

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

### Requirement 22: Clear automation setup

**User Story:** As a user, I want the Shortcuts action and the in-app guide to show exactly how to connect the payment fields, so that every Apple Pay payment arrives with its amount, merchant and card.

#### Acceptance Criteria

1. THE Capture_Intent SHALL declare a parameter summary that shows the amount, merchant and card name parameters inline in the Shortcuts editor in the form "Log Amount at Merchant with Card Name".
2. THE Capture_Intent SHALL show the wallet label parameter in the expanded parameter list below the parameter summary in the Shortcuts editor.
3. THE Automation_Guide SHALL present these steps in this order: open the Automation tab in Shortcuts and create a new personal automation; choose the Wallet trigger and select the cards under "When I tap"; choose Run Immediately; choose Create New Shortcut; check that the new shortcut shows "Receive transaction as input"; add the TapSpend action Log Apple Pay Payment; connect Amount to Shortcut Input Amount, Merchant to Merchant, Card Name to Card or Pass and Wallet Label to Name; leave Show When Run and Open When Run off.
4. THE Automation_Guide SHALL state that the shortcut must be created with Create New Shortcut inside the automation, and that selecting an existing shortcut from the library leaves the payment fields unconnected.
5. THE Automation_Guide SHALL state that the TapSpend_App identifies a card by its name in Apple Wallet, which is often the card product name, for example "Debit Mastercard", rather than the bank name.
6. THE Automation_Guide SHALL state that a card appears in the TapSpend_App after its first captured payment, because iOS does not tell apps which cards an automation includes.
7. THE Automation_Guide SHALL include an advanced note that two Wallet cards with the same name can be told apart only with one automation per card in which Card Name is set to a distinct fixed text instead of Card or Pass.

### Requirement 23: Incomplete captures

**User Story:** As a user, I want the app to tell me when the automation sends no payment details and to show me what Wallet sent, so that I can fix the setup and correct the payment.

#### Acceptance Criteria

1. THE Capture_Intent SHALL classify an Automated_Capture as an Empty_Capture when its amount, merchant and card name parameters are all missing or empty after trimming whitespace.
2. WHEN the Capture_Intent persists an Automated_Capture, THE Capture_Intent SHALL record whether that capture is an Empty_Capture together with the most recent Automated_Capture time.
3. WHILE the most recent Automated_Capture is an Empty_Capture, THE Home_Screen SHALL display a warning that the automation is not sending payment details.
4. WHEN the user taps the empty-capture warning, THE TapSpend_App SHALL open the Automation_Guide.
5. WHEN the Capture_Intent persists an Automated_Capture that is not an Empty_Capture, THE Home_Screen SHALL hide the empty-capture warning.
6. WHEN the Capture_Intent receives an Automated_Capture with some but not all of amount, merchant and card name, THE Capture_Intent SHALL persist the Pending_Payment with the received fields, so that the user can complete the amount and the card in the Category_Picker under criteria 10.3 and 10.15.
7. IF the Amount_Parser rejects the captured amount text, THEN THE Category_Picker SHALL display the raw amount text received from Wallet next to the amount edit control.

### Requirement 24: Cards created from payments

**User Story:** As a user whose Wallet cards have product names such as "Debit Mastercard", I want cards to appear from my payments and to merge cards that are the same, so that spending per card is correct without typing Wallet names.

#### Acceptance Criteria

1. THE Card_Registry SHALL add a card only when an Automated_Capture carries a Wallet_Card_Name that matches no Card_Alias.
2. WHEN the Card_Registry adds a card, THE Card_Registry SHALL give the card one Card_Alias equal to the received Wallet_Card_Name.
3. THE Card_Registry SHALL assign every normalized Card_Alias to exactly one card.
4. WHEN the Capture_Intent receives a Wallet_Card_Name that matches a Card_Alias under the rule of criterion 8.3, THE Card_Registry SHALL link the Pending_Payment to the card that owns that Card_Alias.
5. THE Cards_Screen SHALL list every registered card with its display name, color, Card_Aliases and number of Expenses.
6. THE Cards_Screen SHALL be the Owning_Screen for card display names, colors, Card_Merges and card deletions.
7. WHEN the user merges a source card into a target card and confirms, THE Card_Registry SHALL move every Expense of the source card to the target card.
8. WHEN the user merges a source card into a target card and confirms, THE Card_Registry SHALL move every Card_Alias of the source card to the target card and delete the source card.
9. WHEN a Card_Merge completes, THE Card_Registry SHALL keep the display name and color of the target card.
10. WHEN a Card_Merge completes and the target card has no Card_Quick_Set, THE TapSpend_App SHALL move the Card_Quick_Set of the source card to the target card.
11. WHEN a Card_Merge completes and the target card has a Card_Quick_Set, THE TapSpend_App SHALL keep the Card_Quick_Set of the target card and delete the Card_Quick_Set of the source card.
12. WHEN a Card_Merge completes, THE Card_Registry SHALL link every later Automated_Capture whose Wallet_Card_Name matches a Card_Alias of either card to the target card.
13. WHILE no card is registered, THE Cards_Screen SHALL explain that cards appear after their first captured payment.
14. THE Cards_Screen SHALL explain that two Wallet cards with identical names share one TapSpend card, because iOS passes only the card name.

### Requirement 25: Data management

**User Story:** As the only user and tester of TapSpend, I want administrative delete and reset actions in one place, so that I can remove test payments and start fresh safely.

#### Acceptance Criteria

1. THE Settings_Screen SHALL provide a link to the Data_Management_Screen.
2. WHEN the user deletes one Expense with a swipe action on the Activity_Screen or from the expense editor and confirms, THE Expense_Store SHALL remove that Expense.
3. WHEN the user selects several Expenses on the Data_Management_Screen and confirms their deletion, THE Expense_Store SHALL remove exactly the selected Expenses.
4. WHEN the user chooses a period on the Data_Management_Screen and confirms the deletion of its Expenses, THE Expense_Store SHALL remove exactly the Expenses whose payment date lies within that period interval.
5. THE Data_Management_Screen SHALL link to the Cards_Screen for Card_Merges and card deletions.
6. WHEN the user deletes a card on the Cards_Screen and confirms, THE Card_Registry SHALL delete the card, its Card_Aliases and its Card_Quick_Set.
7. WHEN the user deletes a card and confirms, THE Expense_Store SHALL keep the Expenses of that card without a card.
8. WHEN the user confirms Reset all data, THE TapSpend_App SHALL delete every Expense, card, Card_Alias, Card_Quick_Set, Merchant_Rule, Budget and custom category.
9. WHEN Reset all data completes, THE Category_Library SHALL contain every built-in category as an active category with its original name, SF_Symbol and color.
10. WHEN Reset all data completes, THE TapSpend_App SHALL set the Default_Quick_Set to the suggested categories of criterion 1.3.
11. WHEN Reset all data completes, THE TapSpend_App SHALL keep the Default_Currency, the App_Lock setting, the Onboarding_Flow completion, the most recent Automated_Capture time and its Empty_Capture status.
12. WHILE the text typed in the Reset all data confirmation differs from the word RESET, THE Data_Management_Screen SHALL keep the Reset all data button disabled.
13. WHEN the user starts a Destructive_Action, THE TapSpend_App SHALL ask for confirmation in a native confirmation dialog that states the number of affected items.
14. WHEN a Destructive_Action removes Pending_Payments, THE Fallback_Notifier SHALL remove the delivered and scheduled notifications of those Pending_Payments.
15. WHERE notification permission is granted, WHEN a Destructive_Action completes, THE TapSpend_App SHALL set the app icon badge to the number of remaining Pending_Payments.
16. WHEN a Destructive_Action removes a card or category selected in the Filter_State, THE Filter_State SHALL reset that filter to all.
17. WHEN Reset all data completes, THE TapSpend_App SHALL remove every delivered and scheduled pending-payment and budget notification and keep the signing-expiry notification.
18. IF a Destructive_Action cannot be saved, THEN THE TapSpend_App SHALL keep all data unchanged and display an error message.

### Requirement 26: Single source of truth and native consistency

**User Story:** As a user, I want every setting in one obvious place and every screen to look and scroll like a native iOS 26 app, so that the app is predictable and calm to use.

#### Acceptance Criteria

1. THE TapSpend_App SHALL make each setting and each entity editable on exactly one Owning_Screen, as listed in the information architecture of the design document.
2. WHEN a screen other than the Owning_Screen shows a setting or entity, THE TapSpend_App SHALL display the value read-only or as a link to the Owning_Screen.
3. THE TapSpend_App SHALL use the Tab_Bar for top-level destinations, a navigation stack with back navigation inside each tab, sheets for creation and editing forms, and native confirmation dialogs or alerts for Destructive_Actions.
4. THE Settings_Screen SHALL give each configurable feature, namely categories, quick categories, cards, currency, budgets, merchant rules, App_Lock and automation setup, its own setup page.
5. THE TapSpend_App SHALL provide a default value for every setting, so that payments can be captured, categorized and reviewed after the Onboarding_Flow without visiting any setup page.
6. THE TapSpend_App SHALL apply one shared set of fonts, spacing, corner radii, semantic colors, category colors and card colors on every screen. The fonts are the Text_Roles of Requirement 37 (refined 2026-12-29).
7. THE Home_Screen and the Insights_Screen SHALL present money with large amount typography, category and card colors, SF_Symbols, native charts, progress indicators and lists built from the shared style of criterion 26.6. The amount typography is specified by criteria 37.3 to 37.6 (refined 2026-12-29).
8. WHILE the user scrolls any screen of the TapSpend_App, THE TapSpend_App SHALL keep the screen free of Content_Offset_Jumps.
9. WHILE the user scrolls any screen on an iPhone 11 or newer, THE TapSpend_App SHALL keep the Hitch_Time_Ratio below 5 milliseconds per second at the display's refresh rate of 60 Hz or 120 Hz.

### Requirement 27: Tab navigation

**User Story:** As a user, I want four clear tabs for my current status, my history, my analysis and my settings, so that I always know where to find something.

#### Acceptance Criteria

1. THE Tab_Bar SHALL show the tabs Home, Activity, Insights and Settings in this order.
2. WHEN the TapSpend_App launches after the Onboarding_Flow is complete, THE Tab_Bar SHALL select the Home tab.
3. THE Home_Screen SHALL display, for each currency with Expenses in This month or Last month, the This month total and its difference from the Last month total.
4. THE Home_Screen SHALL display the setup reminder of criterion 5.4, the empty-capture warning of criterion 23.3, the reinstall reminder of criterion 19.6 and the pending banner of criterion 11.1 above the spending summary while their conditions hold.
5. THE Home_Screen SHALL display, for each currency, up to 3 categories with the highest This month totals.
6. THE Home_Screen SHALL display the 5 most recent Expenses and a link to the Activity_Screen.
7. WHILE at least one Budget exists, THE Home_Screen SHALL display the read-only progress of every Budget for its current Budget_Period.
8. THE Activity_Screen SHALL list the Expenses matching the Filter_State grouped by day, newest first.
9. WHEN the user enters search text on the Activity_Screen, THE Activity_Screen SHALL list only the matching Expenses whose Normalized_Merchant contains the search text normalized by the same rule.
10. WHEN the user swipes an Expense row on the Activity_Screen, THE Activity_Screen SHALL offer the actions Change category and Delete.
11. WHEN the user chooses an active category after the Change category action, THE TapSpend_App SHALL assign that category to the Expense.
12. WHILE at least one Pending_Payment exists, THE Activity_Screen SHALL display a link to the Pending_Inbox.
13. THE Insights_Screen SHALL display the per-currency totals, breakdowns and charts of Requirement 14 for the Filter_State.
14. THE Insights_Screen SHALL display, for each currency, up to 5 Normalized_Merchants with the highest totals for the Filter_State, each with its total and number of Expenses.
15. THE Insights_Screen SHALL display, for each currency, the average spending per day, equal to the total divided by the number of local days of the selected period that have started at the current time.
16. WHILE the selected period is not a Current_Period, THE Insights_Screen SHALL display, for each currency, the difference between the total of the selected period and the total of the preceding period, which is the previous period of the same kind or, for a Custom range, the range of the same number of days that ends at its start (amended 2026-12-26: for a Current_Period the Spending_Pace_Section shows the comparison of criterion 32.12 instead).
17. THE Settings_Screen SHALL list categories, quick categories, cards, currency, budgets, merchant rules, the Automation_Guide with the most recent Automated_Capture time, App_Lock, the Data_Management_Screen and the signing information with the Signing_Expiry date.
18. THE Home_Screen and the Activity_Screen SHALL offer an Add expense action that opens the manual expense form.
19. WHEN the TapSpend_App routes to the Category_Picker, THE TapSpend_App SHALL present the Category_Picker over the selected tab and return to that tab when the Category_Picker closes.
20. THE Home_Screen and the Activity_Screen SHALL open the same Pending_Inbox screen.

### Requirement 28: One-row filters

**User Story:** As a user, I want the period, card and category filters in one compact row, so that filtering takes little space and one tap.

#### Acceptance Criteria

1. THE Activity_Screen and the Insights_Screen SHALL display a Filter_Row with the period, card and category filters at the top of the screen.
2. THE Filter_Row SHALL show each filter as a capsule button labelled with that filter's current selection.
3. WHEN the user taps a filter capsule, THE Filter_Row SHALL open a native menu that lists the options of that filter and marks the current selection.
4. THE Filter_Row SHALL give each capsule a tappable area of at least 44 by 44 points.
5. THE Activity_Screen and the Insights_Screen SHALL read and change the same Filter_State.
6. IF the three capsules do not fit the screen width at the current Dynamic Type size, THEN THE Filter_Row SHALL keep the capsules in one row that scrolls horizontally.
7. WHEN the user chooses Custom range in the period menu, THE Filter_Row SHALL open the custom range sheet, which applies criteria 13.8 and 13.9.

### Requirement 29: Smooth history scrolling

**User Story:** As a user with a long payment history, I want the Activity list to scroll smoothly without jumps, so that browsing feels native.

#### Acceptance Criteria

1. THE Activity_Screen SHALL create history content one Expense row at a time as rows approach the visible area.
2. THE Activity_Screen SHALL draw day sections with native list section styling and without a per-section blur material.
3. WHEN a day section enters the visible area during scrolling, THE Activity_Screen SHALL move the visible rows only by the distance of the user's gesture or the scroll deceleration.
4. WHILE the user scrolls a history of 1,000 Expenses across 365 days on an iPhone 11 or newer, THE Activity_Screen SHALL keep the Hitch_Time_Ratio below 5 milliseconds per second.
5. WHEN the user returns from the expense editor or the Category_Picker to the Activity_Screen, THE Activity_Screen SHALL keep its scroll position.
6. WHEN an Expense is captured, edited or deleted while the Activity_Screen is visible, THE Activity_Screen SHALL update the affected rows and keep the position of the topmost visible row.

### Requirement 30: Merchant memory and merchant rules

**User Story:** As a user who pays at the same shops often, I want suggestions from my history and optional rules such as "Always file Lidl as Groceries", so that repeat payments file themselves only when I asked for it.

#### Acceptance Criteria

1. THE Category_Picker SHALL derive the suggested category of criteria 10.7 and 10.8 from the categorized Expenses through the indexed Normalized_Merchant, without storing additional suggestion data.
2. WHILE the Category_Picker shows a Pending_Payment with a merchant that has no Merchant_Rule, THE Category_Picker SHALL offer an "Always file this merchant here" switch that is off for every Pending_Payment.
3. WHEN the user taps a category in the Category_Picker while the "Always file this merchant here" switch is on, THE TapSpend_App SHALL create a Merchant_Rule for the Normalized_Merchant of the payment and that category.
4. WHILE the Category_Picker shows a Pending_Payment whose Normalized_Merchant has a Merchant_Rule, THE Category_Picker SHALL show the category of the rule read-only with a link to the Merchant_Rules_Screen.
5. WHEN the user saves a new Merchant_Rule on the Merchant_Rules_Screen with a merchant name and an active category, THE TapSpend_App SHALL store the Merchant_Rule.
6. THE Merchant_Rules_Screen SHALL be the Owning_Screen for Merchant_Rules, listing every Merchant_Rule and allowing the user to change its category or delete it.
7. IF a new Merchant_Rule has the same Normalized_Merchant as an existing Merchant_Rule, THEN THE Merchant_Rules_Screen SHALL reject the rule and display a validation message that links to the existing rule.
8. WHEN the Capture_Intent persists an Automated_Capture with a valid amount and no possible-duplicate mark whose Normalized_Merchant has a Merchant_Rule with an active category, THE Capture_Intent SHALL assign the category of the rule to the Expense in the same transaction.
9. WHEN a Merchant_Rule assigns the category of an Automated_Capture, THE Capture_Intent SHALL skip the Category_Picker and the fallback notification and return a dialog that states the formatted amount, the merchant and the category.
10. IF an Automated_Capture that matches a Merchant_Rule has no valid amount or is marked as a possible duplicate, THEN THE Capture_Intent SHALL keep the payment as a Pending_Payment.
11. WHILE a Pending_Payment matches a Merchant_Rule with an active category, THE Category_Picker SHALL mark the category of the rule as suggested in place of the history-based suggestion.
12. IF the category of a Merchant_Rule is archived, THEN THE Capture_Intent SHALL keep matching Automated_Captures as Pending_Payments.
13. WHILE the category of a Merchant_Rule is archived, THE Merchant_Rules_Screen SHALL mark the rule as inactive and offer to choose another active category or delete the rule.
14. WHEN the archived category of a Merchant_Rule is restored, THE Capture_Intent SHALL apply the Merchant_Rule to later Automated_Captures.
15. THE TapSpend_App SHALL assign a category to an Expense only through an explicit user action, namely a tap in the Category_Picker, the manual expense form, the expense editor or the Change category action, or by applying a Merchant_Rule the user created.
16. THE Capture_Intent SHALL evaluate Merchant_Rules only while persisting an Automated_Capture.
17. WHEN the user deletes a Merchant_Rule, THE TapSpend_App SHALL keep the categories of the Expenses that the rule filed earlier.

### Requirement 31: Budgets

**User Story:** As a user, I want optional recurring spending limits, overall or per category, so that I can see at a glance whether I am on track without setting them up again every period.

#### Acceptance Criteria

1. THE TapSpend_App SHALL provide every feature other than budget progress and budget notifications without any Budget.
2. WHEN the user saves a new Budget on the Budgets_Screen with a scope of overall or one active category, a period kind of day, week, month or year, a currency and a limit, THE TapSpend_App SHALL store the Budget as one recurring definition.
3. IF the entered limit is not a number greater than zero, THEN THE Budgets_Screen SHALL keep the form open and display a validation message.
4. IF a new Budget has the same scope, period kind and currency as an existing Budget, THEN THE Budgets_Screen SHALL reject the Budget and display a validation message.
5. THE Budgets_Screen SHALL be the Owning_Screen for Budgets.
6. WHEN the user taps a budget progress element on the Home_Screen or the Insights_Screen, THE TapSpend_App SHALL open that Budget on the Budgets_Screen in the Settings tab.
7. THE Budget_Evaluator SHALL evaluate a Budget for every Budget_Period from the Budget_Period that contains the creation time of the Budget up to the current Budget_Period.
8. THE Budget_Evaluator SHALL produce exactly one evaluation for each such Budget_Period.
9. WHEN the user changes the limit of a Budget, THE Budget_Evaluator SHALL use the new limit for the current Budget_Period and every later Budget_Period.
10. THE Budget_Evaluator SHALL evaluate every earlier Budget_Period with the last limit that was set before that Budget_Period ended.
11. THE Budget_Evaluator SHALL compute the spent amount of every Budget_Period, past or current, from the Expenses in the Expense_Store at the time of evaluation.
12. THE Budget_Evaluator SHALL count for an overall Budget every Expense with an amount in the currency of the Budget, including Pending_Payments with an amount.
13. THE Budget_Evaluator SHALL count for a category Budget only the Expenses assigned to that category with an amount in the currency of the Budget.
14. THE Budget_Evaluator SHALL ignore Expenses in currencies other than the currency of the Budget, without converting amounts.
15. THE Budget_Evaluator SHALL resolve each Budget_Period with the Period_Resolver in the device's current calendar, first weekday and time zone.
16. THE Budget_Evaluator SHALL report a spent amount equal to the per-currency total that the Insights_View reports for the same interval with all cards and with the category of the Budget, or all categories for an overall Budget.
17. THE Home_Screen and the Insights_Screen SHALL display the current Budget_Period of each Budget as a read-only native progress ring or bar with the spent amount, the limit and the remaining amount.
18. WHILE the spent amount of a Budget_Period exceeds the limit, THE Home_Screen and the Insights_Screen SHALL show the amount over the limit in place of the remaining amount.
19. WHEN the user creates a Budget, THE Budgets_Screen SHALL set the limit notification of the Budget to off.
20. WHERE the limit notification of a Budget is on, WHEN the spent amount of the current Budget_Period reaches or exceeds the limit, THE TapSpend_App SHALL post one local notification that names the Budget and states the spent amount and the limit.
21. THE TapSpend_App SHALL post at most one limit notification per Budget and Budget_Period.
22. THE TapSpend_App SHALL post limit notifications with the passive interruption level and without sound.
23. THE TapSpend_App SHALL check budget limits only after an Expense is captured, saved, assigned, restored or deleted, and when the TapSpend_App becomes active.
24. THE Budgets_Screen SHALL keep the scope, period kind and currency of a Budget fixed after the Budget is created.
25. WHEN the user deletes a Budget and confirms, THE TapSpend_App SHALL remove the Budget, its limit history and its delivered limit notification.
26. WHILE the category of a category Budget is archived, THE Budgets_Screen SHALL show the Budget with an archived label.
27. WHILE the category of a category Budget is archived, THE Budget_Evaluator SHALL continue to evaluate the Budget.

### Requirement 32: Spending pace and budget insights (amended 2026-12-26)
**User Story:** As a user, I want to see how fast I am spending in the current period and how much budget is left per day, so that I can adjust before the period ends.
#### Acceptance Criteria
1. Superseded by 32.9 (2026-12-26): THE Insights_Screen SHALL provide a link to the Spending_Pace_Page.
2. WHILE the selected period is a Current_Period, THE Spending_Pace_Section SHALL display, for each currency, the amount spent so far for the Filter_State.
3. WHILE the selected period is a Current_Period, THE Spending_Pace_Section SHALL display, for each currency, a projection to the end of the period equal to the spent amount multiplied by the number of local days in the period and divided by the number of elapsed days, where elapsed days are the local days from the period start through the current day inclusive.
4. WHILE the selected period is a Current_Period, THE Spending_Pace_Section SHALL display, for each currency, the total of the previous period of the same kind and the difference between the projection and that total.
5. WHILE the selected period is a Current_Period, the card filter selects all cards, and a Budget exists with the kind of the period, the currency and a scope equal to the category filter, THE Spending_Pace_Section SHALL display the budget remaining per day, equal to the limit minus the spent amount divided by the remaining days including the current day, or zero when the spent amount reaches the limit.
6. Superseded by 32.13 (2026-12-26): IF the selected period is not a Current_Period, THEN THE Spending_Pace_Page SHALL display the period total and a note that pace applies only to the current day, week, month or year.
7. THE Spending_Pace_Calculator SHALL compute projections and remaining amounts with exact decimal arithmetic, multiplying before dividing, and round only the displayed values to the fraction digits of the currency.
8. THE Spending_Pace_Calculator SHALL count days with the Period_Resolver, so that a day with a daylight-saving transition counts as one day.
9. THE Insights_Screen SHALL show the Spending_Pace_Section for each currency inside that currency's section, without a separate page.
10. WHILE the selected period is a Current_Period, THE Spending_Pace_Section SHALL display a cumulative chart with the running total of the selected period through the current day, the running total of the preceding period aligned by day of the period, and the projection drawn from the current running total to the projected total at the end of the period.
11. WHEN the user touches or drags across the cumulative chart, THE Spending_Pace_Section SHALL display, for the touched day of the period, the running totals of the selected period and of the preceding period.
12. WHILE the selected period is a Current_Period, THE Spending_Pace_Section SHALL display, for each currency, the difference between the running total through the current day and the running total of the preceding period through the same day of the period, or through its last day when the preceding period has fewer days.
13. IF the selected period is not a Current_Period, THEN THE Insights_Screen SHALL hide the Spending_Pace_Section and display the comparison of criterion 27.16.
14. THE cumulative chart SHALL label its days or months by the rule of criteria 33.1 and 33.2.
### Requirement 33: Interactive charts
**User Story:** As a user, I want to read every day on a chart and tap or drag across bars to see the payments behind them, so that a spike leads me straight to its payments.
#### Acceptance Criteria
1. THE Bucket_Chart SHALL label every bar on its horizontal axis: each day bar with its day of the month and each month bar with its abbreviated month name.
2. IF the labels of all bars do not fit the chart's width at the current Dynamic Type size, THEN THE Bucket_Chart SHALL scroll horizontally, show as many whole bars as fit, and first show the bar that contains the current time or, for a past period, the last bar.
3. THE Activity_Screen SHALL display, above its list, a Bucket_Chart of the Expenses that match the Filter_State.
4. WHILE the matching Expenses use more than one currency, THE Activity_Screen SHALL plot the Default_Currency when it is among them and otherwise the currency with the most matching Expenses, and SHALL offer a menu to plot another of those currencies.
5. WHEN the user taps a bar of the Activity Bucket_Chart, THE Activity_Screen SHALL highlight that bar and list only the matching Expenses whose payment date lies in that bar's day or month.
6. WHEN one bar is selected and the user taps another bar, THE Activity_Screen SHALL select the contiguous range of bars from the selected bar to the tapped bar and list only the matching Expenses whose payment date lies in that range; WHEN a range is selected and the user taps a bar outside it, THE Activity_Screen SHALL select only the tapped bar (amended 2026-12-26: originally touch, hold and drag, which could not share the scrolling chart inside the list).
7. WHILE a Chart_Selection is active, THE Activity_Screen SHALL display a Selection_Chip with the selected day, month or range, the number of listed Expenses, their total in each currency and a control that clears the Chart_Selection.
8. WHEN the user clears the Chart_Selection, taps a selected bar or changes the Filter_State, THE Activity_Screen SHALL clear the Chart_Selection and list every Expense that matches the Filter_State.
9. WHILE a Chart_Selection is active, THE Activity_Screen SHALL apply the merchant search of criterion 27.9 to the Expenses of the Chart_Selection.
10. WHEN the user taps a bar or selects a range of bars on the Insights_Screen Bucket_Chart, THE TapSpend_App SHALL open the Activity_Screen with the same Chart_Selection.
11. THE Insights_Screen SHALL display, for each currency, a donut chart of the per-category breakdown of criterion 14.4.
12. WHEN the user taps a sector of the donut chart, THE Insights_Screen SHALL highlight that sector and show the category's name, total and share in the centre of the donut with a Show payments action.
13. THE Bucket_Chart, the donut chart and the cumulative chart SHALL expose each bar, sector and day to assistive technologies with its full label, and SHALL let assistive technologies select a bar or a range and clear the selection without a drag gesture.
14. THE Activity Bucket_Chart SHALL keep a fixed height that includes the Selection_Chip, so that selecting, clearing or changing the plotted currency does not move the list below the chart.
15. THE Chart_Selection SHALL use the bar intervals of the Insights_View aggregation, so that the listed Expenses of the plotted currency add up exactly to the heights of the selected bars.
### Requirement 34: Drill-down to payments
**User Story:** As a user, I want every total and ranking to open the payments behind it, so that I can check any number.
#### Acceptance Criteria
1. WHEN the user chooses Show payments for a category on the Insights_Screen, from its breakdown row or its donut sector, THE TapSpend_App SHALL open the Activity_Screen with the Filter_State category set to that category and the period and card filters unchanged.
2. WHEN the user chooses Show payments for the Uncategorized entry, THE TapSpend_App SHALL open the Pending_Inbox from the Activity_Screen.
3. WHEN the user chooses Show payments for a card row on the Insights_Screen, THE TapSpend_App SHALL open the Activity_Screen with the Filter_State card set to that card and the period and category filters unchanged.
4. THE Insights_Screen SHALL NOT offer Show payments for the Unknown card entry, which the Filter_State cannot express.
5. WHEN the user chooses Show payments for a merchant row on the Insights_Screen, THE TapSpend_App SHALL open the Activity_Screen with the merchant search text set to that merchant's name.
6. WHEN the user taps a top category on the Home_Screen, THE TapSpend_App SHALL open the Activity_Screen with the Filter_State set to This month, all cards and that category.
7. WHEN the user taps the This month summary of a currency on the Home_Screen, THE TapSpend_App SHALL open the Activity_Screen with the Filter_State set to This month, all cards and all categories.
8. WHEN the TapSpend_App opens the Activity_Screen for a Drill_Down, THE Activity_Screen SHALL clear the search text and the Chart_Selection that the Drill_Down does not set and SHALL show its list from the top.
9. THE Filter_Row SHALL show the filters that a Drill_Down applied, so that the user can change or reset them there.
### Requirement 35: Categorizing from the notification
**User Story:** As a user, I want to file a payment straight from its notification, so that I do not have to open the app.
#### Acceptance Criteria
1. WHEN the Fallback_Notifier posts a notification for a Pending_Payment that has a valid amount and is not a possible duplicate, THE notification SHALL offer up to 3 Category_Actions followed by a Choose action.
2. THE Category_Actions SHALL be the suggested category of Requirement 10 when one exists, followed by the Quick_Categories that apply to the payment's card in their saved order, without repeats, limited to active categories and to the first 3.
3. WHILE a Pending_Payment has no valid amount or is a possible duplicate, THE Fallback_Notifier SHALL offer only the Choose action on its notification.
4. WHEN the user chooses the Choose action, THE TapSpend_App SHALL open the Category_Picker for that Pending_Payment.
5. WHEN the user chooses a Category_Action, THE TapSpend_App SHALL assign that category to the Pending_Payment with the command of criterion 27.11, remove the payment's notifications and update the badge, without bringing the TapSpend_App to the foreground.
6. IF the Expense is no longer a Pending_Payment or no longer exists when a Category_Action arrives, THEN THE TapSpend_App SHALL change nothing.
7. IF the chosen category is archived or deleted when a Category_Action arrives and the Expense is still a Pending_Payment, THEN THE TapSpend_App SHALL keep the payment pending and post its notification again with the current Category_Actions.
8. WHILE App_Lock is enabled, THE Category_Actions SHALL require device authentication before they run.
9. THE notification's action identifiers and payload SHALL identify the payment and the categories only by UUID.
10. WHEN categories or Quick_Categories change, THE Fallback_Notifier SHALL use the changed values for every notification it posts afterwards.
### Requirement 36: Backup, restore and export
**User Story:** As the only user, whose data lives only on this iPhone and who reinstalls the app every week, I want to save a backup file, restore it and export my payments, so that I cannot lose my history.
#### Acceptance Criteria
1. THE Data_Management_Screen SHALL offer Create backup, Restore from backup and Export payments as CSV.
2. WHEN the user chooses Create backup, THE TapSpend_App SHALL write one Backup_File with every Expense, every category with its name, SF_Symbol, color and archive state, every card with its Card_Aliases, the Default_Quick_Set, every Card_Quick_Set, every Budget with its limit history and every Merchant_Rule, and SHALL let the user save it with the system file exporter.
3. THE Backup_File SHALL be UTF-8 JSON with a format version, its creation time and the app version, SHALL store every amount as canonical decimal text, and SHALL store every date exactly, so that a restore returns the stored dates unchanged (refined 2026-12-29).
4. WHEN the user picks a file to restore, THE TapSpend_App SHALL validate the whole file before changing any data: a supported format version, readable records, unique record identifiers, amounts greater than zero in canonical text, every referenced category and card present in the file, every built-in category present, every normalized Card_Alias assigned to one card, and every quick set valid under Requirement 3.
5. IF the picked file fails validation, THEN THE TapSpend_App SHALL keep all data unchanged and display what is wrong.
6. IF the picked file has a newer format version than the TapSpend_App supports, THEN THE TapSpend_App SHALL keep all data unchanged and state that a newer version of the app made the file.
7. WHEN the picked file is valid, THE TapSpend_App SHALL ask for confirmation in a native confirmation dialog that states the number of Expenses and cards that will be replaced and the number of Expenses and cards in the file.
8. WHEN the user confirms a restore, THE TapSpend_App SHALL replace every Expense, card, Card_Alias, quick set, category, Budget and Merchant_Rule with the contents of the file in one transaction and SHALL keep the preferences and automation status of criterion 25.11.
9. WHEN a restore completes, THE TapSpend_App SHALL apply the notification, badge and filter consistency of criteria 25.14 to 25.17.
10. IF a restore cannot be saved, THEN THE TapSpend_App SHALL keep all data unchanged and display an error message.
11. WHEN a Backup_File created by the TapSpend_App is restored, THE Expense_Store SHALL contain exactly the records that were stored when the Backup_File was created.
12. WHEN the user picks a Backup_File with an older format version, THE TapSpend_App SHALL restore it and treat the kinds of records that version did not contain as empty.
13. WHEN the user chooses Export payments, THE TapSpend_App SHALL write a CSV file with a header row and one row per Expense, newest first, holding the payment date and time with its UTC offset, the amount as canonical decimal text, the currency code, the merchant, the category name or nothing for a Pending_Payment, the card display name, the note and the source, and SHALL let the user save it with the system file exporter.
14. THE CSV file SHALL follow RFC 4180 quoting and SHALL prefix a text cell that starts with "=", "+", "-" or "@" with an apostrophe, so that spreadsheet apps do not evaluate it as a formula.
15. THE TapSpend_App SHALL write Backup_Files and CSV files only when the user asks and only to the location the user chooses in the system file exporter, and SHALL never send them over a network itself.
16. THE Data_Management_Screen SHALL show the date of the most recent Backup_File the user saved.
### Requirement 37: Text hierarchy and typography
**User Story:** As a user, I want headings, amounts, labels, details, warnings and hints to look different from each other, so that I can see at a glance what matters on every screen instead of reading plain text.
#### Acceptance Criteria
1. THE TapSpend_App SHALL style every text with one Text_Role of the design document, and each Text_Role SHALL be built on a built-in Dynamic Type text style, so that every text follows the user's text size and Bold Text setting.
2. THE TapSpend_App SHALL make Text_Roles that appear together differ in size or weight, and SHALL never distinguish two Text_Roles by color alone.
3. THE TapSpend_App SHALL show every money amount in the rounded system font with monospaced digits, in the weight of its Text_Role, so that amounts stand out from words and line up in lists.
4. WHEN a screen shows a label with its value, such as "Spent so far" with its amount, THE TapSpend_App SHALL show the label as a Figure_Label and the value as a separate, more prominent text, instead of one sentence, and VoiceOver SHALL read the pair as one element with the label first.
5. THE Home_Screen spending summary and each Insights currency section SHALL show exactly one Hero_Amount, which SHALL be the largest text of that card, and SHALL show their other figures as Key_Figures with Figure_Labels.
6. WHEN the TapSpend_App compares a figure with a previous period, THE TapSpend_App SHALL show the difference as a Change_Badge: an upward arrow and the warning tone for more spending, a downward arrow and the positive tone for less spending, and an equals sign and the secondary level for the same amount, each with words that state the direction.
7. THE section titles of the Home_Screen and Insights_Screen cards SHALL be larger and bolder than the rows below them, and the Settings_Screen and forms SHALL use the native grouped-list section headers and footers.
8. THE TapSpend_App SHALL show each list row's main text (merchant, category, card or setting name) in the Row_Title role, its details (category, card, count, date or time) in the smaller Row_Detail role at the secondary level, and its amount at the trailing edge in the Row_Amount role.
9. THE TapSpend_App SHALL show "Amount needs review" and "Possible duplicate" in the Status role with an SF_Symbol in the warning tone, and "Unknown merchant" and "No card" at the secondary level, so that missing values never look like captured ones.
10. THE TapSpend_App SHALL show hints and explanations, such as chart hints, section footers and the notes of the Automation_Guide, in the Hint role at the secondary level, after the content they explain.
11. THE TapSpend_App SHALL show tappable text that is not a button, such as See all, Show payments and links to an Owning_Screen, in the tint color with the semibold weight of its Text_Role.
12. THE Automation_Guide and the Onboarding_Flow SHALL show each step's number as a numbered badge, and SHALL show in semibold the names of the Shortcuts controls and fields the user must tap or connect, such as Create New Shortcut, Amount and Card or Pass.
13. THE TapSpend_App SHALL show chart axis labels and annotations in the Chart_Label role with monospaced digits at the secondary level, and the readout of a selected bar or day with its amounts emphasized.
14. WHILE an accessibility text size is selected, THE TapSpend_App SHALL keep the same order of prominence between Text_Roles, SHALL wrap labels instead of truncating them, and SHALL keep each Hero_Amount on one line by scaling it down to no less than half of its size.
15. WHILE Differentiate Without Color is on, THE TapSpend_App SHALL keep every Status and Change_Badge understandable from its SF_Symbol and words.
16. THE TapSpend_App SHALL use at most five Text_Roles within one card section and at most four within one list row, so that emphasis stays meaningful (amended 2026-12-29 during task 25.4: a Home card needs an Eyebrow, a Hero_Amount, a Change_Badge and a Figure_Label with its Key_Figure).
17. THE TapSpend_App SHALL use only the system font families (SF Pro and SF Pro Rounded) for text, and SHALL size text only through Dynamic Type text styles or sizes scaled relative to a text style.
18. WHEN a figure on screen changes while it is visible, THE TapSpend_App SHALL animate its digits with a numeric text transition, and SHALL change it without animation while Reduce Motion is on.
