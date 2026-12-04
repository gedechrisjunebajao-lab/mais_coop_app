# Implementation Plan — MAIS Coop Member Account Completion & Streamlined Workflow

Complete, improve, and fully integrate the Member Account feature within the MAIS Coop application, ensuring a connected, cohesive user experience across dashboard, services, loan application, tracking, repayment, profile, notifications, and More tab, while streamlining the Member Services screen to remove redundant buttons and provide a direct "Apply for Loan" flow.

## User Review Required

> [!IMPORTANT]
> This plan streamlines Member Services by removing redundant buttons (keeping a single clean "Apply for Loan" action per official loan type) and ensures all loan application, tracking, repayment, eligibility, profile, and notification workflows are fully functional and backend-connected.

## Proposed Changes

### Member Services Screen
- [MODIFY] [member_services_screen.dart](file:///C:/Users/Xenn/StudioProjects/mais_coop_app/lib/features/member/presentation/screens/member_services_screen.dart)
  - Remove redundant buttons/actions per loan product card.
  - Simplify product cards to show key details and a single **"Apply for Loan"** button that navigates directly into the loan application wizard with the selected loan product.

### Loan Application Wizard & Inputs
- Ensure loan amount and repayment amount inputs start completely empty.
- Ensure dynamic requirements collection and validation across the wizard.

### Eligibility, Appointments & Backend Persistence
- Verify backend integration for eligibility, appointment booking, application tracking, repayment, profile, notifications, and More tab actions.

## Verification Plan

### Automated Tests
- Run `flutter test test/member_workspace_test.dart`.

### Manual Verification
- Verify Member Services displays clean loan product cards with a single "Apply for Loan" button.
- Verify tapping "Apply for Loan" opens the wizard with the product pre-selected and amount input empty.
