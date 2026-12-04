# LGU Employees' Cooperative Management System: Production Architecture, MongoDB Schema & Financial Engine Specification

This document defines the complete, production-ready architecture specification for the LGU Employees' Cooperative Management System, fully compliant with Philippine Cooperative Development Authority (CDA) regulations, double-entry accounting standards, LGU payroll deduction workflows, and Over-the-Counter (OTC) advance payment handling.

---

## 1. Comprehensive MongoDB Collection List

1. `users` - System authentication credentials, login states, assigned RBAC roles, and security tokens.
2. `members` - Cooperative membership records and LGU employment details (plantilla, salary grade, department).
3. `accounts` - Financial account summaries (share capital, savings balance, active loan balances) backed by the central ledger.
4. `loan_products` - Configurable loan policies (interest rates, terms, multipliers, fees).
5. `loans` - Loan lifecycle tracking from application, approval, eligibility snapshot, disbursement, to active repayment.
6. `repayment_schedules` - Individual loan installment tracking for granular querying, partial payments, and overdue monitoring.
7. `appointments` - Member loan/service appointments with captured eligibility snapshots.
8. `advance_payments` - OTC advance payments with strict unallocated balance and period allocation tracking.
9. `payroll_deduction_batches` - Bi-monthly/monthly payroll deduction billing headers sent to LGU HR/Treasury.
10. `payroll_deduction_items` - Member-specific payroll deduction billing and reconciliation line items (separated to avoid 16MB document limits).
11. `transactions` - Central immutable log of all original financial movements (OR, CV, cash/check collections).
12. `chart_of_accounts` - CDA-compliant Chart of Accounts (Assets, Liabilities, Equity, Revenue, Expenses).
13. `journal_entries` - General ledger entries enforcing double-entry bookkeeping ($\sum \text{Debits} = \sum \text{Credits}$).
14. `notifications` - Persistent system and user notifications.
15. `conversations` / `messages` - Secure member-staff communication threads.
16. `audit_logs` - Immutable system audit trails tracking user actions, device/platform telemetry, and before/after diffs.

---

## 2. Core Architectural Principles & Entity Relationships

### A. Separation of `users`, `members`, and `accounts`
To ensure robust security and separation of concerns:
- **`users`**: Handles authentication credentials (`email`, `passwordHash`), security flags (`isActive`, `mfaEnabled`), and role assignments (`roles`, `permissions`). Non-member staff (e.g., Cashier, Bookkeeper) exist here without member records.
- **`members`**: Manages cooperative membership metadata, LGU employment details (`employeeId`, `plantillaItemNumber`, `department`, `employmentStatus`, `salaryGrade`), and KYC records. Linked via `userId`.
- **`accounts`**: Stores calculated financial summaries (`shareCapital`, `savingsBalance`, `outstandingLoanBalance`). **Rule**: Account summaries are strictly cached views computed by the **Central Financial Posting Engine** and must never be manually overwritten.

```mermaid
graph TD
    U[users] -->|1 to 1 or 0| M[members]
    M -->|1 to 1| A[accounts]
    M -->|1 to Many| L[loans]
    L -->|1 to Many| RS[repayment_schedules]
    M -->|1 to Many| AP[advance_payments]
    T[transactions] -->|Generates| JE[journal_entries]
    JE -->|Updates| A
```

---

## 3. The Central Financial Posting Engine

To prevent financial drift, no dashboard (Cashier, Loan Officer, Bookkeeper, Admin) is permitted to directly mutate account balances or insert arbitrary financial updates. All financial movements must flow through the **Central Financial Posting Engine**:

```mermaid
graph TD
    A[Authorized Financial Action] --> B[Validate Request & Idempotency]
    B --> C[Check Backend Permissions & State]
    C --> D[Create Transaction Record]
    D --> E[Create Double-Entry Journal Entries]
    E --> F[Validate sum Debits == sum Credits Decimal128]
    F --> G[Update Account Summaries & Ledger]
    G --> H[Update Loan & Repayment Allocations]
    H --> I[Write Immutable Audit Log]
    I --> J[Commit MongoDB Transaction Session]
    J --> K[Publish Real-Time Sync Event]
```

