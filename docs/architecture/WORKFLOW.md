# Loan application and repayment workflow

## Systems involved

- The Flutter Member workspace uses repository calls to submit and read
  applications, products, eligibility, and repayments.
- The Express API authenticates the member and resolves the member/account
  from the token; the client does not choose an arbitrary member ID.
- MongoDB stores the application as a `Loan`, repayments as `Transaction`
  documents, and account totals as `Account` snapshots.
- Employee loan review currently uses the loan queue/status API. Transaction
  posting is a separate bookkeeping operation.

## 1. Application submission

1. The member selects an active `LoanProduct` and supplies amount, term,
   purpose, application details, and requirement responses.
2. The client calls `POST /api/cooperative/member/applications` (or
   `/api/staging/member/applications` for staging).
3. The server verifies that the member and financial account are active,
   validates the product, configured amount bounds, maximum term, and
   required request fields, then creates a `Loan`.
4. The new loan begins in `Submitted`. Its released amount, approved amount,
   interest amount, and remaining balance start at zero.
5. The member can see the persisted application through the applications
   endpoint and the dashboard's loan list.

Submitting an application does **not** release funds and does **not** change
`Account.outstandingLoanBalance`. Dashboard loan balances reflect account
snapshots updated by release and repayment posting, not submitted requests.
The basic `POST /api/cooperative/loans` route is a legacy, less complete
alternative; the current product-backed UI uses the member application route.

## 2. Employee review

The employee queue reads `Loan` records from
`GET /api/cooperative/loans` or `GET /api/staging/loans`. Member requests are
filtered to the authenticated member; employee roles receive the queue.

The intended review sequence is:

```text
Submitted
  -> Under Evaluation / Endorsed
  -> For Pre-Audit
  -> For Verification
  -> For Final Approval
  -> Approved
  -> For Release
  -> Active
```

`Returned for Correction` and `Declined` are alternate outcomes. Actual
status permissions are:

| Reviewer role | Allowed updates |
| --- | --- |
| Loan officer | `Under Evaluation`, `Returned for Correction`, `Endorsed` |
| Bookkeeping officer | `For Pre-Audit`, `Returned for Correction` |
| Accounting officer | `For Verification`, `Returned for Correction` |
| Head admin | `For Final Approval`, `Approved`, `Declined`, `Returned for Correction` |

Each successful status update writes an `AuditLog`. The API does not enforce
the intended ordering, require a prior status, or apply a full workflow
transition graph. The staging API supports these status updates and the same
atomic release operation.

## 3. Loan release

The normal cooperative API permits an accounting officer, cashier, or head
admin to call `POST /api/cooperative/loans/:loanId/release` for a loan in
`Approved` or `For Release` status. The request includes a positive
`releasedAmount` and may include `nextDueDate`.

Normal and staging release endpoints use the same MongoDB transaction. The
handler requires a matching member account, records the release amount/date/
user, sets status to `Active`, sets `remainingBalance`, increments the
member's `activeLoanBalance` and `outstandingLoanBalance`, posts a
`Loan Disbursement` transaction, creates the complete repayment schedule,
and writes an audit record. Failure in any of these operations rolls back the
entire release. A repeated request for a fully recorded release returns the
existing release rather than posting it a second time.

The current temporary development schedule policy is 0% interest with equal
monthly principal installments, rounded to cents; any remainder is added to
the final installment. The first due date is one calendar month after release
unless Cashier supplies a valid date after the release date. Before production
financial use, replace this temporary policy with the cooperative-approved
interest and amortization rules.

## 4. Repayment submission

1. The member selects an `Active` or `Overdue` released loan and enters a
   positive amount and payment method.
2. `POST /api/cooperative/member/repayments` (or its staging equivalent)
   verifies ownership, release state, and that the amount does not exceed the
   loan's remaining balance.
3. The API creates a `Transaction` of type `Loan Repayment`, linked to the
   MongoDB loan `_id`, with status `Pending`.

This is a payment submission, not a posted payment: the account and loan
balances remain unchanged until an authorized employee posts it.

## 5. Employee transaction posting

The bookkeeping officer or head admin calls
`POST /api/cooperative/transactions/:transactionId/post`. For a linked
`Loan Repayment`, the handler checks that the referenced loan belongs to the
member, is active/overdue and released, and that the payment does not exceed
the loan balance. It then:

- Reduces the loan's `remainingBalance`; marks it `Paid` at zero.
- Applies the payment to existing pending/partial/overdue schedule rows in
  due-date order, if any exist.
- Reduces account active/outstanding loan balance and increases
  `totalRepayments`.
- Marks the transaction `Posted` and records `postedBy`/`postedAt`.

The route also handles share-capital contributions, savings deposits, and
savings withdrawals. Those supported transaction types update account
snapshots when posted.

**Posting limitations:** the linked loan, schedule rows, account, and
transaction are written separately without a MongoDB session/transaction.
If a later save fails, earlier writes may already have succeeded. Repayment
interest/principal allocation is not calculated; a payment is applied to
schedule rows by their remaining total amount. A repayment without
`relatedLoanId` will not reduce a particular loan.

## 6. Member repayment and dashboard views

- Member dashboard balances come from the member's `Account` record.
- Member applications come from `Loan` documents.
- The repayment view combines schedule rows for released loans with repayment
  transactions; pending and posted transaction statuses are displayed.
- The observed local database had zero schedule rows. Until schedules are
  generated, the repayment view can show payment transactions but has no
  scheduled installments to display.
- Pending applications are not outstanding balances; only the release route
  increments account loan balances, and posting repayments reduces them.

## Lifecycle gaps to resolve before production financial use

1. Make repayment posting atomic with MongoDB transactions.
2. Enforce valid status transitions and require the expected prior state.
3. Confirm production interest, amortization, late-payment, and repayment
   allocation rules with cooperative policy owners.
4. Add audit/reconciliation coverage for account snapshots versus loans and
   posted transactions.
7. Implement file upload/storage and verification if supporting documents
   must be actual files; current application fields store flexible values.
