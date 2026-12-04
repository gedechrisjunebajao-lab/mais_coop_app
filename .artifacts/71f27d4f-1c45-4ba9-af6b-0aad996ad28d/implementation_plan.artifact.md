# Fix Loan Application Visibility and Repayment Tab Integration Across Roles

## Problem Description

When a loan application is approved (or advanced through the workflow: Loan Officer -> Bookkeeping -> Accounting -> Head Admin -> Cashier), it does not reflect properly in:
1. The **Repayment tab** in the Member workspace (active loans / repayment schedules).
2. The **Accounting**, **Bookkeeping**, **Admin**, and **Cashier** dashboards/queues when submitted or approved via different sessions or repositories.

This disconnect happens because parts of the app rely on the in-memory `LoanApplicationStore`, while others rely on backend API endpoints (`/api/cooperative/...` and `/api/staging/...`), or loan status filtering conditions in the UI queues and member repayment screen prevent released or approved loans from displaying correctly.

## Proposed Changes

### Backend & Staging API
- Review loan status state machine and queries in backend (`backend/src/modules/cooperative/routes.js` and `backend/src/modules/staging/routes.js`) to ensure loan applications in all intermediate and terminal statuses (`Submitted`, `Under Evaluation`, `For Verification`, `For Pre-Audit`, `For Final Approval`, `Approved`, `For Release`, `Active`) are correctly returned for staff roles.
- Ensure member loan and repayment endpoints correctly return active loans and payment history.

### Frontend Repositories & UI Screens
- Review `StagingLoanOfficerRepository`, `StagingAccountingRepository`, `StagingBookkeepingRepository`, `StagingCashierRepository`, `StagingHeadAdminRepository`, and `StagingMemberRepository` to ensure consistency with backend responses.
- Update UI screen filters in `AccountingVerificationScreen`, `BookkeepingPreAuditScreen`, `HeadAdminApprovalsScreen`, `CashierLoanReleasesScreen`, and `MemberRepaymentScreen` (`_activeLoans` getter and search/filter logic) so that approved/active loans immediately reflect and are accessible.

## Verification Plan

### Automated Tests
- Run backend tests (`npm test` in backend directory).
- Check Flutter project build (`flutter analyze` or build test).

### Manual Verification
- Verify loan application creation, status updates across Loan Officer, Accounting, Bookkeeping, Admin, and Cashier.
- Verify that approved/released loans appear in the Member Repayment tab and staff queues.
