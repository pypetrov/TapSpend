---
inclusion: always
---

# TapSpend: product and owner decisions

TapSpend is a personal-use native iPhone expense tracker for one owner (Petar, GitHub `pypetrov`). The repository `pypetrov/TapSpend` is **public**. There is no backend, no account and no network service: data lives in a local Core Data (SQLite) store on the iPhone.

The full specification is in `.kiro/specs/apple-pay-expense-tracker/` (`requirements.md`, `design.md`, `tasks.md`). It is the source of truth for behaviour. This file records the owner's decisions and context that the spec does not explain.

## How capture works
An Apple Pay payment triggers a Shortcuts **Wallet "Transaction" automation**. The automation runs TapSpend's App Intent **"Log Apple Pay Payment"** (`TapSpendApp/Capture/LogApplePayPaymentIntent.swift`), which stores a pending payment. The app then opens a one-tap category picker, or posts a fallback notification.

FinanceKit (US/UK only), bank APIs, PassKit and Sign in with Apple were rejected, because they cannot read the owner's Bulgarian cards.

The setup verified on the owner's iPhone (iOS 26.5.2), now in the in-app Automation Guide:
1. Shortcuts → Automation → + → Wallet. Choose the cards under "When I tap", then choose Run Immediately.
2. Choose **Create New Shortcut**. Picking an existing library shortcut leaves every field unconnected, so payments arrive empty. This happened in real testing.
3. In the new shortcut ("Receive transaction as input"), add "Log Apple Pay Payment". Connect each field through Select Variable → Shortcut Input:
   - Amount → **Amount**
   - Merchant → **Merchant**
   - Card Name → **Card or Pass**
   - Wallet Label → **Name**
4. Turn Show When Run and Open When Run off.

## Facts from real-device testing
- Wallet names cards by product, not by bank. The owner's cards reach the app as **"Debit Mastercard"** (this is the UBB card), **"Revolut Visa"** and **"Ваучер Храна"**.
- The owner uses only one "Revolut Visa". Two cards with the same Wallet name cannot be told apart, because iOS passes only the name.
- iOS does not tell apps which cards an automation includes. A card appears in TapSpend with its first payment.
- The default currency is EUR. The interface language is English. Bulgarian localization is optional (task 11.6).

## Owner decisions
- **Cards come only from payments.** A new Wallet name auto-creates a card, and later payments with that name link to it. The owner can rename a card's display name and merge cards (aliases). The owner never types a Wallet name.
- **One source of truth (requirement 26) applies to the whole app.** Every setting and entity is editable in exactly one place; other screens show it read-only or link to that place. No configuration is duplicated across pages.
- **The owner wants a native, polished and easy-to-navigate app with visual variety.** Use four tabs: Home, Activity, Insights, Settings. The period, card and category filters sit in one horizontal row. History scrolling must be smooth, with no hitch or jump when a new day section appears (this was a real bug on the device).
- **Budgets** are optional and never required. A budget is one recurring definition (day, week, month or year) that carries over to the next period. Each budget is configured in one place, Settings > Budgets.
- **Merchant rules** are optional and created by the owner. They are the only allowed source of automatic categorization. They must be lightweight: no background work and no heavy storage.
- **Data management** is an admin page with delete, bulk delete, merge and "Reset all data". It is meant for testing and later use.
- **Charts (2026-12-26):**
  - Every chart labels every day, for example 23, 24, 25, never every other day. A chart scrolls sideways when the labels don't fit.
  - The Activity chart selects one bar with a tap, or a range by tapping a first and then a last bar, and narrows the list to those payments. A tap on a selected bar clears it. Hold-and-drag was dropped (2026-12-26): on the Simulator it scrolled the chart instead of selecting.
  - Every Home and Insights figure opens the payments behind it (drill-down).
- **Spending pace (2026-12-26)** is a section of Insights with a cumulative chart, not a separate page, so no figure is shown twice.
- **Notification category buttons (2026-12-26):** the fallback notification gets category buttons, so a payment can be filed without opening the app.
- **Backups (2026-12-26):** a backup file, restore and CSV export, because the data lives only on the iPhone and the app is reinstalled weekly. Files leave the phone only through the system file exporter.
- **Text hierarchy (2026-12-29):** the owner found that every text looked the same (one font, size and weight). Every text now has a Text_Role (Requirement 37): headings, amounts, labels, values, details, statuses, hints and links each look different. Amounts use SF Pro Rounded with monospaced digits, a label and its value are two texts rather than one sentence, and comparisons are badges with arrows. More spending is orange, less is green (confirmed by the owner 2026-12-29).
- **Recurring-payment detection** was discussed and deferred (task 24, to be discussed).
- The Home Screen widget is the last task group and is still to be discussed.
- iCloud sync may come later. It is not in scope now.

## Installing on the iPhone
- Builds come from the GitHub Actions `ios.yml` artifact `tapspend-unsigned-ipa`.
- The owner installs from his **Ubuntu laptop** with `scripts/install-on-iphone.sh`. The script uses xtool with his free Apple ID over USB.
- Development also happens on that laptop, with iOS builds and tests on GitHub Actions (see `workflow.md`). The owner's 2017 Intel MacBook Air cannot run Xcode 27 and is not used.
- Free Apple ID signing expires after **7 days**, so the owner reinstalls weekly. His data survives reinstalls.
- The app shows a reinstall reminder (tasks 9.7–9.8).
- The paid Apple Developer Program was discussed as optional. It gives one-year signing. It has not been chosen.