---

## 4. Realistic JSON Document Schemas & Serialization

### Monetary Precision & Serialization Rule
- **MongoDB BSON Type**: `Decimal128` for all monetary amounts and interest rates.
- **API Serialization**: Serialized as **Strings** (e.g., `"1500.00"`). In Flutter, parsed via `Decimal.parse()` from the `decimal` package to eliminate floating-point rounding errors.
- **Dates**: ISO-8601 UTC strings (`"2023-10-25T08:00:00.000Z"`).

---

### A. `members` Collection Schema
```json
{
  "_id": { "$oid": "653a1f12e4b0a123456789ab" },
  "userId": { "$oid": "653a1f12e4b0a123456789ac" },
  "memberNo": "MEM-2023-0042",
  "employeeId": "LGU-EMP-98231",
  "plantillaItemNumber": "HR-OVM-1042",
  "firstName": "Maria Elena",
  "middleName": "Santos",
  "lastName": "Dela Cruz",
  "department": "Office of the City Mayor",
  "employmentStatus": "Permanent", // Permanent, Casual, Co-Terminus, Job Order
  "salaryGrade": "SG-18",
  "monthlyBasicSalary": { "$numberDecimal": "45000.00" },
  "dateHired": "2015-06-15T00:00:00.000Z",
  "membershipStatus": "ACTIVE",
  "dateJoinedCoop": "2016-01-10T00:00:00.000Z",
  "createdAt": "2023-10-25T08:00:00.000Z",
  "updatedAt": "2023-10-25T08:00:00.000Z"
}
```

---

### B. `accounts` Collection Schema (Ledger-Backed Summary)
```json
{
  "_id": { "$oid": "653a1f99e4b0a123456789ba" },
  "memberId": { "$oid": "653a1f12e4b0a123456789ab" },
  "memberNo": "MEM-2023-0042",
  "shareCapital": { "$numberDecimal": "25000.00" },
  "savingsBalance": { "$numberDecimal": "12500.50" },
  "activeLoanBalance": { "$numberDecimal": "83333.33" },
  "totalContributions": { "$numberDecimal": "37500.50" },
  "accountStatus": "ACTIVE",
  "lastTransactionDate": "2023-11-28T10:30:00.000Z",
  "updatedAt": "2023-11-28T10:30:00.000Z"
}
```

---

### C. `loans` Collection Schema (Lifecycle & Status Separation)
```json
{
  "_id": { "$oid": "653a2012e4b0a123456789ba" },
  "loanAccountNo": "LN-2023-0108",
  "memberId": { "$oid": "653a1f12e4b0a123456789ab" },
  "memberDetailsSnapshot": {
    "memberName": "Dela Cruz, Maria Elena S.",
    "employeeId": "LGU-EMP-98231",
    "department": "Office of the City Mayor",
    "salaryGrade": "SG-18"
  },
  "loanTypeId": { "$oid": "653a1111e4b0a123456789aa" },
  "loanTypeName": "REGULAR_LOAN",
  // Lifecycle separation
  "requestedAmount": { "$numberDecimal": "100000.00" },
  "approvedAmount": { "$numberDecimal": "100000.00" },
  "releasedAmount": { "$numberDecimal": "92700.00" }, // After authorized deductions
  "serviceFee": { "$numberDecimal": "2000.00" },
  "capitalRetentionFee": { "$numberDecimal": "5000.00" },
  "notarialFee": { "$numberDecimal": "300.00" },
  "netProceeds": { "$numberDecimal": "92700.00" },
  "interestRatePerAnnum": { "$numberDecimal": "0.12" },
  "termMonths": 12,
  "applicationStatus": "APPROVED", // PENDING, EVALUATED, APPROVED, REJECTED
  "approvalStatus": "FINAL_APPROVED", // PENDING_HEAD_ADMIN, FINAL_APPROVED
  "disbursementStatus": "DISBURSED", // PENDING_DISBURSEMENT, DISBURSED
  "loanAccountStatus": "ACTIVE", // ACTIVE, COMPLETED, RESTRUCTURED, DEFAULTED
  "netTakeHomePayCheck": {
    "grossSalary": { "$numberDecimal": "45000.00" },
    "existingDeductions": { "$numberDecimal": "12000.00" },
    "proposedAmortization": { "$numberDecimal": "9333.33" },
    "resultingNetPay": { "$numberDecimal": "23666.67" },
    "compliesWithMinTakeHomePay": true
  },
  "comakers": [
    {
      "memberId": { "$oid": "653a1f12e4b0a123456789cc" },
      "memberNo": "MEM-2023-0012",
      "memberName": "Gomez, Juan P.",
      "department": "Engineering Office"
    }
  ],
  "createdAt": "2023-10-25T08:00:00.000Z",
  "updatedAt": "2023-10-28T14:00:00.000Z"
}
```

