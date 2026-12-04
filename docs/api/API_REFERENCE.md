# MAIS Coop backend API reference

## Overview

- Base URL for local development: `http://127.0.0.1:5000`
- JSON request/response bodies; protected routes use `Authorization: Bearer <JWT>`.
- Configure the port with `PORT`, and the MongoDB target with `MONGO_URI`.
- Normal login tokens use issuer `mais-coop`, audience `mais-coop-app`, and
  default to a 12-hour lifetime. Staging tokens use audience
  `mais-coop-staging` and default to two hours.
- The API returns JSON numbers for monetary values in several serialized
  endpoints, while MongoDB stores monetary schema values as Decimal128.

The route implementation is in
[`cooperative/routes.js`](../../backend/src/modules/cooperative/routes.js),
[`staging/routes.js`](../../backend/src/modules/staging/routes.js),
[`staging/memberRoutes.js`](../../backend/src/modules/staging/memberRoutes.js),
and [`auth/routes.js`](../../backend/src/modules/auth/routes.js).

## Authentication and access

| Route group | Authentication / access |
| --- | --- |
| `/api/auth/login`, `/api/auth/register` | Public |
| Normal `/api/cooperative/*` | Normal-app JWT; route roles are listed below |
| `/api/staging/accounts`, `/api/staging/access` | Staging must be enabled; account lookup is restricted to the configured email allowlist |
| Other `/api/staging/*` | Staging JWT plus current account/allowlist validation |
| `/api/staging/member/*` | Staging JWT for active, allowlisted member with active membership and financial account |

Normal tokens cannot be used as staging tokens, and staging tokens are rejected
by normal application authentication. Staging access is only enabled when
`NODE_ENV` is not `production`, `STAGING_ACCESS_ENABLED=true`, and
`STAGING_ACCOUNT_EMAILS` contains at least one address. The Flutter
`STAGING_UI_ENABLED` flag only controls visibility of the portal; it does not
authorize API access.

## Authentication routes

| Method and path | Access | Request / response |
| --- | --- | --- |
| `POST /api/auth/login` | Public | `{ email, password }`; returns `{ accessToken, user }` |
| `POST /api/auth/register` | Public | `{ fullName, email, password }`; creates an inactive membership profile and returns token/user |
| `GET /api/auth/me` | Normal JWT | Returns the signed-in user summary |
| `GET /api/auth/permissions` | Normal JWT | Returns the effective module permission snapshot for the authenticated role |

### Permissions contract

`GET /api/auth/permissions` (and `GET /api/staging/permissions` for staging
sessions) returns:

```json
{
  "role": "cashier",
  "scope": { "type": "single-branch" },
  "modules": {
    "03": { "view": true, "create": true, "edit": true, "verify": false }
  },
  "version": 1
}
```

The response always contains all fifteen module codes and every canonical
action (`view`, `create`, `edit`, `verify`, `approve`, `post`, `generate`,
`export`, `reconcile`, `administer`). Unknown roles, modules, and actions are
denied. IT Admin holds no financial module grants. Grants are derived only from
the authenticated JWT role; client-supplied roles or permission maps are
ignored.

The cooperative is currently modelled as a single-branch deployment. The
contract exposes `scope: { "type": "single-branch" }`; role grants plus record
ownership checks provide authorization scope. No branch schema exists.

The Flutter client caches this snapshot per authenticated user and role, uses it
to render module actions, and discards it on logout, role change, or an expired
session. When no valid snapshot is available the client may keep its local
view-only navigation hint but denies every protected write locally; the backend
remains authoritative either way.

## Cooperative routes

Unless noted, `:loanId` is the public loan identifier (`loanId` field), and
`:transactionId` is the public transaction identifier (`transactionId`
field). The API applies a maximum result size of 200 on several list routes.

