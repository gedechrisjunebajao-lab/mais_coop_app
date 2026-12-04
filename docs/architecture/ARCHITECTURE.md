# MAIS Coop application architecture

## Scope

This describes the implementation currently present in this repository. It
is not a target-state architecture specification. The repository root contains
the Flutter app under `lib/`, backend under `backend/`, and documentation under
`docs/`.

## Components

```text
Flutter client (lib/)
  ├─ app/router.dart: role routes and protected workspace navigation
  ├─ app/dependency_injection.dart: GetIt repository registrations
  ├─ features/*: auth, member, loan officer, and employee workspaces
  └─ core/network: API base URL and JWT/session helpers
          │ HTTPS/JSON + Bearer JWT
          ▼
Express API (backend/src/)
  ├─ app.js / server.js: middleware, route mounting, startup
  ├─ modules/auth: registration, login, normal JWT verification, permissions
  ├─ modules/cooperative: member, loan, transaction, account/dashboard and MDEX routes
  ├─ modules/loans: Loan model and shared loan status service
  ├─ modules/payments: Transaction model, validation, payment methods
  ├─ modules/reports: shared read-only MDEX summary service
  ├─ modules/staging: allowlisted staging access and staging endpoints
  └─ Mongoose domain models and memberDataService
          │ MONGO_URI
          ▼
MongoDB
  ├─ users, accounts, loans, loanproducts, transactions
  ├─ repaymentschedules, appointments, auditlogs, notifications
  └─ possible legacy collections: messages, conversations
```

## Flutter client

`main.dart` initializes dependency injection before starting the Material app.
GoRouter directs users to role workspaces. Repositories adapt API responses to
feature/domain models. `ApiConfig` reads `API_BASE_URL`, otherwise using
`10.0.2.2:5000` for Android emulators and `127.0.0.1:5000` for other local
targets.

Member and loan-officer repositories select normal versus staging endpoints
using the JWT claims, with local session state as an additional hint. Other
employee workspaces currently share dashboard loading through the cooperative
dashboard API. API integration is not complete across every employee screen;
some workflow tables/actions remain local or use presentation-layer data.
Verify each screen's repository before treating it as persisted business
data.

## Backend and authentication

The Express application mounts:

- `/api/auth` for normal login, registration, current-user lookup, and effective
  permissions.
- `/api/cooperative` for normal authenticated application APIs.
- `/api/staging` for staging portal and employee endpoints, including its own
  permissions endpoint.
- `/api/staging/member` for staging member endpoints.

Normal login verifies a password hash from `users` and issues an app-audience
JWT. Route middleware verifies the token and checks its role. Member APIs
resolve the account from the token subject, then require active member and
account records.

### Authorization and permission snapshot

`backend/src/modules/auth/permissions.js` is the canonical authorization table
for the fifteen modules and ten canonical actions. It authorizes protected
routes through `authorizeModule(moduleCode, action)` using only the JWT role;
unknown roles, modules, and actions fail closed, and client-supplied permission
maps are ignored. The cooperative is modelled as a single branch, and the
permissions response declares `scope.type = "single-branch"`.

`GET /api/auth/permissions` and `GET /api/staging/permissions` return the same
grants for the same role but remain behind their separate token audiences. The
Flutter client stores the snapshot in the auth session, keyed by user and role,
and uses it through `AccessControl.fromSnapshot`. The local role matrix is only
a view-navigation fallback: without a valid snapshot, protected writes are
denied locally. The backend remains authoritative in every case.

### Shared financial services

- `backend/src/modules/loans/loanStatusService.js` is the single loan status
  transition and audit path used by both the normal and staging routes.
- `backend/src/modules/payments/transactionValidation.js` validates staff
  transaction types, amounts, payment methods, loan linkage, and idempotent
  replay.
- `backend/src/modules/payments/paymentMethods.js` is the shared payment-method
  allowlist for member and staff flows.
- `backend/src/modules/accounting/accountingService.js` writes GeneralLedger
  rows when journals are posted and computes the trial balance. MDEX uses its
  same account-type and normal-balance rules for posted GL position and period
  activity.
