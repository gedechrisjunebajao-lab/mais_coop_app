# M4 General Ledger Transaction Explorer (GLTX 05) — Architecture Audit & Implementation Plan

## A. Existing Architecture Audit
- **Actual File Paths**:
  - Backend accounting model: `backend/src/modules/accounting/GeneralLedger.js`
  - Backend permissions: `backend/src/modules/auth/permissions.js`
  - Backend cooperative routes: `backend/src/modules/cooperative/routes.js`
  - Transaction model: `backend/src/modules/payments/Transaction.js`
  - Account model: `backend/src/modules/users/Account.js`
  - Flutter access control & permission snapshot: `lib/core/authorization/access_control.dart`, `permission_snapshot.dart`
- **Existing Models**: `GeneralLedger` (stores journal entry line items with journalId, transactionId, accountCode, accountName, debitAmount, creditAmount, postingDate, description, preparedBy, reconciledStatus), `Transaction`, `Account`, `Loan`, `User`, `AuditLog`.
- **Existing Services**: M3 atomic session transactions (`loanReleaseService.js`, voucher posting in `routes.js`), audit logging (`AuditLog.create`), permission verification (`authorizeModule`).
- **Reusable Components**: Mongoose Decimal128 handling, strict cents validation (`toCentsStrict`), audit logging middleware, MongoDB session transactions, Flutter module workspace rendering (`ModuleCatalogueTile`, `ModuleUi`).
- **Missing Functionality**: Chart of Accounts collection & management API, structured Journal Entry header + lines model (GeneralLedger currently stores flat lines but lacks entry header state machine), Trial Balance calculation service, General Ledger running balance calculation service, and Flutter M4 module screens.
- **Duplicate/Conflicting Implementations**: None.

## B. M4 Functional Design
- **Exact Scope**: Module 05 GLTX (General Ledger Transaction Explorer). Supports Chart of Accounts reference, Journal Entry preparation (Debit/Credit lines), Bookkeeper verification (`05:verify`), Accounting Officer approval & posting (`05:approve`, `05:post`), General Ledger inquiry, and Trial Balance generation.
- **Journal Lifecycle**: Draft (`05:create`) → For Verification (`05:verify`) → Verified → For Approval → Approved (`05:approve`) → Posted (`05:post`). Returned or corrected via reversal/adjustment entries.
- **Chart of Accounts Workflow**: Read-only or controlled management of cooperative accounts categorized by Assets, Liabilities, Equity, Income, and Expenses.
- **General Ledger Inquiry**: Read-only ledger view per account code and period with running balance calculations.
- **Trial Balance**: Aggregated debit and credit totals across all accounts to verify balancing (Total Debits = Total Credits).
- **Source Transaction Linkage**: Links journal entries to authoritative source records (VTX vouchers, loan releases/repayments) without duplicating financial balances.

## C. Database Plan
- **Existing Collection Reuse**: Reuse `transactions`, `accounts`, `auditlogs`, and extend `generalledgers` (or introduce structured JournalEntry collection referencing GeneralLedger lines).
- **Proposed New/Extended Models**:
  - `ChartOfAccount`: `accountCode` (String, unique, index), `accountName` (String), `accountType` (String: Asset, Liability, Equity, Income, Expense), `normalBalance` (String: Debit, Credit), `isActive` (Boolean).
  - `JournalEntry`: `journalNumber` (String, unique, index), `journalDate` (Date), `accountingPeriod` (String), `description` (String), `sourceTransactionId` (ObjectId, ref: Transaction), `status` (Enum: Draft, For Verification, Verified, Approved, Posted, Reversed), `lines` (Array of embedded or referenced lines with accountCode, debitAmount, creditAmount), `preparedBy`, `verifiedBy`, `approvedBy`, `postedBy`, `stageHistory`.
- **Validation & Historical Protection**: Strict cents verification ensuring sum of debits equals sum of debits/credits. Immutable posted entries.