| Method and path | Allowed roles | Behavior |
| --- | --- | --- |
| `GET /api/cooperative/dashboard` | Member and employee roles | Member gets own profile, account balances, recent transactions and loans; employees get aggregate dashboard counts/balances |
| `GET /api/cooperative/mdex/summary` | Accounting Officer, Head Admin (`09:view`) | Read-only executive summary composed from authoritative member, account, loan, billing, and posted GL sources |
| `GET /api/cooperative/m12/summary` | Accounting Officer, Head Admin (`12:view`) | Read-only summary of M05 Trial Balance totals |
| `GET /api/cooperative/m12/trial-balance` | Accounting Officer (`12:generate`) | Generates a scoped M05 Trial Balance with integer-cent detail |
| `GET /api/cooperative/m12/trial-balance/export` | Accounting Officer (`12:export`) | Exports the same generated Trial Balance result as escaped CSV |
| `GET /api/cooperative/m13/subsidiary-ledger/summary` | Bookkeeping Officer, Accounting Officer, Head Admin (`13:view`) | Read-only transaction activity, separate M05 GL controls, current workflow counts, and lineage coverage |
| `GET /api/cooperative/m13/subsidiary-ledger/entries` | Bookkeeping Officer, Accounting Officer, Head Admin (`13:view`) | Paged transaction activity with linked journal and distinct GL-line references |
| `GET /api/cooperative/m14/lpat/summary` | Accounting Officer, Head Admin (`14:view`) | Current portfolio snapshot using M06 LPAT definitions; does not provide historical balance snapshots |
| `GET /api/cooperative/m14/lpat/collections` | Accounting Officer (`14:generate`) | Inclusive UTC date-range activity from verifiably posted M11 repayments, with approved reversals separate |
| `GET /api/cooperative/m14/lpat/verification` | Accounting Officer (`14:verify`) | Read-only M11 posting and reversal evidence diagnostics |
| `GET /api/cooperative/m15/loan-monitor/loans` | Loan Officer, Head Admin (`15:view`) | Bounded current loan snapshots with integer-cent amounts and keyset pagination |
| `GET /api/cooperative/m15/loan-monitor/loans/:loanId/timeline` | Loan Officer, Head Admin (`15:view`) | Current loan state with persisted lifecycle, schedule, release, repayment, reversal, and follow-up evidence |
| `GET /api/cooperative/capital` | Loan officer, accounting officer, bookkeeping officer, cashier, head admin | Paged member/account balance summary; query supports `search`, `status`, `sort`, `order`, `page`, `limit` |
| `GET /api/cooperative/loan-products` | Member and employee roles | Active loan products |
| `GET /api/cooperative/loans` | Member and employee roles | Members see own loans; employees see queue/list |
| `PATCH /api/cooperative/loans/:loanId/status` | Loan officer, accounting officer, bookkeeping officer, head admin | Body `{ status, remarks? }`; applies role-permitted status and writes audit log |
| `POST /api/cooperative/loans/:loanId/release` | Accounting officer, cashier, head admin | Body `{ releasedAmount, nextDueDate? }`; atomically posts the release, account balance, repayment schedule, and audit record |
| `POST /api/cooperative/loans` | Member | Legacy basic application body `{ requestedAmount, loanTerm }`; creates a submitted loan without product/details |
| `GET /api/cooperative/member/applications` | Member | Returns `{ records }` for signed-in member |
| `POST /api/cooperative/member/applications` | Member | Product-backed application; see request below |
| `GET /api/cooperative/member/repayments` | Member | Returns persisted repayment schedules and repayment transactions for released loans |
| `POST /api/cooperative/member/repayments` | Member | Submits a repayment transaction in `Pending` status; does not post it |
| `GET /api/cooperative/m11/repayments` | Loan officer, cashier, accounting officer (`11:view`) | Lists repayment transactions; optional `status`, `relatedLoanId`, `limit` filters |
| `GET /api/cooperative/m11/loans/:loanId/schedule` | Loan officer, cashier, accounting officer (`11:view`) | Reads a loan and its persisted installments |
| `POST /api/cooperative/m11/repayments` | Loan officer (`11:create`) | Creates a pending linked repayment; requires `memberId`, `transactionType: "Loan Repayment"`, `amount`, `referenceNumber`, `paymentMethod`, `relatedLoanId`, and `idempotencyKey` |
| `POST /api/cooperative/m11/repayments/:transactionId/post` | Cashier (`11:post`) | Posts one pending repayment through the shared M11 service |
| `POST /api/cooperative/m11/repayments/:transactionId/reversal-request` | Cashier (`11:edit`) | Requests reversal of an M11-posted payment; requires an idempotency key and reason |
| `POST /api/cooperative/m11/repayments/:transactionId/reversal-review` | Accounting officer (`11:approve`) | Independently approves or rejects a reversal request; requires `action` and reason |
| `GET /api/cooperative/member/eligibility` | Member | Returns configured product requirements and current eligibility assessment; presently reports `Pending` |
| `GET /api/cooperative/transactions` | Bookkeeping officer, cashier, head admin, accounting officer | List; optional query filters: `status`, `memberId`, `type` |
| `POST /api/cooperative/transactions` | Cashier (`03/create`) | Creates pending `Share Capital Contribution`, `Savings Deposit`, or `Savings Withdrawal` transactions. Loan repayments are rejected and must use M11. |
| `POST /api/cooperative/transactions/:transactionId/post` | Bookkeeping officer, head admin | Posts supported non-repayment transactions. Loan repayments are rejected and must use M11. |
| `GET /api/cooperative/appointments` | Member, loan officer, head admin | Member sees own appointments; employee roles see list |
| `POST /api/cooperative/appointments` | Member | Creates appointment from date, start/end times, optional requested amount/notes; applies current screening formula |
| `GET /api/cooperative/employees` | Head admin | Returns employee user summaries |