- `backend/src/modules/reports/mdexService.js` composes authoritative member,
  account, LPAT, LADC, LBCM, and posted GL sources for both normal and staging
  MDEX routes.
- `backend/src/modules/reports/dcaLpatService.js` adds read-only M14 current
  portfolio, dated M11 collection activity, and source-verification reports.
  It delegates current portfolio definitions to M06 LPAT and never persists
  financial data.
- `backend/scripts/m1_data_audit.js` is a read-only audit for duplicate
  idempotency keys, unsupported transaction types, missing loan links, and
  unknown roles. It never mutates records.

Staging is a separate, allowlisted test-access path. Backend access requires
non-production mode, `STAGING_ACCESS_ENABLED=true`, and a configured
`STAGING_ACCOUNT_EMAILS` allowlist. The backend revalidates the staging
account and role. Staging and normal API routes use the same configured
MongoDB collections; the staging boundary is authentication and access control,
not a separate dataset. The Flutter compile-time `STAGING_UI_ENABLED` flag only
controls whether the portal appears in the UI.

The legacy `GET /api/cooperative/dashboard` dispatcher decodes only enough
token payload to recognize a staging token and route it to the staging
dashboard. The staging handler still verifies that token before returning
data; normal tokens continue to the cooperative authentication middleware.

## Persistence and data flow

- Mongoose connects to the database selected by `MONGO_URI`; the example
  configuration uses `mais_coop_app`.
- `User` is the identity record. `Account` contains member financial balance
  snapshots. `Loan`, `Transaction`, and `RepaymentSchedule` represent loan
  applications, financial activity, and installments.
- Foreign relationships are ObjectId references in application code, not
  enforced MongoDB foreign keys. `memberId` is duplicated across records.
- Financial values are stored as Decimal128 and often serialized as JSON
  numbers by API handlers.
- Dashboard balance totals are calculated from `Account` snapshots. A loan
  application does not increase outstanding balances; release does. Posted
  loan repayment reduces them.
- `AuditLog` captures selected status and transaction operations. It is not a
  complete event-sourcing log.

See [DATABASE_SCHEMA.md](../database/DATABASE_SCHEMA.md) for collection
fields, indexes, observed collections, and relationship details.

## Supported vertical slice

The most connected slice is Member loan application → employee loan queue →
role-permitted status update → normal API loan release → member repayment
submission → bookkeeping posting. Staging supports member application,
repayment submission, employee dashboard, loan queue, status updates, and loan
release, but not general transaction posting.

The slice is not yet a complete production accounting workflow:

- Loan release currently uses a temporary development repayment policy of 0%
  interest; cooperative production interest and amortization rules still need
  confirmation.
- Repayment posting is not atomic across related documents.
- Current `Account` and `Loan` balance fields are not historical snapshots;
  MDEX discloses this when a caller requests an earlier `asOf`.
- `messages` and `conversations` were observed as empty collections with no
  application model/API support.
- Notifications have a model but no API route was found.
- Not all employee workspace actions are persisted through backend routes.

See [WORKFLOW.md](./WORKFLOW.md) for step-by-step behavior and lifecycle gaps,
and [API_REFERENCE.md](../api/API_REFERENCE.md) for route access and behavior.

## Configuration and local operation

- `backend/.env` supplies `MONGO_URI`, JWT configuration, and staging
  settings; it must not be committed.
- `API_BASE_URL` configures the Flutter API origin at build/run time.
- `npm start` starts the API after connecting to MongoDB.
- `npm run seed` changes development fixture records; read
  [DATABASE_SEED_GUIDE.md](../database/DATABASE_SEED_GUIDE.md) before use.
- `npm test` runs backend tests and does not seed the database.

## Documentation boundaries

The `DESIGN.md` file describes visual design and explicitly does not define
business logic, API contracts, authentication, payment processing, or data
persistence. Use this architecture guide, the API reference, database schema,
and workflow guide for those implementation details.
