# BirrMetrics

**Understand your Birr.**

BirrMetrics is an offline-first personal finance app for tracking expenses, planning a monthly budget, managing debts, and making sense of spending. It is designed around Ethiopian Birr (ETB), stores money as integer santim to avoid floating-point rounding errors, and provides practical insights without requiring a bank connection.

The repository contains a Flutter mobile app and a Go API. The mobile app keeps financial records locally; the API supports account authentication, email verification, password recovery, and synchronization.

## Features

- **Expense tracking:** record, categorize, edit, and review spending.
- **Monthly budgets:** set a monthly target and see how much remains, with clear progress and over-budget states.
- **Financial insights:** receive rule-based guidance about budget progress, spending patterns, categories, and debts.
- **Debt tracking:** keep track of money lent and borrowed, repayments, due dates, and reminders.
- **Offline-first storage:** work with locally stored financial data and synchronize when the API is available.
- **Account security:** email verification, password recovery, optional app lock, and secure local credential storage.
- **Personalized experience:** profile-aware dashboard, light and dark themes, and local reminders.

## Repository layout

```text
backend/
  cmd/api/                 API entry point
  internal/                API, authentication, email, sync, and database code
  internal/database/       PostgreSQL schema migrations
mobile/
  lib/core/                App infrastructure, storage, security, and theme
  lib/features/             Feature-oriented Flutter application
  test/                     Flutter tests
```

## Technology

| Component | Technologies |
| --- | --- |
| Mobile | Flutter, Dart, Riverpod, go_router, SQLite, Dio |
| API | Go, chi, pgx, PostgreSQL, JWT |
| Email | Gmail-compatible SMTP for verification and recovery codes |

## Getting started

### Requirements

- Flutter **3.22 or later** and Dart **3.4 or later**
- Go version specified in [`backend/go.mod`](backend/go.mod)
- PostgreSQL for the API
- Android Studio or Xcode for the mobile platform you want to run

### Run the mobile app

From the repository root:

```powershell
Copy-Item mobile\.env.example mobile\.env
Set-Location mobile
flutter pub get
flutter run
```

Set `API_BASE_URL` in `mobile/.env` to the API address reachable from the device. For Android emulators, the host machine is usually `10.0.2.2`; for a physical device, use the computer's LAN IP address. Keep `.env` files and real credentials out of version control.

### Run the API

Create a PostgreSQL database, then copy and configure the API environment file:

```powershell
Copy-Item backend\.env.example backend\.env
```

Set `DB_URL` to your PostgreSQL connection details and replace the example JWT and email-code secrets with unique random values. Apply the schema from the repository root; migrations are SQL files and are not run automatically by the API:

```powershell
psql $env:DB_URL -v ON_ERROR_STOP=1 -f backend\internal\database\migrations\001_init.up.sql
psql $env:DB_URL -v ON_ERROR_STOP=1 -f backend\internal\database\migrations\002_sync_identity.up.sql
psql $env:DB_URL -v ON_ERROR_STOP=1 -f backend\internal\database\migrations\003_email_auth.up.sql
psql $env:DB_URL -v ON_ERROR_STOP=1 -f backend\internal\database\migrations\004_case_insensitive_user_email.up.sql
```

From the `backend` directory:

```powershell
Set-Location backend
go mod download
go run ./cmd/api
```

The API listens on port `8080` by default. Configure `APP_PORT` to change it.

### Email verification and password recovery

For Render Free, use Mailjet's HTTPS Send API because Render blocks outbound SMTP on port 587 for Free web services. Create Mailjet API credentials, validate the sender address in Mailjet, and set `MAILJET_API_KEY`, `MAILJET_API_SECRET`, `EMAIL_FROM`, and `EMAIL_FROM_NAME` in the Render service's environment settings. The credentials are sent to Mailjet only over HTTPS. Set `EMAIL_CODE_SECRET` to a separate random value of at least 32 characters; do not reuse either JWT secret or commit these values. Mailjet's free plan currently lists 6,000 emails per month with a 200-per-day cap; check [Mailjet pricing](https://www.mailjet.com/pricing/) for current limits. SMTP remains available as a fallback for local development or hosts that permit SMTP egress. See [`backend/.env.example`](backend/.env.example) for all available settings.

## Development and tests

Run the mobile static checks and tests from `mobile`:

```powershell
flutter analyze
flutter test
```

Run the API test suite from `backend`:

```powershell
go test ./...
```

## Security

Never commit `.env` files, SMTP credentials, database passwords, or production secrets. The checked-in `.env.example` files contain placeholders only. Use separate, randomly generated secrets for access tokens, refresh tokens, and email verification codes.