### Staff transaction integrity

- `amount` must be a positive value with at most two decimal places.
- `paymentMethod` must be one of `Cash`, `Bank Transfer`, `Cooperative Check`,
  or `Payroll Deduction`.
- `transactionType` must be one of the supported non-repayment staff types for
  the generic transaction route. `Loan Repayment` uses M11; `Loan
  Disbursement` is system-generated by loan release and is rejected from client
  requests.
- `referenceNumber` must be unique across all transactions.
- `idempotencyKey` is optional and must be 8-128 characters from
  `A-Z a-z 0-9 _ -`. Staff keys are unique per creator via the partial index
  `(createdBy, idempotencyKey)`; member submissions keep the separate
  `(userId, idempotencyKey)` index.
- Replaying the same key with an identical payload returns the original
  transaction with `idempotentReplay: true`. Reusing a key with a different
  payload returns `409`.
- A savings withdrawal is rejected when the member account has insufficient
  savings. M11 separately validates the outstanding loan and pending repayment
  totals.
- Generic non-repayment posting remains atomic for its supported account
  changes. M11 repayment posting uses its own replica-set-only transaction.

### Product-backed application request

`POST /api/cooperative/member/applications` requires an active member with an
active financial account. The request fields used by the service are:

```json
{
  "loanProductId": "<MongoDB ObjectId>",
  "requestedAmount": 25000,
  "loanTerm": 12,
  "loanPurpose": "Home repair",
  "applicationDetails": {},
  "supportingDocuments": {}
}
```

`loanProductId`, positive amount, positive integer term, and purpose are
required. The amount must be inside the active product's configured range and
the term cannot exceed its configured maximum. The application is stored with
status `Submitted`; supporting-document values are data fields, not file
uploads.

### Member repayment request

`POST /api/cooperative/member/repayments` expects `{ loanId, amount,
paymentMethod, description? }`. The loan must belong to the member, be
`Active` or `Overdue`, have been released, and have enough outstanding balance.
The API creates a `Loan Repayment` transaction in `Pending` status and returns
its reference. Account and loan balances change only when an authorized M11
cashier posts the transaction.

`GET /api/cooperative/member/repayments` and its staging equivalent return
persisted schedule records with installment number/count, original released
amount, current loan balance, total scheduled repayment, installment amount,
paid amount, remaining installment amount, due date, and status. Installment
numbers are derived from the persisted due-date order; the API does not create
or modify schedules while reading them.

### M11 repayment posting and reversal

Both normal and staging M11 endpoints use the same repayment service. Staging
uses a separate authentication audience and allowlist checks, but it shares
the configured MongoDB collections; it is not a separate staging database.

Repayment amounts are validated and allocated in integer cents, FIFO by
installment due date. The sum of allocations must equal the transaction amount
exactly and cannot exceed remaining scheduled amounts. Before posting, the
service requires the loan remaining balance to equal the total remaining
installment amounts and validates the account's loan-balance projections.
Inconsistent existing records are rejected, not repaired.

`Loan.remainingBalance` is treated as the total payable balance (scheduled
principal plus interest), consistent with loan release; it is not interpreted
as principal-only. Only `Pending` repayments can be posted through M11.

The full payment reduces `Loan.remainingBalance`,
`Account.activeLoanBalance`, and `Account.outstandingLoanBalance`, and
increases `Account.totalRepayments`. Savings and share-capital balances do not
change; payment method records how the payment was received and does not
redirect it into another account. Installment allocations record aggregate
paid/remaining amounts; M11 does not invent a principal/interest split.
`nextDueDate` becomes the earliest installment with a remaining balance, and
becomes `null` when the loan is fully paid.