## D. Backend Plan
- **Exact Files to Modify/Create**:
  - `backend/src/modules/accounting/ChartOfAccount.js` [NEW]
  - `backend/src/modules/accounting/JournalEntry.js` [NEW]
  - `backend/src/modules/accounting/accountingService.js` [NEW]
  - `backend/src/modules/accounting/routes.js` [NEW or mounted in cooperative/routes.js]
- **Proposed APIs**:
  - `GET /api/cooperative/accounting/accounts`: Chart of accounts listing.
  - `GET /api/cooperative/accounting/journals`: Journal entries list.
  - `POST /api/cooperative/accounting/journals`: Create journal entry (`05:create`).
  - `PATCH /api/cooperative/accounting/journals/:id/verify`: Bookkeeper verify (`05:verify`).
  - `PATCH /api/cooperative/accounting/journals/:id/post`: Accounting post (`05:post`).
  - `GET /api/cooperative/accounting/ledger`: General Ledger inquiry.
  - `GET /api/cooperative/accounting/trial-balance`: Trial balance report.

## E. RBAC Matrix (Module 05)
| Role | view | create | edit | verify | approve | post | generate | export | reconcile | administer |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Bookkeeper | Yes | Yes | Yes | Yes | No | No | No | No | No | No |
| Accounting Officer | Yes | No | No | No | Yes | Yes | Yes | Yes | Yes | Yes |
| Head Admin | Yes | No | No | No | Yes | No | Yes | Yes | Yes | No |
| Cashier | No | No | No | No | No | No | No | No | No | No |
| Loan Officer | Yes | No | No | No | No | No | No | No | No | No |
| Member | No | No | No | No | No | No | No | No | No | No |
| IT Admin | No | No | No | No | No | No | No | No | No | No |

## F. Flutter Plan
- **Screens**:
  - GLTX Overview & KPI Dashboard
  - Chart of Accounts Browser
  - Journal Entry List & Detail
  - Journal Preparation Form (Debit/Credit lines with live balance check)
  - Verification & Posting Action Bar
  - General Ledger Inquiry
  - Trial Balance Report
- **Design & UX**: Follow MAIS Coop design system (#76C457, #2A7C13, Outfit / Open Sans), permission-aware controls, loading skeletons, empty states, and validation confirmation dialogs.

## G. Financial Integrity Plan
- **Debit-Credit Balancing**: Backend validation rejects any journal entry where total debits ≠ total credits.
- **Account Reference Integrity**: Every line must reference an active account in the Chart of Accounts.
- **Atomicity**: Posting uses MongoDB multi-document session transactions with rollback on failure.
- **Idempotency**: Unique journal numbers and idempotency keys prevent duplicate postings.
- **Immutable Records**: Posted journal entries cannot be edited; corrections require reversal/adjustment entries.

## H. Test Plan
- Unit tests for double-entry balancing validation (reject unbalanced debits/credits).
- Integration tests for journal workflow (Draft → Verify → Post).
- Role permission tests (Bookkeeper cannot post, Accounting cannot bypass verification, IT Admin zero grants).
- Trial Balance and Ledger calculation accuracy tests.
- Regression tests for M1–M3 workflows.

## I. Implementation Sequence
1. **Stage 1**: Chart of Accounts model and listing API.
2. **Stage 2**: Journal Entry schema, validation, and preparation workflow.
3. **Stage 3**: Verification and posting service with MongoDB session transactions.
4. **Stage 4**: General Ledger Inquiry and Trial Balance calculation endpoints.
5. **Stage 5**: Flutter M4 UI screens and module wiring (Module 05 GLTX).
6. **Stage 6**: Full test suite execution and verification report.

## J. Open Policy Questions
1. Should Chart of Accounts maintenance be restricted to Accounting Officers / Head Admins only?
2. Should automatic journal generation from VTX posted vouchers be enabled in M4 or kept as manual journal preparation first?