---

### D. `repayment_schedules` Collection Schema (Granular Installment & Allocation Tracking)
```json
{
  "_id": { "$oid": "653a2100e4b0a123456789cc" },
  "loanId": { "$oid": "653a2012e4b0a123456789ba" },
  "loanAccountNo": "LN-2023-0108",
  "memberId": { "$oid": "653a1f12e4b0a123456789ab" },
  "installmentNo": 1,
  "dueDate": "2023-11-30T00:00:00.000Z",
  "payrollPeriod": "2023-11-B",
  "principalDue": { "$numberDecimal": "8333.33" },
  "interestDue": { "$numberDecimal": "1000.00" },
  "chargesDue": { "$numberDecimal": "0.00" },
  "totalDue": { "$numberDecimal": "9333.33" },
  // Payment allocation tracking
  "principalPaid": { "$numberDecimal": "8333.33" },
  "interestPaid": { "$numberDecimal": "1000.00" },
  "chargesPaid": { "$numberDecimal": "0.00" },
  "remainingAmount": { "$numberDecimal": "0.00" },
  "status": "PAID", // UNPAID, PARTIAL, PAID, PREPAID, OVERDUE
  "paidDate": "2023-11-28T10:30:00.000Z",
  "paymentSource": "PAYROLL_DEDUCTION", // PAYROLL_DEDUCTION, CASHIER_OTC_REGULAR, CASHIER_OTC_ADVANCE
  "referenceNo": "OR-2023-1120",
  "paymentTransactionIds": [{ "$oid": "653a2512e4b0a123456789ab" }],
  "createdAt": "2023-10-25T08:00:00.000Z",
  "updatedAt": "2023-11-28T10:30:00.000Z"
}
```

---

### E. `appointments` Collection Schema (With Eligibility Snapshots)
```json
{
  "_id": { "$oid": "653a2200e4b0a123456789dd" },
  "appointmentNo": "APT-2023-0102",
  "memberId": { "$oid": "653a1f12e4b0a123456789ab" },
  "memberDetails": {
    "memberName": "Dela Cruz, Maria Elena S.",
    "employeeId": "LGU-EMP-98231",
    "department": "Office of the City Mayor"
  },
  "loanOfficerId": { "$oid": "653a1f12e4b0a123456789ee" },
  "appointmentDate": "2023-10-24T00:00:00.000Z",
  "startTime": "09:00",
  "endTime": "09:30",
  "appointmentType": "LOAN_APPLICATION", // LOAN_APPLICATION, MEMBERSHIP_INQUIRY, SHARE_CAPITAL_CONSULT
  "requestedLoanAmount": { "$numberDecimal": "100000.00" },
  "eligibilityResult": "ELIGIBLE", // ELIGIBLE, INELIGIBLE
  "eligibilitySnapshot": {
    "shareCapitalAtBooking": { "$numberDecimal": "25000.00" },
    "savingsAtBooking": { "$numberDecimal": "12000.00" },
    "membershipTenureMonths": 93,
    "existingLoanBalance": { "$numberDecimal": "0.00" },
    "hasOverdueAccounts": false,
    "loanMultiplierUsed": 3.0,
    "calculatedMaxLoanable": { "$numberDecimal": "150000.00" },
    "ineligibilityReasons": []
  },
  "status": "COMPLETED", // SCHEDULED, COMPLETED, CANCELLED, NO_SHOW
  "notes": "Verified complete documents during appointment.",
  "createdAt": "2023-10-20T08:00:00.000Z",
  "updatedAt": "2023-10-24T09:30:00.000Z"
}
```