Posting is idempotent and stores allocation and before/after evidence on the
transaction. Reversal is full-only: a cashier requests it and a different
Accounting Officer approves or rejects it. Approval preserves the original
posted record and allocation evidence, changes its status to `Reversed`, and
restores snapshots only when no later repayment or conflicting loan, account,
or schedule change makes restoration unsafe.

M11 financial mutations require MongoDB replica-set transaction support.
Standalone MongoDB is detected before financial reads or writes and fails
closed with `503`; deployment must provide a replica set. Generic transaction
creation and posting, and voucher creation, reject loan repayments rather than
posting them through legacy workflows. Voucher posting remains unavailable
under the current permission matrix because no existing role has `03:post`;
M11 does not grant or change that authority.

### Loan status and release details

Status options are role-limited:

| Role | Statuses the route permits |
| --- | --- |
| Loan officer | `Under Evaluation`, `Returned for Correction`, `Endorsed` |
| Bookkeeping officer | `For Pre-Audit`, `Returned for Correction` |
| Accounting officer | `For Verification`, `Returned for Correction` |
| Head admin | `For Final Approval`, `Approved`, `Declined`, `Returned for Correction` |

This is not a strict transition graph: the handler checks the caller's role
and requested status, but does not validate the loan's previous status.
Release accepts only `Approved` or `For Release` loans with a valid approved
amount, installment count, and matching member account. It atomically posts a
`Loan Disbursement` transaction and creates one monthly schedule row per
persisted installment. During development, installments use the temporary
0%-interest policy: principal is divided equally to cents and the final
installment reconciles any rounding remainder. The first due date defaults to
one calendar month after release; `nextDueDate` may specify a valid later
date. Retrying a fully recorded release is idempotent.

## Staging routes

| Method and path | Access | Behavior |
| --- | --- | --- |
| `GET /api/staging/accounts` | Staging enabled | Paged allowlisted accounts; optional `search`, `role`, `status`, `page`, `limit` |
| `POST /api/staging/access` | Staging enabled | Body may identify an allowlisted account by `identifier`, `userId`, `memberId`, or `email`, or request a `role`; returns staging JWT and user |
| `GET /api/staging/dashboard` | Staging employee JWT | Employee dashboard aggregates; member role is denied |
| `GET /api/staging/mdex/summary` | Staging Accounting Officer, Head Admin (`09:view`) | Same read-only MDEX service as the normal endpoint; requires staging authentication and current allowlist validation |
| `GET /api/staging/m12/summary` | Staging Accounting Officer, Head Admin (`12:view`) | Same read-only M12 summary service; requires staging authentication and current allowlist validation |
| `GET /api/staging/m12/trial-balance` | Staging Accounting Officer (`12:generate`) | Same scoped Trial Balance generation service as the normal endpoint |
| `GET /api/staging/m12/trial-balance/export` | Staging Accounting Officer (`12:export`) | Same generated Trial Balance CSV service as the normal endpoint |
| `GET /api/staging/m13/subsidiary-ledger/summary` | Staging Bookkeeping Officer, Accounting Officer, Head Admin (`13:view`) | Same read-only M13 summary service with staging authentication |
| `GET /api/staging/m13/subsidiary-ledger/entries` | Staging Bookkeeping Officer, Accounting Officer, Head Admin (`13:view`) | Same paged lineage view with staging authentication |
| `GET /api/staging/m14/lpat/summary` | Staging Accounting Officer, Head Admin (`14:view`) | Same current M06-based portfolio summary with staging authentication |
| `GET /api/staging/m14/lpat/collections` | Staging Accounting Officer (`14:generate`) | Same UTC date-range repayment activity report with staging authentication |
| `GET /api/staging/m14/lpat/verification` | Staging Accounting Officer (`14:verify`) | Same read-only posting/reversal evidence diagnostics with staging authentication |
| `GET /api/staging/m15/loan-monitor/loans` | Staging Loan Officer, Head Admin (`15:view`) | Same bounded current loan snapshots with staging authentication |
| `GET /api/staging/m15/loan-monitor/loans/:loanId/timeline` | Staging Loan Officer, Head Admin (`15:view`) | Same persisted timeline evidence with staging authentication |
| `GET /api/staging/permissions` | Staging employee JWT | Effective module permission snapshot for the staging role; identical grants to the normal API, with staging token audience enforced separately |
| `GET /api/staging/loans` | Staging JWT | Members see own loans; employees see the loan queue |
| `PATCH /api/staging/loans/:loanId/status` | Staging employee JWT | Uses the same shared loan status service as the normal API, so transition rules and audit logging cannot drift |
| `POST /api/staging/loans/:loanId/release` | Staging cashier, accounting officer, head admin | Same atomic loan release, account update, disbursement transaction, schedule, and audit behavior as the normal API |
| `GET /api/staging/member/dashboard` | Staging member JWT | Member dashboard |
| `GET /api/staging/member/applications` | Staging member JWT | Member's applications |
| `POST /api/staging/member/applications` | Staging member JWT | Product-backed application submission |
| `GET /api/staging/member/repayments` | Staging member JWT | Member's schedules and repayment transactions |
| `POST /api/staging/member/repayments` | Staging member JWT | Creates pending repayment transaction |
| `GET /api/staging/m11/repayments` | Staging Loan Officer, Cashier, Accounting Officer (`11:view`) | Same M11 list service as the normal API |
| `GET /api/staging/m11/loans/:loanId/schedule` | Staging Loan Officer, Cashier, Accounting Officer (`11:view`) | Same M11 schedule inquiry service |
| `POST /api/staging/m11/repayments` | Staging Loan Officer (`11:create`) | Creates a pending repayment through the shared M11 service |
| `POST /api/staging/m11/repayments/:transactionId/post` | Staging Cashier (`11:post`) | Posts through the shared, replica-set-only M11 service |
| `POST /api/staging/m11/repayments/:transactionId/reversal-request` | Staging Cashier (`11:edit`) | Requests a reversal |
| `POST /api/staging/m11/repayments/:transactionId/reversal-review` | Staging Accounting Officer (`11:approve`) | Independently reviews a reversal |
| `GET /api/staging/member/loan-products` | Staging member JWT | Active loan products |
| `GET /api/staging/member/eligibility` | Staging member JWT | Member eligibility response |

