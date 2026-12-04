# MAIS Coop database schema

## Scope and source of truth

The backend uses Mongoose and MongoDB. The active database is selected by
`MONGO_URI`; the example configuration points to `mais_coop_app`. The model
definitions in `backend/src/modules/` describe the application schema. MongoDB
does not enforce those Mongoose rules for writes made outside this backend.

This document combines the model definitions with a read-only inventory of the
database selected by the local backend environment at the time of inspection.
The inventory reported collection names, document counts, index keys, and
sample field names/types only; it did not print or retain document values.
Counts and the collection inventory are environment-specific and can change.

## Observed collections

| Collection | Documents observed | Model / status |
| --- | ---: | --- |
| `users` | 16 | `User` |
| `accounts` | 10 | `Account` |
| `loans` | 8 | `Loan` |
| `loanproducts` | 6 | `LoanProduct` |
| `transactions` | 10 | `Transaction` |
| `repaymentschedules` | 0 | `RepaymentSchedule` |
| `appointments` | 2 | `Appointment` |
| `auditlogs` | 42 | `AuditLog` |
| `notifications` | 0 | `Notification` |
| `generalledgers` | Not present | `GeneralLedger` model exists; no collection was present in the inspected database |
| `messages` | 0 | No Mongoose model or backend route found; observed indexes: `conversation`, `sender`, and `{ conversation, createdAt }` |
| `conversations` | 0 | No Mongoose model or backend route found; observed indexes: unique `pairKey` and `{ participants.user, updatedAt }` |

Collection names follow Mongoose's default pluralization of model names. The
counts above are an observation, not guaranteed seed totals or a production
database audit.

## Common conventions

- Mongoose adds `_id`, `__v`, `createdAt`, and `updatedAt` to schemas that use
  timestamps. Dates are BSON dates; references are BSON ObjectIds.
- Monetary values use BSON `Decimal128`, except where an API explicitly
  serializes them as JSON numbers. Do not treat them as JavaScript floating
  point values when doing financial calculations.
- A field with a Mongoose `ref` is an application-level ObjectId reference,
  not a MongoDB foreign key. Referential integrity must be maintained by
  backend logic.
- `Mixed` fields are intentionally flexible and do not have a fixed nested
  schema.
- Optional fields and defaults below describe the Mongoose model. Older or
  externally written documents may omit them or contain different values.

## Collections and fields

### `users` — `User`

Source: [User.js](../../backend/src/modules/users/User.js)

| Field | Type | Required / default / notes |
| --- | --- | --- |
| `userId` | String | Required, unique, indexed |
| `memberId` | String | Optional; sparse unique index |
| `firstName`, `lastName` | String | Required, trimmed |
| `middleName` | String | Empty string |
| `email` | String | Required, unique, lowercased and trimmed |
| `phoneNumber` | String | Empty string |
| `passwordHash` | String | Required; excluded from normal query selection |
| `role` | String | Required; `member`, `loanOfficer`, `accountingOfficer`, `bookkeepingOfficer`, `cashier`, `headAdmin` |
| `profilePhoto`, `address`, `gender` | String | Empty string |
| `dateOfBirth`, `membershipDate`, `lastLoginAt` | Date | `null` |
| `membershipStatus` | String | `Active`, `Inactive`, `Suspended`; default `Inactive` |
| `employmentInformation` | Mixed | Empty object |
| `profileCompletionStatus` | String | `Incomplete` or `Complete`; default `Incomplete` |
| `accountStatus` | String | `Active`, `Inactive`, `Suspended`; default `Active` |

### `accounts` — `Account`

Source: [Account.js](../../backend/src/modules/users/Account.js)

| Field | Type | Required / default / notes |
| --- | --- | --- |
| `userId` | ObjectId → `User` | Required, unique, indexed |
| `memberId` | String | Required, unique, indexed |
| `shareCapital`, `savingsBalance`, `availableBalance`, `totalContributions` | Decimal128 | Required; default zero |
| `activeLoanBalance`, `outstandingLoanBalance`, `totalRepayments` | Decimal128 | Required; default zero |
| `accountStatus` | String | `Active`, `Inactive`, `Suspended`; default `Active` |
| `lastTransactionAt` | Date | `null` |

Balance fields are aggregate snapshots used by dashboard and capital responses;
they are not calculated automatically by MongoDB.

### `loans` — `Loan`

Source: [Loan.js](../../backend/src/modules/loans/Loan.js)

