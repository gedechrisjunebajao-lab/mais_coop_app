# Revised M4 General Ledger Transaction Explorer (GLTX 05) Implementation Plan

## 1. Overview & Approved Scope
Implement Module 05 GLTX (General Ledger Transaction Explorer) incorporating the user's approved policy decisions:
- **Chart of Accounts (CoA)**: Maintained by Accounting Officers via `05:administer`. Bookkeepers can view and select accounts (`05:create`, `05:edit`, `05:verify`). Head Admins have read-only oversight. IT Admin has zero financial privileges. Unique account codes with immutable protection once referenced by posted journals.
- **Journal Generation**: Initial implementation focuses strictly on manual journal preparation, validation, verification (`05:verify`), approval (`05:approve`), posting (`05:post`), General Ledger inquiry, and Trial Balance. Automatic journal generation from VTX/COCIX is deferred while keeping architecture extensible for future draft generation.
- **Workflow**: Bookkeeper prepares and verifies (`Draft` → `For Verification` → `Verified`) → Accounting Officer reviews, approves, and posts (`For Approval` → `Approved` → `Posted`). Posted journals are immutable; corrections require controlled reversal/adjustment entries.

## 2. Existing Files to Reuse
- `backend/src/modules/accounting/GeneralLedger.js` (Existing ledger lines model)
- `backend/src/modules/auth/permissions.js` (Canonical permissions for module 05)
- `backend/src/modules/audit/AuditLog.js` (Audit trail)
- `backend/src/modules/payments/Transaction.js` (Source transaction linkage)
- `backend/src/modules/users/User.js` & `Account.js` (Actor & reference data)
- Flutter core module registry (`lib/core/navigation/module_registry.dart`) and shared components.

## 3. Exact New or Modified Files Proposed
- **New Backend Files**:
  - `backend/src/modules/accounting/ChartOfAccount.js` (Chart of Accounts Mongoose model)
  - `backend/src/modules/accounting/JournalEntry.js` (Journal Entry header & line items Mongoose model)
  - `backend/src/modules/accounting/accountingService.js` (Double-entry validation, ledger inquiry, trial balance calculation)
  - `backend/src/modules/accounting/routes.js` (Express REST endpoints for CoA, journals, verification, posting, GL inquiry, trial balance)
  - `backend/tests/accounting.test.js` (Comprehensive backend tests for CoA, balance validation, workflow, and posting atomicity)
- **Modified Backend Files**:
  - `backend/src/app.js` or `backend/server.js` (Mount accounting routes at `/api/cooperative/accounting`)
- **New Flutter Files**:
  - `lib/features/accounting_officer/` (or shared accounting feature workspace) screens for GLTX dashboard, CoA explorer, Journal entry preparation & list, GL Inquiry, and Trial Balance.

## 4. Database Schema and Indexes
- **ChartOfAccount Model**:
  - `accountCode`: String (required, unique, index)
  - `accountName`: String (required, trim)
  - `accountType`: String (enum: Asset, Liability, Equity, Income, Expense, required)
  - `normalBalance`: String (enum: Debit, Credit, required)
  - `isActive`: Boolean (default: true)
  - Indexes: `{ accountCode: 1 }` (unique), `{ accountType: 1 }`.
- **JournalEntry Model**:
  - `journalNumber`: String (required, unique, index)
  - `journalDate`: Date (required)
  - `accountingPeriod`: String (required, format `YYYY-MM`)
  - `description`: String (required)
  - `sourceTransactionId`: ObjectId (ref: Transaction, default: null)
  - `status`: String (enum: Draft, For Verification, Verified, Approved, Posted, Reversed, default: Draft)
  - `lines`: Array of sub-documents:
    - `accountCode`: String (required)
    - `accountName`: String (required)
    - `debitAmount`: Decimal128 (required, default: 0)
    - `creditAmount`: Decimal128 (required, default: 0)
  - `preparedBy`, `verifiedBy`, `approvedBy`, `postedBy`: ObjectId (ref: User)
  - `stageHistory`: Array of `{ status, actorId, role, at, remarks }`
  - Indexes: `{ journalNumber: 1 }` (unique), `{ accountingPeriod: 1, status: 1 }`, `{ 'lines.accountCode': 1 }`.