The staging API still has no generic cashier transaction posting, appointment,
or general-ledger endpoints. M11's dedicated repayment endpoints are the only
staging staff transaction-posting workflow documented here. Do not infer
other workflows from the normal cooperative routes.

### MDEX executive summary

Both MDEX endpoints accept the same optional query:

- `period=YYYY-MM` selects a full UTC calendar month and cannot be combined
  with `startDate` or `endDate`.
- Alternatively, supply both `startDate=YYYY-MM-DD` and
  `endDate=YYYY-MM-DD`; these are inclusive UTC calendar dates.
- With no period or date bounds, the period defaults to the UTC month
  containing `asOf`.
- `asOf` is an independent ISO date/time instant, defaulting to request time.
  Portfolio/aging evaluation and GL position use it; it does not replace the
  billing/reporting period.

The response keeps contexts separate as `reportingContext.period`,
`reportingContext.asOf`, `memberAccounts.snapshotAsOf`,
`postedFinancials.positionAsOf`, `postedFinancials.performancePeriod`,
`billingAndCollections.period`, and `workloadCountsAsOf`.
`historicalSnapshotAvailable` is `false`: current account and loan balance
fields cannot reproduce historical balances. Posted GL position is reconstructed
from posted `GeneralLedger` records by `postingDate`, not from a stored snapshot.
Workload counts are current status snapshots, not historical period metrics.

MDEX reuses LPAT PAR and outstanding-balance output, LADC aging, and LBCM
expected billing and posted collection totals without recalculating them.
“Outstanding Loan Balance” is sourced from `Loan.remainingBalance`; it is not
labelled principal-only because the current loan model has no separate
principal-only balance field. Financial position is cumulative through the
requested GL `asOf`; income, expenses, and net surplus/deficit use posted GL
activity within the selected period. Period-based GL activity uses
`accountingPeriod`; explicit date-range activity uses `postingDate`.

The current VTX implementation stores voucher transactions in the shared
`Transaction` collection. Pending vouchers are restricted to records with an
explicit non-empty `voucherType` and status `Pending` or `For Verification`.
This excludes unrelated pending transactions and excludes `Returned`,
`Cancelled`, `Posted`, and `Reversed` records.

