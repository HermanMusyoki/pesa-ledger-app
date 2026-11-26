# Pesa Ledger

An offline-first personal and business finance app for a Kenyan freelancer who earns from client projects, resells laptops and accessories, and may also draw a salary. Built with Flutter, Riverpod and Drift (SQLite).

It answers four questions:

1. How much money did I receive this month, and from which activities?
2. Where did I spend my money?
3. How much do I have in M-Pesa, bank and cash?
4. How much gross profit did I make on the products I sold?

| Home | Reports | Profit | Record a sale | Dark |
|---|---|---|---|---|
| ![Home](screenshots/home.png) | ![Reports](screenshots/reports.png) | ![Profit](screenshots/reports_profit.png) | ![Sale](screenshots/add_sale.png) | ![Dark](screenshots/home_dark.png) |

## Features

- **Opening balances** for M-Pesa, bank and cash on first launch (or start at zero). Add more accounts later, e.g. a second bank or Airtel Money.
- **Home** keeps *current balances* and *this month's flows* (money in, money out, net cash flow) visibly separate, followed by recent transactions you can open, edit or delete.
- **Add transaction**: Money in, Money out or Transfer. Activity (Client projects, Computer & accessory sales, Employment, Personal) is separate from category (Client deposit, Hosting, Groceries…) and account. Optional project tags group related payments and costs.
- **Transfers** don't change your total. An optional fee comes out of the source account and is the only part counted as spending.
- **Stock**: record purchases (item, quantity, unit cost) and sales (pick the batch, quantity, price). Gross profit uses the cost of the units actually sold, in the month they were sold. Overselling is blocked, and edits that would invalidate an existing sale are blocked with an explanation.
- **Reports** by month, filterable by activity and account: money in by activity and by category, spending by category, personal vs business, sales revenue, cost of units sold, gross profit and a 6-month trend. Every total opens the transactions behind it.
- **Backup and restore** as JSON. Restore validates the whole file first, shows what will be restored, asks for confirmation and replaces data in a single database transaction, so a failed restore leaves existing data intact.
- **Demo mode** (opt-in, in Settings) uses a separate database with sample data for screenshots. The real app starts empty.

## Setup

Requires Flutter 3.50+ (Dart 3.14+).

```bash
flutter pub get
dart run build_runner build   # generates lib/data/database.g.dart
flutter test
```

### Run on an Android emulator

1. Install Android Studio and create a device in **Device Manager** (e.g. Pixel 8, API 35), then start it.
2. Check Flutter sees it: `flutter devices`.
3. Run: `flutter run`.
4. To see the app with data: **Settings → Demo mode → Use demo data**. Turn it off to return to your real (separate) books.

Release build: `flutter build apk --release` (output in `build/app/outputs/flutter-apk/`).

End-to-end test on a connected device or emulator (real database, includes a restart):

```bash
flutter test integration_test
```

### Download a build

Every push to `main` builds a debug-signed APK and publishes it as the **Latest build** pre-release under [Releases](../../releases/tag/latest). Open that page on your phone, download `pesa-ledger.apk` and allow installs from your browser when Android asks.

## Architecture

```
lib/
  core/       money (integer minor units, KSh parse/format), dates, Month
  domain/     plain models, Ledger calculations, validation (no Flutter or DB)
  data/       Drift schema, seed data, LedgerRepository (atomic writes)
  app/        Riverpod providers, theme, app shell
  features/   home, transactions, reports, settings, backup, onboarding
  ui/         shared widgets (AmountText, MoneyField, empty states)
```

- **Money is never a double.** Amounts are stored as integer cents (`KSh 1 = 100`). Input is parsed from text straight to cents, and backups reject non-integer amounts.
- **Balances are derived, not stored.** Each balance is the opening balance plus the effect of every transaction, so it can't drift out of sync with the history. This is fast at personal scale.
- **Calculations are pure.** `Ledger` takes plain lists and computes balances, monthly summaries and profit. Widgets only display results, and tests exercise the money logic without a device.
- **Multi-row writes are transactional.** A stock purchase writes the transaction and its batch together. A sale checks available stock and writes inside the same database transaction.
- **State.** `ledgerProvider` streams a fresh `Ledger` whenever any table changes. The database provider can be swapped for an in-memory one in tests and switches files for demo mode.

## Data model

| Table | Key fields | Notes |
|---|---|---|
| `accounts` | name, kind (mpesa/bank/cash/other), openingBalanceMinor, archived | Opening balance is not income |
| `activities` | name, isBusiness | Drives personal vs business spending |
| `categories` | name, direction (in/out), systemKey | System keys: `product_sale`, `stock_purchase`, `transaction_fees` |
| `txns` | type, date (`YYYY-MM-DD`), amountMinor, accountId, toAccountId, feeMinor, activityId, categoryId, note, project | Types: income, expense, transfer, stockPurchase, sale |
| `stock_batches` | txnId (the purchase), itemName, quantity, unitCostMinor | One batch per purchase |
| `sale_lines` | txnId (the sale), batchId, quantity, unitPriceMinor | Cost of units sold = quantity × batch unit cost |

Effect on balances:

| Type | Account effect | Monthly flow |
|---|---|---|
| income, sale | + amount | money in |
| expense, stockPurchase | − amount | money out |
| transfer | source − (amount + fee), destination + amount | fee only, as money out |

Stock purchases count as money out (cash basis) but only reduce gross profit when the units are sold.

## Tests

`flutter test` runs 50 tests:

- **Acceptance scenario** (`test/acceptance_test.dart`): closing balances 34,000 / 20,000 / 0, money in 52,000, money out 28,000, net 24,000, laptop gross profit 7,000.
- **Stock**: partial sales, batches with different costs, profit in the month of sale, overselling, editing and deleting purchases and sales, rollback on failure.
- **Transactions**: transfer fees, same-account transfers, editing amount and account, deletes, project tags, filters.
- **Backup**: full round trip, eight kinds of invalid file, and a restore that fails part-way leaving data intact.
- **Widgets**: onboarding, adding an expense, required-field errors, same-account transfer, double-tapping Save records one entry.
- **Demo data**: passes the full backup validator for several dates.
- **End-to-end acceptance** (`integration_test/acceptance_flow.dart`): the same scenario entered by tapping through the real screens, then checking Home and Reports, then restarting the app and checking again. It runs on the host against a SQLite file, and in CI on an Android emulator (API 34).

Screenshots are rendered by `flutter test tool/screenshots_test.dart --update-goldens`.

## Limitations (v1)

- A sale draws from one batch. To sell units from two batches with different costs, record two sales.
- Delivery and other costs of buying stock are separate business expenses, not added to the unit cost.
- Backups are unencrypted JSON. There is no app lock yet.
- The type of an entry can't be changed while editing. Delete it and add a new one instead.