## 5. Backend API Routes and State Machine
- `GET /api/cooperative/accounting/accounts` (View CoA)
- `POST /api/cooperative/accounting/accounts` (`05:administer`)
- `GET /api/cooperative/accounting/journals` (View journals)
- `POST /api/cooperative/accounting/journals` (`05:create`, Bookkeeper/Accounting)
- `PATCH /api/cooperative/accounting/journals/:id/verify` (`05:verify`, Bookkeeper)
- `PATCH /api/cooperative/accounting/journals/:id/approve` (`05:approve`, Accounting)
- `PATCH /api/cooperative/accounting/journals/:id/post` (`05:post`, Accounting)
- `GET /api/cooperative/accounting/ledger` (GL Inquiry with running balance)
- `GET /api/cooperative/accounting/trial-balance` (Trial balance report)
- **State Machine**: Draft → For Verification (Bookkeeper) → Verified → For Approval → Approved (Accounting) → Posted (Accounting).

## 6. RBAC Matrix (Module 05)
| Role | view | create | edit | verify | approve | post | generate | export | reconcile | administer |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Bookkeeper | Yes | Yes | Yes | Yes | No | No | No | No | No | No |
| Accounting Officer | Yes | No | No | No | Yes | Yes | Yes | Yes | Yes | Yes |
| Head Admin | Yes | No | No | No | Yes | No | Yes | Yes | Yes | No |
| Cashier | No | No | No | No | No | No | No | No | No | No |
| Loan Officer | Yes | No | No | No | No | No | No | No | No | No |
| Member | No | No | No | No | No | No | No | No | No | No |
| IT Admin | No | No | No | No | No | No | No | No | No | No |

## 7. Journal Posting Atomicity Strategy
- Uses MongoDB session transactions (`mongoose.startSession()`, commit/abort) for `PATCH .../post`.
- Validates that total debits exactly equal total credits (using strict cents arithmetic).
- Updates journal status to `Posted`, persists general ledger projection lines into the `GeneralLedger` collection, records `postedBy` and `postedAt`, and creates an audit record (`AuditLog`) atomically.

## 8. Source Transaction Linkage Strategy
- Optional `sourceTransactionId` reference links manual or future auto-generated journal entries back to VTX vouchers or loan disbursements/repayments without duplicating balance changes.

## 9. Flutter Screen and Repository Integration
- Connect Module 05 GLTX in the staff module workspace to backend accounting endpoints.
- Provide screens for Chart of Accounts, Journal List/Detail, Journal Preparation Form (with real-time debit/credit balance validation), GL Inquiry, and Trial Balance.

## 10. Test Plan
- Unit tests for strict cents double-entry balance validation (reject unbalanced debits/credits).
- Integration tests for complete journal workflow (Draft → Verify → Approve → Post) with MongoDB session atomicity.
- RBAC permission tests enforcing Bookkeeper vs Accounting Officer separation of duties.
- GL Inquiry running balance and Trial Balance calculation accuracy tests.

## 11. Risks and Unresolved Accounting Policies
- **Risk**: Referencing deactivated or modified Chart of Accounts codes. **Mitigation**: Prevent deletion or modification of accounts with posted journal history.
- **Risk**: Unbalanced multi-line journals. **Mitigation**: Backend mandatory sum(debits) === sum(credits) check.

## 12. Implementation Stages and Acceptance Criteria
- **Stage 1**: Chart of Accounts Model & API.
- **Stage 2**: Journal Entry Schema, Double-Entry Validation, & Preparation Workflow.
- **Stage 3**: MongoDB Atomic Posting Service & Ledger Projection.
- **Stage 4**: General Ledger Inquiry & Trial Balance Calculation APIs.
- **Stage 5**: Flutter Module 05 GLTX UI Integration.
- **Stage 6**: Full Backend & Flutter Test Suite Verification.
