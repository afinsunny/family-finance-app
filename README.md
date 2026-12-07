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

The release signing key comes from two repository secrets: `KEYSTORE_BASE64`
(the .jks file, base64) and `KEYSTORE_PASSWORD`. The workflow writes them to
`android/app/release.jks` and `android/key.properties`, which git ignores. One
fixed key is needed so updates install over the old app without losing data,
and so Google sign-in (Phase 3) always sees the same SHA-1. Without the
secrets, builds fall back to a throwaway debug key.

## Phases

1. Data model, local JSON, quick add, categories, budgets, recurring, dashboard, app lock
2. Accounts, income, credit cards, money lent, loans
3. Google Drive sync
4. Bill scanning
5. Assets, investments, projections, events, history cleanup, backup/import
