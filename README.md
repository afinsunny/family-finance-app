# Family Finance

A family budget and money app for Afin and Neethu, the successor to the old
single-file `family-budget.html` planner. Flutter, Android first.

- All data is JSON on the phone (`data.json`), synced through Google Drive in Phase 3.
- Every record has `id`, `createdAt`, `updatedAt`, `updatedBy`, `deleted` so two phones merge record by record.
- Money is stored in paise (whole numbers). Shown as ₹1,00,000; dates as 07-Dec-2026.

## Layout

| Folder | What |
| --- | --- |
| `lib/models` | Record types |
| `lib/data` | Store, atomic JSON file, merge, seed data from the old app |
| `lib/logic` | Calculations: balances, budgets, daily budget, recurring, alerts |
| `lib/ui` | Screens and widgets |
| `test` | Unit tests (`flutter test`) |

## Builds

Every push to `main` runs analyze and tests and builds a release APK
(GitHub Actions). The APK is attached to a GitHub release named `Build N`.

The release signing key is committed in this private repository
(`android/app/release.jks` + `android/key.properties`), as Afin chose on
2026-12-07, so every build has the same signature: updates install over the old
app without losing data, and Google sign-in (Phase 3) always sees the same
SHA-1. Keep the repository private.

Release key SHA-1: `E3:87:3D:3D:AF:90:48:BF:29:DC:9B:9A:A9:8C:ED:75:94:E0:8F:B7`

## Google Drive sync setup (once)

1. Open https://console.cloud.google.com, create a project (e.g. "Family Finance").
2. APIs & Services → Library → enable **Google Drive API**.
3. OAuth consent screen: External; add the shared Google account as a test user (or publish the app). Add scope `.../auth/drive.appdata`.
4. Credentials → Create OAuth client ID → **Android**: package `com.afinsunny.family_finance`, SHA-1 `E3:87:3D:3D:AF:90:48:BF:29:DC:9B:9A:A9:8C:ED:75:94:E0:8F:B7`.
5. Credentials → Create OAuth client ID → **Web application** (no URLs needed). Copy its client ID.
6. In the app on each phone: More → Sync between phones → paste the Web client ID → Sign in with Google (same account on both phones).

Each phone writes `device-<id>.json` into Drive's hidden app folder and merges the other phone's file record by record (newest edit wins), on open, on resume, 4 s after a change, every 30 s, and on Sync now.

## Features
Dashboard (income / spent / remaining cards, Jan–Dec bars, monthly donut), quick add, categories (merge, archive),
budgets with daily alert, recurring (incl. every 2 months), accounts (bank/card/cash, Me/Neethu/Joint), card cycles,
card EMIs and Pay bill, money lent with partial repayments, loans with amortisation and what-if EMI, assets and
investments with a 20-year estimate, planned events, 12-month cash flow, bill scanning (on-phone OCR, optional Claude
API key) with learned categories, reminders, backup/CSV export, import (incl. the old HTML planner), history cleanup,
app lock.

## Phases

1. Data model, local JSON, quick add, categories, budgets, recurring, dashboard, app lock
2. Accounts, income, credit cards, money lent, loans
3. Google Drive sync
4. Bill scanning
5. Assets, investments, projections, events, history cleanup, backup/import