All MDEX money aggregation is performed in integer cents. Staging uses the
same configured MongoDB collections as normal APIs; staging access is separated
by token audience, allowlist, and environment gate, not by a separate database.

### M12 Data Consolidation & Aggregator GL

The read-only M12 endpoints reuse the M05 Trial Balance calculation over posted
`GeneralLedger` rows and current Chart of Accounts classifications. M12 does not
create a ledger, treat repayment or other `Transaction` records as GL activity,
or write reports, snapshots, journals, or entries.

Every endpoint requires exactly one explicit query scope:

- `period=YYYY-MM` reports period activity using M05's `accountingPeriod`
  filter. It is not a cumulative balance sheet.
- `asOf=YYYY-MM-DDTHH:mm:ss[.sss]Z` reconstructs a cumulative position through
  that instant using M05's `postingDate` filter.
- `startDate=YYYY-MM-DD&endDate=YYYY-MM-DD` reports activity by posting date,
  inclusive of both UTC calendar dates.

Amounts in M12 JSON and CSV are integer cents. The shared M05 calculation
applies account normal-balance signs and rejects aggregate totals outside the
safe integer range; existing M05 Trial Balance response shapes are unchanged.
CSV includes the configured currency and `amount_unit=integer_cents`, quotes
and escapes every field, and is generated from the same report result shape as
the JSON generation endpoint. Set `COOPERATIVE_BASE_CURRENCY=PHP` explicitly;
M12 returns `503` if the required base currency is absent or not PHP.

Historical `asOf` results are reconstructed from available posted GL rows and
are not persisted historical snapshots. Current account names are returned;
historic account-name snapshots are not available in the Trial Balance source.
Head Admin is view-only (`12:view`); only Accounting Officer has generate and
export access. Normal and staging endpoints use separate authentication
audiences and staging allowlist/environment checks, while reading the same
configured MongoDB collections.

### M13 Data Consolidation & Aggregator Subsidiary Ledger

M13 is a virtual, read-only view over existing `Transaction`, `JournalEntry`,
and M05 `GeneralLedger` records. It creates no ledger or financial records.
Transaction activity and M05 GL control totals are returned separately and are
never added together. GL totals are calculated by M05; M13 lineage exceptions
do not filter or change those totals.

The `entries` endpoint returns transactions once, with distinct GL lines linked
through `Transaction._id` → `JournalEntry.sourceTransactionId` →
`GeneralLedger.transactionId`. Multiple GL lines remain separate. Missing
references are identified as unavailable or as a specific inconsistent link;
absence alone is not treated as corruption. GL lines without transaction
references remain included in M05 control totals and are counted separately.

Only `Posted` transaction events contribute to posted transaction activity.
`Pending`, `For Verification`, `Returned`, and `Cancelled` are excluded from
activity totals and may appear in a separately timestamped current-status
snapshot. A fully approved M11 reversal is reported as a separate activity
event with its reference and review time; it does not erase the original event
or net against it. Requested or rejected reversals do not reverse the posted
event. M11 installment allocations are shown only as persisted installment
amounts; M13 does not infer a principal/interest split.

Every request requires exactly one scope:

- `period=YYYY-MM`: transaction events use UTC `postedAt` month boundaries;
  M05 GL activity uses `accountingPeriod`.
- `startDate=YYYY-MM-DD&endDate=YYYY-MM-DD`: transaction events use
  `postedAt` (or approved reversal `reviewedAt`) and M05 GL uses `postingDate`,
  both inclusive UTC calendar dates.
- `asOf=YYYY-MM-DDTHH:mm:ss[.sss]Z`: M05 returns its cumulative `postingDate`
  position. Transaction lifecycle totals are omitted because current
  transaction statuses do not provide a complete historical snapshot; the
  transaction entries endpoint accepts only `period` or date-range scopes.

Current workflow counts are snapshots at `generatedAt`, not historical
period counts. M13 money uses strict integer cents, checks aggregate overflow,
and requires `COOPERATIVE_BASE_CURRENCY=PHP`. Reads are live collection reads,
not a cross-collection snapshot. Normal and staging use separate authentication
and authorization paths but the same configured MongoDB collections. All
M13 endpoints require `13:view`; no endpoint uses the existing M13
`reconcile`, `verify`, or `approve` grants to perform writes.

