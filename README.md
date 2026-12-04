# MAIS COOP System

Comprehensive Cooperative Management System comprising mobile app, backend API services, documentation, and web migration resources.

## Project Structure

```text
MAIS_COOP/
│
├── mobile/
│   └── mais_coop_app/
│       ├── lib/
│       │   ├── main.dart
│       │   ├── app/
│       │   │   ├── app.dart
│       │   │   ├── router.dart
│       │   │   └── dependency_injection.dart
│       │   │
│       │   ├── core/
│       │   │   ├── constants/
│       │   │   ├── errors/
│       │   │   ├── network/
│       │   │   ├── storage/
│       │   │   ├── theme/
│       │   │   └── utils/
│       │   │
│       │   ├── shared/
│       │   │   ├── widgets/
│       │   │   └── models/
│       │   │
│       │   └── features/
│       │       ├── auth/
│       │       ├── member/
│       │       ├── employee/
│       │       ├── loan_officer/
│       │       ├── accounting_officer/
│       │       ├── bookkeeping_officer/
│       │       ├── cashier/
│       │       └── head_admin/
│       │
│       ├── assets/
│       └── test/
│
├── backend/
│   ├── src/
│   │   ├── server.js
│   │   ├── app.js
│   │   ├── config/
│   │   ├── middleware/
│   │   ├── modules/
│   │   │   ├── auth/
│   │   │   ├── users/
│   │   │   ├── members/
│   │   │   ├── loans/
│   │   │   ├── payments/
│   │   │   ├── savings/
│   │   │   ├── accounting/
│   │   │   ├── bookkeeping/
│   │   │   ├── cashier/
│   │   │   ├── notifications/
│   │   │   └── reports/
│   │   └── shared/
│   ├── tests/
│   ├── .env.example
│   └── package.json
│
├── docs/
│   ├── architecture/
│   ├── api/
│   ├── database/
│   └── debugging/
│
├── migration/
│   └── reference_web_prototype/
│
├── .gitignore
└── README.md
```

## Modules Overview

### 1. Mobile App (`mobile/mais_coop_app`)
Built with Flutter, modularized by features:
- **`app/`**: App initialization, routing, and dependency injection setup.
- **`core/`**: Core utilities, app themes, network config, local storage, error handling, and constants.
- **`shared/`**: Shared widgets and models reused across feature screens.
- **`features/`**:
  - `auth`: Login, registration, role identification, and session control.
  - `member`: Member profile, savings overview, and self-service options.
  - `employee`: General employee functions and tasks.
  - `loan_officer`: Loan evaluation, application workflows, and approvals.
  - `accounting_officer`: Financial accounting, reports, and journal vouchers.
  - `bookkeeping_officer`: General ledger maintenance and transaction logs.
  - `cashier`: Cash receipts, payment posting, and counter operations.
  - `head_admin`: System settings, user role assignment, and audit logs.

### 2. Backend Services (`backend/`)
Node.js REST API structured around domain-driven modules:
- `auth`: User authentication & JWT management.
- `users`: User profile & credential administration.
- `members`: Cooperative member records.
- `loans`: Loan creation, calculation, and status tracking.
- `payments`: Payment processing and history.
- `savings`: Member savings balance and transactions.
- `accounting`: General ledger & financial reports.
- `bookkeeping`: Entry management & audit trails.
- `cashier`: Counter cash flow & receipt generation.
- `notifications`: Push/SMS/Email notifications.
- `reports`: PDF & Excel reporting engines.

### 3. Documentation (`docs/`)
- `architecture/`: High-level system design, sequence, and component diagrams.
- `api/`: OpenAPI / Swagger specs and endpoint documentation.
- `database/`: Schema designs, migrations, and ERDs.
- `debugging/`: Troubleshooting notes, logs, and resolution guides.

### 4. Migration (`migration/`)
- `reference_web_prototype/`: Prototype files and legacy migration references for transitioning existing web software into the mobile and unified backend architecture.

## Data and API documentation

- [Database schema and observed collection inventory](docs/database/DATABASE_SCHEMA.md)
- [Development database seed guide and safety limitations](docs/database/DATABASE_SEED_GUIDE.md)
- [Backend API reference](docs/api/API_REFERENCE.md)
- [Application architecture and data flow](docs/architecture/ARCHITECTURE.md)
- [Loan application and repayment lifecycle](docs/architecture/WORKFLOW.md)

## Sign-in and database connection

Members can create an account from the login screen. Registration creates an active app login with an incomplete, inactive membership profile; cooperative membership and financial records still require the normal approval process. Staff accounts are provisioned by an administrator. Sign in with the email and password for an active account. The backend verifies credentials against MongoDB and returns a JWT used by protected app APIs. Start MongoDB, then run `npm start` from the `backend` folder; seed development accounts with `npm run seed` if needed.

The default API address is `http://10.0.2.2:5000` on Android emulators and `http://127.0.0.1:5000` on desktop. For a physical device, run with `--dart-define=API_BASE_URL=http://<computer-LAN-IP>:5000`.

## Staging Portal Access

The Easy Access Portal is a Flutter app route, not a backend webpage. Open it at `/portal-access` on the Flutter app's URL. Do not browse to `http://localhost:5000/portal-access`; port 5000 serves the API.