---

### F. `payroll_deduction_batches` & `payroll_deduction_items`
- **Separation Rationale**: Avoids the 16MB document limit for LGU payroll batches containing thousands of members.

#### `payroll_deduction_batches` (Header)
```json
{
  "_id": { "$oid": "653a2300e4b0a123456789ee" },
  "batchNo": "PAY-BATCH-2023-11-B",
  "payrollPeriod": "2023-11-B",
  "billingDate": "2023-11-15T00:00:00.000Z",
  "totalMembersBilled": 450,
  "totalGrossScheduledBilled": { "$numberDecimal": "4200000.00" },
  "totalAdvanceCreditsApplied": { "$numberDecimal": "150000.00" },
  "totalNetBilledToHR": { "$numberDecimal": "4050000.00" },
  "batchStatus": "RECONCILED", // GENERATED, SUBMITTED_TO_HR, DEDUCTED, REMITTED, RECONCILED, POSTED
  "submissionDetails": {
    "submissionDate": "2023-11-16T08:00:00.000Z",
    "submittedBy": { "$oid": "653a1f12e4b0a123456789ff" }
  },
  "remittanceDetails": {
    "remittanceDate": "2023-11-28T10:00:00.000Z",
    "remittanceReference": "CHECK-98421-LBP",
    "totalActualRemitted": { "$numberDecimal": "4050000.00" },
    "varianceAmount": { "$numberDecimal": "0.00" },
    "varianceStatus": "BALANCED" // BALANCED, UNDER_REMITTED, OVER_REMITTED
  },
  "reconciliationDetails": {
    "reconciledBy": { "$oid": "653a1f12e4b0a123456789cc" },
    "reconciliationDate": "2023-11-28T15:00:00.000Z",
    "reconciliationNotes": "Fully matched with LGU Treasury check."
  },
  "createdAt": "2023-11-15T08:00:00.000Z"
}
```

---

### G. `advance_payments` Collection Schema
```json
{
  "_id": { "$oid": "653a2400e4b0a123456789ff" },
  "advancePaymentNo": "ADV-2023-0051",
  "memberId": { "$oid": "653a1f12e4b0a123456789ab" },
  "memberDetails": {
    "memberName": "Dela Cruz, Maria Elena S.",
    "employeeId": "LGU-EMP-98231",
    "department": "Office of the City Mayor"
  },
  "amountPaid": { "$numberDecimal": "20000.00" },
  "remainingUnallocatedAmount": { "$numberDecimal": "0.00" },
  "paymentMethod": "CASH",
  "orNumber": "OR-2023-0982",
  "paymentStatus": "APPLIED", // PENDING, APPLIED, REFUNDED, REVERSED
  "coveredPayrollPeriods": ["2023-12-A", "2023-12-B", "2024-01-A"],
  "allocation": [
    {
      "payrollPeriod": "2023-12-A",
      "loanAccountNo": "LN-2023-0108",
      "allocatedAmount": { "$numberDecimal": "6666.67" },
      "status": "APPLIED"
    }
  ],
  "cashierId": { "$oid": "653a1f12e4b0a123456789aa" },
  "createdAt": "2023-11-10T14:15:00.000Z"
}
```