| Field | Type | Required / default / notes |
| --- | --- | --- |
| `loanId` | String | Required, unique, indexed |
| `userId` | ObjectId → `User` | Required, indexed |
| `memberId` | String | Required, indexed; duplicated for lookup/display |
| `loanProductId` | ObjectId → `LoanProduct` | Optional; defaults to `null` |
| `requestedAmount`, `approvedAmount`, `releasedAmount` | Decimal128 | Required; default zero |
| `interestRate` | Decimal128 | Optional |
| `interestAmount`, `penaltyAmount`, `remainingBalance`, `monthlyAmortization` | Decimal128 | Required; default zero |
| `loanTerm` | Number | 12 |
| `loanPurpose` | String | Empty string |
| `applicationDetails`, `supportingDocuments` | Mixed | Empty objects |
| `repaymentFrequency` | String | `Monthly` |
| `loanOfficerId`, `accountOfficerId`, `bookkeepingOfficerId`, `approvedBy`, `releasedBy` | ObjectId → `User` | Optional; `null` |
| `applicationDate` | Date | Current time |
| `approvalDate`, `releaseDate`, `nextDueDate` | Date | `null` |
| `repaymentRevision` | Number | Non-negative concurrency revision used to serialize M11 mutations; default `0` |
| `status` | String | `Draft`, `Submitted`, `Pending Review`, `Under Evaluation`, `Returned for Correction`, `Endorsed`, `For Verification`, `For Pre-Audit`, `For Final Approval`, `Approved`, `For Release`, `Active`, `Overdue`, `Paid`, `Declined`, `Cancelled`; default `Draft` |
| `returnReason`, `declineReason` | String | Empty string |

The schema does not declare `Returned` as a loan status. Status updates are
role-checked by the routes, but the backend does not enforce a complete
previous-status-to-next-status state machine.

### `loanproducts` — `LoanProduct`

Source: [LoanProduct.js](../../backend/src/modules/loans/LoanProduct.js)

| Field | Type | Required / default / notes |
| --- | --- | --- |
| `name` | String | Required, unique |
| `minimumAmount`, `maximumAmount`, `interestRate` | Decimal128 | Required |
| `maximumTermMonths` | Number | Required |
| `shareCapitalMultiplier` | Decimal128 | Default 3 |
| `eligibilityRequirements` | Array of String | Empty array |
| `status` | String | `Active` or `Inactive`; default `Active` |

Seeded product amounts, rates, requirements, and multipliers are development
fixtures, not confirmed cooperative policy.

### `repaymentschedules` — `RepaymentSchedule`

Source: [RepaymentSchedule.js](../../backend/src/modules/loans/RepaymentSchedule.js)

| Field | Type | Required / default / notes |
| --- | --- | --- |
| `loanId` | ObjectId → `Loan` | Required, indexed |
| `memberId` | String | Required, indexed |
| `dueDate` | Date | Required, indexed |
| `principalAmount`, `interestAmount`, `totalAmortization` | Decimal128 | Required |
| `paidAmount` | Decimal128 | Default zero |
| `remainingAmount` | Decimal128 | Required |
| `paymentStatus` | String | `Pending`, `Paid`, `Overdue`, `Partial`; default `Pending` |

There is a unique compound index on `{ loanId, dueDate }`. The inspected
database had no schedule documents, and the current loan release route does
not generate them.

### `transactions` — `Transaction`

Source: [Transaction.js](../../backend/src/modules/payments/Transaction.js)

| Field | Type | Required / default / notes |
| --- | --- | --- |
| `transactionId`, `referenceNumber` | String | Required, each unique and indexed |
| `userId` | ObjectId → `User` | Required, indexed |
| `memberId` | String | Required, indexed |
| `transactionType` | String | Required; examples in routes include `Loan Repayment`, `Share Capital Contribution`, `Savings Deposit`, `Savings Withdrawal` |
| `category`, `description` | String | Empty string |
| `amount` | Decimal128 | Required |
| `paymentMethod` | String | Required |
| `relatedLoanId` | ObjectId → `Loan` | Optional, `null` |
| `relatedAppointmentId` | ObjectId | Optional, `null` |
| `createdBy` | ObjectId → `User` | Required |
| `createdByRole` | String | Required |
| `verifiedBy`, `postedBy` | ObjectId → `User` | Optional, `null` |
| `status` | String | `Pending`, `For Verification`, `Posted`, `Returned`, `Cancelled`, `Reversed`; default `Pending` |
| `transactionDate` | Date | Current time |
| `postedAt` | Date | `null` |
| `repaymentPosting` | Embedded document | M11 posting ID, integer-cent allocations, and loan/account before/after snapshots; `null` until M11 posting |
| `repaymentReversal` | Embedded document | M11 reversal request/review status, reasons, actors, timestamps, and reversal reference |

