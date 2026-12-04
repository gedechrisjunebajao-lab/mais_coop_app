# M3 Treasury Workflows Implementation Plan (VTX 03 & COCIX 04)

## 1. Repository Audit and Reuse Map

| Capability | Existing Location | Required Treatment |
| --- | --- | --- |
| Transaction Schema & Indexes | `backend/src/modules/payments/Transaction.js` | Reuse existing collection; extend fields for vouchers and checks. |
| Transaction Validation | `backend/src/modules/payments/transactionValidation.js` | Reuse existing validation helpers for staff transactions and idempotency. |
| Cashier Cash Transactions | `backend/src/modules/cooperative/routes.js` | Reuse existing `POST /api/cooperative/transactions` and extend posting/verification routes. |
| Audit Trail | `backend/src/modules/audit/AuditLog.js` | Reuse existing audit logging for all treasury write actions. |
| Flutter Navigation & Core | `lib/core/navigation/module_registry.dart` | Reuse existing 15-module registry and workspace presentation. |
| Authorization | `backend/src/modules/auth/permissions.js` | Reuse canonical permissions for modules 03 (VTX) and 04 (COCIX). |

## 2. M3 Architecture Plan

M3 operationalizes **03 VTX (Voucher Transaction Explorer)** and **04 COCIX (Check & Other Cash Items Explorer)**:
- **VTX**: End-to-end management of cash receipts, cash disbursement vouchers (CDVs), official receipts, voucher numbering, search/filtering, verification, and posting.
- **COCIX**: Tracking of checks, post-dated checks (PDCs), clearing status, returned/bounced items, and deposit reconciliation.
- **Data Flow**: Express API enforces role permissions and atomic transaction handling with MongoDB. The Flutter mobile app communicates via authenticated API calls and renders data using the shared MAIS Coop design system.

## 3. VTX (03) Design (Voucher Transaction Explorer)

### Backend
- Endpoints for voucher listing, creation, verification, posting, and reversal.
- Support for generating official receipt numbers and voucher tracking numbers.
- Status lifecycle: `Pending` → `For Verification` → `Posted` (or `Returned` / `Cancelled`).

### Flutter
- VTX module screen in the employee/cashier workspace.
- Search and filter bar (by status, type, member, date).
- Voucher detail view with stage history and audit trail.
- Creation form for cash receipts and disbursement vouchers with strict cent validation.

## 4. COCIX (04) Design (Check & Other Cash Items Explorer)

### Backend
- Dedicated check tracking schema/fields linked to VTX transactions.
- Status lifecycle: `Recorded` → `Deposited` → `Clearing` → `Cleared` (or `Returned / Bounced`).
- Bank details, check number, drawer bank, and maturity date fields.

### Flutter
- COCIX module screen.
- Check register list with status badges (Cleared, Deposited, Bounced).
- Check entry and status update dialogs.

## 5. Role-Based Workflows and Separation of Duties

- **Cashier (`03`)**: Can create and encode daily cash vouchers/receipts (`create`), but cannot post final General Ledger entries or self-approve.
- **Bookkeeper (`04`, `03`)**: Can verify treasury records (`verify`) but cannot self-approve or post.
- **Accounting Officer**: Approves and posts verified treasury records.
- **Head Admin**: Overall administrative oversight; cannot encode daily cashier vouchers.
- **IT Admin (`15`, etc.)**: Zero financial write, verification, approval, or posting permissions (fail-closed).

## 6. Financial Integrity and Idempotency

- Strict cents-based amount arithmetic (`toCentsStrict`).
- Staff idempotency key enforcement on transaction writes (`(createdBy, idempotencyKey)` unique partial index).
- Atomic posting ensuring account balances and transaction states update together.
- Future journal timing preserved: journal lines generated atomically upon posting (M4 scope remains untouched).

## 7. Database Plan

- **Transactions Collection (`transactions`)**: Extended to support voucher metadata, check details, bank reference, check status, and verification/posting actor references.
- **Indexes**: Reuse existing idempotency and member indexes. Add check number and voucher reference indexes.

## 8. API Design

| Method & Path | Access | Description |
| --- | --- | --- |
| `GET /api/cooperative/vouchers` | Cashier, Bookkeeper, Accounting, Head Admin | List VTX vouchers with filters |
| `POST /api/cooperative/vouchers` | Cashier (`03/create`) | Create cash receipt or disbursement voucher |
| `PATCH /api/cooperative/vouchers/:id/verify` | Bookkeeper (`03/verify`) | Verify voucher |
| `PATCH /api/cooperative/vouchers/:id/post` | Accounting (`03/post`) | Post verified voucher |
| `GET /api/cooperative/checks` | Cashier, Bookkeeper, Accounting, Head Admin | List COCIX check items |
| `POST /api/cooperative/checks` | Cashier (`04/create`) | Register check / PDC |
| `PATCH /api/cooperative/checks/:id/status` | Bookkeeper, Accounting | Update clearing / clearance status |

## 9. Required Test Plan

- Role authorization checks for VTX and COCIX endpoints.
- Idempotency key replay tests.
- Staff transaction validation tests (strict cents, invalid types, unlinked repayments).
- Separation of duties tests (Cashier cannot post, Bookkeeper cannot self-approve).
- Flutter UI unit and widget tests for VTX and COCIX screens.

## 10. Required Deliverables

1. M3 Implementation Plan (`m3_implementation_plan.artifact.md`) [Produced].
2. Task checklist (`task.artifact.md`).
3. Future backend routes and models for VTX and COCIX.
4. Flutter module integration for modules 03 (VTX) and 04 (COCIX).