### M14 Data Consolidation & Aggregator Loan Portfolio Analysis

M14 is read-only and reuses M06 LPAT calculations for current portfolio
definitions. `GET /m14/lpat/summary?scope=current` reports the current M06
portfolio summary and its generation time. Loan balances, statuses, and
repayment schedules are current projections; no historical portfolio snapshot
is available. A historical `asOf` portfolio request is rejected rather than
returning current balances under a historical label.
M06 reads the loan and schedule collections separately, so the current report
is also not a transactionally consistent cross-collection snapshot.

`GET /m14/lpat/collections?scope=dateRange&startDate=YYYY-MM-DD&endDate=YYYY-MM-DD`
uses inclusive UTC calendar dates. Original M11 repayment events are scoped by
`Transaction.postedAt`; approved reversal events use
`Transaction.repaymentReversal.reviewedAt`. Only verifiably posted M11
repayments contribute to gross collections. Approved reversals are separately
reported and never netted. Missing or inconsistent posting/reversal evidence is
excluded from totals and exposed as a data-quality exception. The verification
endpoint scans posted/reversed loan-repayment records with a cursor and reports
read-only evidence exceptions; it does not repair or approve records.

M14 uses strict integer-cent conversion and rejects invalid monetary values or
unsafe aggregates. M06's legacy conversion behavior is unchanged for existing
M06 and MDEX callers; only M14 invokes its isolated strict calculation mode.
M14 reuses M06's existing full loan/schedule reads rather than adding another
scan. Historical collection queries use the existing transaction type/status
index and cursor processing; no index or schema changes are introduced.
Normal and staging endpoints have separate authentication and authorization
paths but share the configured MongoDB collections.

### M15 Loan Monitor

M15 is a read-only monitoring service. `GET /m15/loan-monitor/loans` uses
`after` as a keyset cursor over `loanId`, `memberId` as an optional exact
filter, and `limit` from 1 to 100 (default 25). It returns current loan fields
and integer-cent amounts; it does not calculate portfolio-wide totals or
historical snapshots. Status filtering and global status counts are not
provided.

`GET /m15/loan-monitor/loans/:loanId/timeline` returns the current loan state
and paginated persisted evidence. `page` is a positive integer and `limit` is
1 to 100 (default 50). Optional `startDate` and `endDate` must be
`YYYY-MM-DD`; they filter events only and use inclusive UTC calendar-day
boundaries. Supplying `asOf` is rejected. Current status, balances, schedules,
and follow-ups are not reconstructed for historical dates.

Timeline events retain source provenance and timestamps. Normal
`Loan.stageHistory` and loan-linked audit records are correlated only when
their persisted status, actor, role, and remarks agree; missing or ambiguous
history is flagged. A release transaction and loan-linked release audit are
combined only when one-to-one evidence is present; otherwise each is surfaced
with a correlation warning. M11 repayments require consistent posted transaction and
`repaymentPosting` evidence. Original repayment and reversal events remain
separate, with original posting status distinct from the transaction's current
status; operational transactions are not M05 GL activity. `Paid` is the
available paid status, not a separate closure event; a closure date is only
reported in `currentLoan.closureEvidence.paidAt` when supported by a
qualifying, unreversed M11 posting.

Invalid money values and unsafe integer-cent totals fail explicitly. Timeline
reads are scoped to one loan and capped at 500 records per schedule,
transaction, and audit-log source; truncation is disclosed in
`historyCompleteness`, and `page.total` is null when a source is truncated.
Cross-collection reads are not transactionally
consistent. M07 LADC and M08 LBCM reports remain separate and authoritative
for their existing aging and billing/collection calculations; M15 does not
recompute those metrics. Normal and staging routes use separate
authentication, share the configured MongoDB collections, and require
`15:view`. Existing `15:edit` and `15:approve` grants are unchanged and unused
by M15; no M15 workflow mutation is exposed.

### M10 Bank Reconciliation & Transactions

The same suffixes are available under `/api/cooperative/bank-reconciliation`
and `/api/staging/bank-reconciliation`. Normal and staging endpoints use the
same services but retain separate JWT audiences and staging eligibility gates.
Staging uses the same configured MongoDB collections; it is not an isolated
staging database.