---

### H. `transactions` & `journal_entries` & `chart_of_accounts`
- **`chart_of_accounts`**: CDA-compliant account codes (`1010` Cash in Bank, `1130` Accounts Receivable - LGU, `2010` Savings Deposits, `3010` Share Capital, `4010` Interest Income).
- **`transactions`**: Immutable audit trail of original financial receipts (OR, CV).
- **`journal_entries`**: Enforces $\sum \text{Debits} = \sum \text{Credits}$ using `Decimal128`.

```json
{
  "_id": { "$oid": "653a2500e4b0a123456789aa" },
  "journalVoucherNo": "JV-2023-11-042",
  "postingDate": "2023-11-28T00:00:00.000Z",
  "payrollPeriod": "2023-11-B",
  "description": "Posting of Bi-monthly LGU Payroll Deduction Remittance Check #98421",
  "referenceType": "PAYROLL_REMITTANCE",
  "referenceId": { "$oid": "653a2300e4b0a123456789ee" },
  "lines": [
    {
      "accountCode": "1010",
      "accountTitle": "Cash in Bank - LBP Checking",
      "debit": { "$numberDecimal": "4050000.00" },
      "credit": { "$numberDecimal": "0.00" }
    },
    {
      "accountCode": "1130",
      "accountTitle": "AR - LGU Salary Deductions",
      "debit": { "$numberDecimal": "0.00" },
      "credit": { "$numberDecimal": "4050000.00" }
    }
  ],
  "totalDebits": { "$numberDecimal": "4050000.00" },
  "totalCredits": { "$numberDecimal": "4050000.00" },
  "isBalanced": true,
  "status": "POSTED",
  "postedBy": { "$oid": "653a1f12e4b0a123456789ee" },
  "createdAt": "2023-11-28T16:00:00.000Z"
}
```

---

## 5. Denormalization Rule: Historical Snapshots vs. Live Profiles

To maintain fast Flutter UI lists while preserving historical data integrity:
1. **Historical Snapshot Fields** (e.g., `memberDetailsSnapshot` in loans, payroll items, advance payments) preserve the exact state (Department, Name, Salary Grade) at the time of creation or billing. They must **never** be dynamically overwritten when a member updates their profile or transfers departments.
2. **Current Member Information** (read from `members` and `accounts`) represents live contact details and current membership standing.

---

## 6. Backend Security & RBAC Enforcement

- **Never Trust Client Permissions**: While the API returns permission arrays on login for dynamic Flutter routing and UI widget rendering, the backend independently verifies user roles, permissions, and ownership before executing any database write or read.
- **Tenant & Record Isolation**: Members can only access their own member ID records; staff roles (Loan Officer, Cashier, Bookkeeper, Accounting, Admin) are restricted by strict server-side RBAC guards.

---

## 7. Recommended Implementation Roadmap for MAIS COOP

1. **Phase 1**: Confirm Flutter app structure, modules, and role routes.
2. **Phase 2**: Setup MongoDB collections, schema validators, and ESR compound indexes.
3. **Phase 3**: Implement Authentication, JWT sessions, and Backend RBAC guards.
4. **Phase 4**: Implement **Central Financial Posting Engine** (`transactions`, `journal_entries`, `chart_of_accounts`).
5. **Phase 5**: Implement Member profiles, Accounts, Loan Products, and Appointments with Eligibility Snapshots.
6. **Phase 6**: Implement Loan Officer evaluation, Account Officer verification, Bookkeeping pre-audit, and Head Admin approval workflows.
7. **Phase 7**: Implement Cashier OTC collections, Advance Payments, and Official Receipt (OR) issuance.
8. **Phase 8**: Implement Payroll Deduction Batch generation, HR submission, Remittance, and Reconciliation.
9. **Phase 9**: Connect Flutter frontend to live REST API endpoints and verify all 6 user role dashboards.