Compound indexes support member/status/date and transaction-type/status
queries. A `Loan Repayment` is only applied to a loan when `relatedLoanId` is
present and valid. M11 persists allocation evidence on the original
transaction; it does not create a second repayment ledger. M11 multi-document
financial mutations require a MongoDB replica set and fail closed on standalone
deployments.

### `appointments` — `Appointment`

Source: [Appointment.js](../../backend/src/modules/appointments/Appointment.js)

| Field | Type | Required / default / notes |
| --- | --- | --- |
| `appointmentId` | String | Required, unique, indexed |
| `userId` | ObjectId → `User` | Required, indexed |
| `memberId` | String | Required, indexed |
| `loanOfficerId` | ObjectId → `User` | Optional, `null` |
| `appointmentDate` | Date | Required, indexed |
| `startTime`, `endTime` | String | Required |
| `appointmentType` | String | `Loan Consultation` |
| `eligibilityResult`, `eligibilitySnapshot` | Mixed | Required |
| `requestedLoanAmount` | Decimal128 | Default zero |
| `notes` | String | Empty string |
| `status` | String | `Pending`, `Confirmed`, `Under Evaluation`, `Completed`, `Cancelled`, `Rescheduled`; default `Pending` |

### `auditlogs` — `AuditLog`

Source: [AuditLog.js](../../backend/src/modules/audit/AuditLog.js)

| Field | Type | Required / default / notes |
| --- | --- | --- |
| `auditId` | String | Required, unique, indexed |
| `eventId` | String | Optional; sparse unique index for idempotent M10 audit projections |
| `userId` | ObjectId → `User` | Required, indexed |
| `employeeName`, `role`, `action`, `module` | String | Required |
| `affectedMemberId`, `relatedRecordId`, `reason`, `ipAddress` | String | Empty string |
| `previousValue`, `newValue` | Mixed | `null` |

Compound indexes support role/date and related-record/date history.

### `generalledgers` — `GeneralLedger`

Source: [GeneralLedger.js](../../backend/src/modules/accounting/GeneralLedger.js)

| Field | Type | Required / default / notes |
| --- | --- | --- |
| `journalId` | String | Required, unique, indexed |
| `transactionId` | ObjectId → `Transaction` | Required, indexed |
| `accountCode`, `accountName` | String | Required |
| `debitAmount`, `creditAmount` | Decimal128 | Required |
| `postingDate` | Date | Current time |
| `description` | String | Empty string |
| `preparedBy` | ObjectId → `User` | Required |
| `reconciledStatus` | String | `Pending`, `Reconciled`, `Discrepancy`; default `Pending` |

The model is M05's authoritative posted general ledger. A row is created by
the journal-posting workflow; M10 reads these rows and does not mutate them.
The collection may be absent until the first journal is posted.

### `notifications` — `Notification`

Source: [Notification.js](../../backend/src/modules/notifications/Notification.js)

| Field | Type | Required / default / notes |
| --- | --- | --- |
| `recipientId` | ObjectId → `User` | Required, indexed |
| `title`, `message`, `notificationType` | String | Required |
| `relatedRecordId` | String | Empty string |
| `isRead` | Boolean | `false`, indexed |

There is a compound index on `{ recipientId, isRead, createdAt }`. No
notification API route was found.

### M10 bank reconciliation collections

These are M10-owned evidence and workflow records, not a financial ledger.
They are declared by the models below; the earlier observed-collection
inventory predates M10 and does not assert that these collections already
exist in the inspected database.

| Collection / model | Purpose and important fields |
| --- | --- |
| `bankaccounts` — `BankAccount` | Registry identity, institution, masked number, PHP currency, unique `accountCode` mapping, active status, actor history, and audit outbox |
| `bankstatementperiods` — `BankStatementPeriod` | One account/period record; conditional `currentStatementId` is the accepted-statement visibility marker; pending import ID and fenced lease support recovery |
| `bankstatements` — `BankStatement` | Imported statement metadata, revision/supersession references, file and canonical fingerprints, integer-cent totals, staging/acceptance status, and audit outbox |
| `bankstatementlines` — `BankStatementLine` | Imported statement evidence with UTC transaction date, signed integer cents, external/reference/check identities, and duplicate-review group; rows are retained rather than deduplicated |
| `bankreconciliationcases` — `BankReconciliationCase` | Unique bank account/period pointer to the current revision, committed operation sequence, and lease fencing fields |
| `bankreconciliationruns` — `BankReconciliationRun` | Versioned draft/submission/review/finalization state, frozen statement reference, integer-cent totals, approvals, discrepancy explanation, digest, and lifecycle/audit history |
| `bankreconciliationoperations` — `BankReconciliationOperation` | Append-style one-to-one matches, unmatched classifications, duplicate acknowledgements, sequence/commit state, actor, idempotency key, and audit projection status |