| Method and suffix | Permission / role | Behavior |
| --- | --- | --- |
| `GET /accounts` | `10:view` (Bookkeeping Officer, Accounting Officer) | Lists bank registry records and masked account numbers |
| `POST /accounts`, `PATCH /accounts/:accountId` | Accounting Officer plus `05:administer` | Creates or maintains the registry; GL mapping must be a unique active Asset/Debit account and cannot change once statement/reconciliation history exists |
| `POST /statements` | Bookkeeping Officer `10:reconcile` or Accounting Officer `10:approve` | Imports strict CSV evidence; Accounting Officer may supersede an accepted statement with a reason |
| `GET /statements` | `10:view` | Lists statement revisions with fingerprints, totals, status, and current/superseded identity; CSV content is not returned |
| `GET /reconciliations`, `GET /reconciliations/:runId` | `10:view` | Lists and reads current or historical revisions |
| `POST /reconciliations`, `POST /reconciliations/:runId/operations`, `POST /reconciliations/:runId/submit` | Bookkeeping Officer (`10:reconcile`; submit also requires `10:verify`) | Prepares the run, records one-to-one matching/classification operations, and submits for review |
| `POST /reconciliations/:runId/review`, `POST /reconciliations/:runId/reopen` | Accounting Officer (`10:approve`) | Independently approves, returns, rejects, or creates a new revision from a finalized/rejected run; self-approval is blocked |

Statement upload uses `Content-Type: text/csv`, raw UTF-8 bytes (maximum 10 MiB),
and an `Idempotency-Key` header. Query values are `bankAccountId`, `period`
(`YYYY-MM`), `openingBalance`, `closingBalance`, and `fileName`; corrections
also require `supersedesStatementId` and `correctionReason`. CSV headers must
be exactly the supported required columns plus optional `reference`,
`check_number`, and `external_transaction_id`. Dates are strict UTC
`YYYY-MM-DD`; statement opening balance plus credits minus debits must equal
closing balance. Duplicate-looking rows without a bank transaction ID are
preserved and require explicit duplicate-group acknowledgement.

All M10 currency values are integer cents and the service fails closed unless
`COOPERATIVE_BASE_CURRENCY=PHP` is configured. The reconciliation equation is
`adjusted bank balance = statement closing + deposits in transit - outstanding
checks`; this is compared to the M05 posted GL book balance through the period
cutoff. Matches require exact signed cents and use UTC calendar-day differences
of at most three days for suggestions; every match is selected explicitly and
one-to-one. Multiple candidates are returned as suggestions, never auto-picked.
An opening bank-to-book difference is not forced to zero: it requires an
explicit supported opening classification, evidence reference, and explanation.
Carried opening timing items can be resolved only by explicitly targeting the
carried operation and a current statement line with the exact opposite signed
amount, plus a resolution reason and evidence reference; resolution is retained
in the operation history.
Subsequent statement openings must equal the preceding accepted closing.
Statement corrections are limited to the latest reconciled period so that
later finalized history cannot be invalidated silently.

M10 reads only posted `GeneralLedger` records and never writes GL, account, or
transaction balances. Required financial adjustments must go through the M05
journal workflow. `Locked` accounting periods are read-only for M10 mutations;
`Closed` periods may be reconciled, subject to M05 posting controls. Historical
bank/GL snapshots cannot be reconstructed if the source records do not preserve
them; finalized run totals and fingerprints are retained, and live account and
loan records are not presented as historical values.

Standalone MongoDB uses staged statement and operation records with conditional
single-document commit markers. Incomplete statement staging remains hidden;
recovery commits only fully validated imports and restores interrupted workflow
states without approving them. When MongoDB supports transactions, critical
multi-document commit steps use them. The opt-in standalone integration test
requires `M10_TEST_MONGO_URI` to point to a standalone test server; it creates
and drops only a uniquely named test database.

## Status and error responses

The code uses HTTP `400` for invalid request values, `401` for missing/invalid
sessions, `403` for insufficient role or staging eligibility, `404` for
missing records, `409` for conflicting or invalid state (such as already
posted transactions), `422` for the appointment screening rejection, and
`503` for selected database/service failures. Error bodies generally have a
`message` property. Exact response fields vary by endpoint.

## Compatibility behavior

The app has a compatibility dispatcher for `GET /api/cooperative/dashboard`:
if the token payload is marked as a staging token, that one request is routed
to the staging dashboard middleware. The staging middleware still verifies
signature, issuer, audience, allowlist, and account eligibility. Other
cooperative routes continue to require normal application tokens.