### Local web setup

1. Start MongoDB.
2. In `backend/.env`, configure `NODE_ENV=development`, `STAGING_ACCESS_ENABLED=true`, and `STAGING_ACCOUNT_EMAILS` as a comma-separated allowlist of designated test-account email addresses. Leave `STAGING_ACCESS_ENABLED=false` or unset it to disable staging. Never enable staging in production.
3. Open **Terminal 1** at the project root and start the backend:

   ```powershell
   Set-Location C:\Users\Xenn\StudioProjects\mais_coop_app\backend
   npm start
   ```

   Keep this terminal open. If port 5000 is already in use by an older backend, stop that backend process first and restart it so it loads the current `backend/.env`.
4. Open **Terminal 2** at the project root and start Flutter Web with the explicit UI flag and API URL:

   ```powershell
   Set-Location C:\Users\Xenn\StudioProjects\mais_coop_app
   flutter run -d web-server --web-hostname 127.0.0.1 --web-port 5200 --dart-define=STAGING_UI_ENABLED=true --dart-define=API_BASE_URL=http://127.0.0.1:5000
   ```

   Keep this terminal open too. When Flutter reports that the app is being served, open **http://127.0.0.1:5200/portal-access** in your browser. If you change the web-server port, use that port in the URL instead.

The portal's six role buttons request workspace access from `POST /api/staging/access`. The backend selects an active, allowlisted account for that role and verifies account and member status before issuing a short-lived staging token. The portal does not use arbitrary registered accounts. A portal button can fail if no eligible allowlisted test account exists for its role.

Logging out clears the session and returns a portal-launched staging session to `/portal-access`. A normal sign-in session returns to `/login`.

`STAGING_UI_ENABLED=true` is a Flutter compile-time setting; pass it with `--dart-define` each time you launch the app. It only controls UI visibility. The backend independently requires non-production mode, `STAGING_ACCESS_ENABLED=true`, and a non-empty `STAGING_ACCOUNT_EMAILS` allowlist. Release builds hide the portal.

Do not store development passwords or private credentials in this README. Use locally provisioned accounts and secure environment configuration. Run `npm run seed` from `backend` only when development test accounts need provisioning; the seed command modifies database test records.

## Member Workspace Data

The Member workspace no longer presents preset financial values or shared application/repayment demo records. It reads the signed-in member's dashboard, applications, repayments, and active products from the backend. Staging sessions use the `/api/staging/member` routes; normal sessions use member-only `/api/cooperative/member` routes and the existing cooperative dashboard/product routes. Both resolve the member from the verified authentication token rather than a client-supplied member ID.

The dashboard refreshes its account snapshot when opened or reselected, and the Repayment tab reloads persisted applications and schedule/payment records whenever opened or manually refreshed. Schedule details are read from the backend; the Flutter UI does not create installment records.

The member staging API revalidates the staging token, current allowlist membership, user and membership status, and active financial account on each request. It is unavailable unless staging is explicitly enabled outside production. Application submissions use the selected active product's configured amount and maximum-term limits and start in the existing `Submitted` status. Members can submit a repayment, which creates a pending transaction; an authorized bookkeeping user must post it before account and loan balances change. This is not a payment-gateway integration.

The current backend appointment screening formula and configured product requirement strings do not define one consistent authoritative eligibility policy. Until cooperative policy is confirmed, the assessment intentionally returns **Pending** and does not create an application or label the member eligible. Run the backend tests with `npm test` from `backend`; no test data is seeded by that command.

## Staff Module Workspace

Staff workspaces expose a shared module catalogue at `/modules` and a module workspace at `/modules/:segment`. The catalogue lists all fifteen legacy cooperative modules and supports lookup by numeric code (`03` or `3`), acronym (`VTX`), module name, or domain. Entry points exist in the Loan Officer, Cashier, Accounting, and Bookkeeping **More** tabs and the Head Admin Administration tab. IT Admin keeps its separate system-administration workspace and receives no financial module grants.

Visible modules and action labels come from `lib/core/authorization/access_control.dart`, which mirrors the existing backend role matrix for navigation. The backend remains the authority for every request: a signed-in role that is not granted a module is redirected away from its route, and the API still enforces its own authorization. Members and employees keep their existing workspaces and cannot open the staff catalogue.

Module screens read only from existing authoritative endpoints:

- Member capital and directory views use `/api/cooperative/capital` plus the cooperative dashboard summary.
- The voucher transaction explorer uses `/api/cooperative/transactions`.
- Loan portfolio, aging, billing, schedule, and monitoring views use `/api/cooperative/loans` or `/api/staging/loans`.
- The existing Flutter management overview continues to use
  `/api/cooperative/dashboard` or `/api/staging/dashboard`; the backend-only
  MDEX summary is exposed at `/api/cooperative/mdex/summary` and
  `/api/staging/mdex/summary`.

COCIX (04), GLTX (05), Bank Reconciliation (10), and the three consolidation modules (12–14) have no mobile API yet. Their screens show an explicit **Service not yet available** state with the planned capabilities and never display sample balances, placeholder records, or locally calculated financial values. No client-side financial arithmetic is used beyond formatting server-returned amounts.

Run the module tests with `flutter test test/module_workspace_test.dart`.