On standalone MongoDB, import lines and operations are staged before a
conditional single-document commit marker makes them visible. Recovery uses
lease fencing and validates staged statement count, amounts, arithmetic, and
fingerprint before acceptance. Reconciliation approval is a conditional
single-document transition; interrupted `Submitting` or `Finalizing` states
are restored for explicit user action, never automatically approved. When
transactions are supported, the service uses them for critical multi-document
commit transitions.

## Declared model indexes

These are defined in the current Mongoose schemas (unique indexes may also be
declared inline on fields):

| Collection | Indexes |
| --- | --- |
| `users` | Unique `userId`, sparse unique `memberId`, unique `email` |
| `accounts` | Unique `userId`, unique `memberId` |
| `loans` | Unique `loanId`, `userId`, `memberId` |
| `loanproducts` | Unique `name` |
| `repaymentschedules` | `loanId`, `memberId`, `dueDate`, unique `{ loanId, dueDate }` |
| `transactions` | Unique `transactionId`, unique `referenceNumber`, `userId`, `memberId`, `{ memberId, status, transactionDate }`, `{ transactionType, status }` |
| `appointments` | Unique `appointmentId`, `userId`, `memberId`, `appointmentDate` |
| `auditlogs` | Unique `auditId`, sparse unique `eventId`, `userId`, `{ role, createdAt }`, `{ relatedRecordId, createdAt }` |
| `generalledgers` | Unique `journalId`, `transactionId` |
| `notifications` | `recipientId`, `isRead`, `{ recipientId, isRead, createdAt }` |
| `bankaccounts` | Unique `bankAccountId`, unique `accountCode`, `isActive` |
| `bankstatementperiods` | Unique `{ bankAccountId, period }`, `leaseExpiresAt` |
| `bankstatements` | Unique `{ bankAccountId, period, revision }`, unique `{ bankAccountId, idempotencyKey }`, `{ status, updatedAt }` |
| `bankstatementlines` | Unique `{ statementId, lineIndex }`, `{ statementId, fingerprint }`, `{ bankAccountId, externalTransactionId }` |
| `bankreconciliationcases` | Unique `{ bankAccountId, period }`, `leaseExpiresAt` |
| `bankreconciliationruns` | Unique `{ caseId, revision }`, `{ bankAccountId, period, status }` |
| `bankreconciliationoperations` | Unique `operationId`, unique `{ runId, sequence }` for pending/committed records, unique `{ runId, idempotencyKey }` |

The indexes observed on `messages` and `conversations` are not backed by
application schemas in this repository and are not treated as an approved
schema contract.

## Relationships

```text
User 1 ── 0..1 Account                 Account.userId
User 1 ── many Loans                   Loan.userId
LoanProduct 1 ── many Loans            Loan.loanProductId
Loan 1 ── many RepaymentSchedules     RepaymentSchedule.loanId
User 1 ── many Transactions            Transaction.userId
Loan 0..1 ── many Transactions         Transaction.relatedLoanId
User 1 ── many Appointments            Appointment.userId
User 0..1 ── many AuditLogs            AuditLog.userId
Transaction 1 ── many GeneralLedger rows GeneralLedger.transactionId
User 1 ── many Notifications            Notification.recipientId
BankAccount 1 ── many BankStatements    BankStatement.bankAccountId
BankStatement 1 ── many StatementLines  BankStatementLine.statementId
BankAccount 1 ── many ReconciliationCases BankReconciliationCase.bankAccountId
ReconciliationCase 1 ── many Runs       BankReconciliationRun.caseId
ReconciliationRun 1 ── many Operations  BankReconciliationOperation.runId
```

`memberId` is also copied onto accounts, loans, transactions, appointments,
repayment schedules, and audit records for lookup and display. These copies
can become inconsistent; there is no database-level relationship constraint.

## Known gaps and interpretation

- An application is a `Loan` with a submitted/review status. It does not by
  itself increase the account's outstanding balance.
- `Account` balances are snapshots. Loan release now updates the account, loan,
  disbursement transaction, repayment schedule, and audit record in one
  MongoDB transaction. M11 repayment posting and approved reversal update the
  transaction, loan, account, schedules, and audit record in one replica-set
  transaction.
- The temporary development release schedule uses 0% interest. Production
  interest and amortization policy still requires cooperative approval.
- The database has empty `messages` and `conversations` collections, but there
  are no corresponding application models or API workflows. Their stored
  schemas cannot be inferred from empty collections or indexes alone.
- This document describes the inspected environment, not a guarantee that
  another environment has the same collections, data, or indexes.
