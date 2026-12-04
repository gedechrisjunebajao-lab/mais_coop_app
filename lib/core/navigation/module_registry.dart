import 'package:flutter/material.dart';

import 'module_definition.dart';

/// The fifteen legacy cooperative modules. Order matches the supplied
/// module catalogue and must stay stable for search and deep links.
const List<ModuleDefinition> maisModules = [
  ModuleDefinition(
    code: '01',
    acronym: 'MAX',
    name: 'Member Accounts Explorer',
    description: 'Member capital positions and account activity.',
    purpose:
        'Explore member financial standing from the cooperative account '
        'summary without creating a second balance source.',
    domain: ModuleDomain.membership,
    icon: Icons.account_balance_wallet_outlined,
    routeSegment: 'max',
    source: ModuleDataSource.capital,
    capabilities: [
      'Search member capital positions',
      'Compare share capital, savings, and active loan balances',
      'Read membership and account status',
      'Account-level ledger and account opening await the member-accounts API',
    ],
    dataNote:
        'Source: cooperative member capital summary. Balances are read from '
        'the same member account records used by the member workspace.',
  ),
  ModuleDefinition(
    code: '02',
    acronym: 'MGIX',
    name: 'Member General Information Explorer',
    description: 'Member directory, membership status, and KYC readiness.',
    purpose:
        'Find a member and review permitted identity and membership '
        'information from the authoritative member record.',
    domain: ModuleDomain.membership,
    icon: Icons.badge_outlined,
    routeSegment: 'mgix',
    source: ModuleDataSource.capital,
    capabilities: [
      'Search the member directory',
      'Review membership, account, and contribution status',
      'Open a member summary with permitted fields only',
      'KYC documents, beneficiaries, and co-makers await the member profile API',
    ],
    dataNote:
        'Source: cooperative member capital summary. Contact details and KYC '
        'documents are not exposed by the current mobile API.',
  ),
  ModuleDefinition(
    code: '03',
    acronym: 'VTX',
    name: 'Voucher Transaction Explorer',
    description: 'Cash receipts, disbursements, and transaction status.',
    purpose:
        'Review the daily cash transaction register and the status of every '
        'posted or pending treasury record.',
    domain: ModuleDomain.treasury,
    icon: Icons.receipt_long_outlined,
    routeSegment: 'vtx',
    source: ModuleDataSource.transactions,
    capabilities: [
      'Review receipts and disbursements',
      'Filter by status, member, and transaction type',
      'Inspect the linked source reference and payment method',
      'Voucher numbering, EOD batches, and receipt printing await the treasury API',
    ],
    dataNote:
        'Source: cooperative transactions. Amounts are shown only after they '
        'are returned by the backend.',
  ),
  ModuleDefinition(
    code: '04',
    acronym: 'COCIX',
    name: 'Check & Other Cash Items Explorer',
    description: 'Checks, clearing status, and returned item tracking.',
    purpose:
        'Track checks and other cash items from receipt through clearing and '
        'bank reconciliation.',
    domain: ModuleDomain.treasury,
    icon: Icons.request_quote_outlined,
    routeSegment: 'cocix',
    source: ModuleDataSource.transactions,
    capabilities: [
      'Record checks and other cash items',
      'Track deposit, clearing, and returned-item status',
      'Link each item to its source voucher',
      'Post-dated check tracking and bank statement matching',
    ],
    dataNote:
        'Source: cooperative checks (/api/cooperative/checks). All clearing '
        'statuses are persisted in MongoDB.',
  ),
  ModuleDefinition(
    code: '05',
    acronym: 'GLTX',
    name: 'G/L Transaction Explorer',
    description:
        'Journal queue, debit and credit lines, approval, and posting.',
    purpose:
        'Verify, approve, and post balanced journals under independent '
        'accounting control.',
    domain: ModuleDomain.accounting,
    icon: Icons.menu_book_outlined,
    routeSegment: 'gltx',
    source: ModuleDataSource.dashboard,
    capabilities: [
      'Review the unposted, verified, and approved journal queues',
      'Inspect debit and credit lines and the journal balance',
      'Verify, approve, and post with role separation',
      'Enforce period locks and inspect General Ledger and Trial Balance',
    ],
    dataNote:
        'Source: cooperative accounting API (/api/cooperative/accounting/*). '
        'All postings and balances are authoritative in MongoDB.',
  ),
  ModuleDefinition(
    code: '06',
    acronym: 'LPAT Center',
    name: 'Loan Portfolio Analysis Tool Center',
    description: 'Portfolio, PAR, product, and branch analysis.',
    purpose:
        'Understand released loan exposure from authoritative loan and '
        'account records.',
    domain: ModuleDomain.loans,
    icon: Icons.pie_chart_outline,
    routeSegment: 'lpat',
    source: ModuleDataSource.loans,
    capabilities: [
      'Review active, released, and outstanding loan totals',
      'Inspect approved vs released exposure and collection performance',
      'Compare status and product distribution with drill-down',
      'Monitor documented PAR (1+ days) exposure and arrears',
    ],
    dataNote:
        'Source: cooperative LPAT portfolio API (/api/cooperative/lpat/portfolio '
        'or /api/staging/lpat/portfolio). Portfolio-wide KPIs stay separate from '
        'filtered loan-list totals.',
  ),
  ModuleDefinition(
    code: '07',
    acronym: 'LADC',
    name: 'Loan Aging and Delinquency Control',
    description: 'Aging buckets, delinquent loans, and collection follow-up.',
    purpose:
        'Focus collection work on delinquent loans without editing calculated '
        'aging values on the client.',
    domain: ModuleDomain.loans,
    icon: Icons.schedule_outlined,
    routeSegment: 'ladc',
    source: ModuleDataSource.loans,
    capabilities: [
      'Review loans currently marked overdue or active',
      'Open loan and member context for follow-up',
      'Record collection notes once the collection API is enabled',
      'Days past due must be calculated by the backend from the approved schedule',
    ],
    dataNote:
        'This view lists authoritative loan records. Aging buckets and days '
        'past due are not calculated on the device.',
  ),
  ModuleDefinition(
    code: '08',
    acronym: 'LBCM',
    name: 'Loan Billing and Collection Monitor',
    description: 'Upcoming dues, overdue collections, and billing statements.',
    purpose:
        'Monitor collection demand and billing outputs generated from the '
        'authoritative repayment schedule.',
    domain: ModuleDomain.loans,
    icon: Icons.campaign_outlined,
    routeSegment: 'lbcm',
    source: ModuleDataSource.loans,
    capabilities: [
      'Review upcoming and overdue loan queues',
      'Open the loan behind a collection item',
      'Generate billing statements once the billing API is enabled',
      'Payment confirmation always comes from the treasury workflow',
    ],
    dataNote:
        'This view lists authoritative loan records. Billing statements and '
        'collector assignments await the billing API.',
  ),
  ModuleDefinition(
    code: '09',
    acronym: 'MDEX',
    name: 'Management Decision Express',
    description: 'Executive overview of portfolio and liquidity indicators.',
    purpose:
        'Give management a compact view of approved, reportable financial '
        'indicators without duplicating ledgers.',
    domain: ModuleDomain.analytics,
    icon: Icons.insights_outlined,
    routeSegment: 'mdex',
    source: ModuleDataSource.dashboard,
    capabilities: [
      'Review members, share capital, savings, and loan exposure',
      'Read only backend-approved metrics',
      'Inspect active loan and pending application counts',
      'Collection performance and branch comparison await the reporting API',
    ],
    dataNote:
        'Metrics are returned by the cooperative dashboard. No indicator is '
        'computed from a local financial store.',
  ),
  ModuleDefinition(
    code: '10',
    acronym: 'Bank Recon',
    name: 'Bank Reconciliation and Transactions',
    description: 'Statement import, matching, exceptions, and sign-off.',
    purpose:
        'Reconcile bank statements against vouchers and general ledger '
        'records with independent approval.',
    domain: ModuleDomain.accounting,
    icon: Icons.account_balance_outlined,
    routeSegment: 'bank-recon',
    source: ModuleDataSource.unavailable,
    capabilities: [
      'Review bank accounts and statement import status',
      'Match statements against vouchers and GL records',
      'Prepare and resolve permitted reconciliation exceptions',
      'Bookkeeper prepares and the Accounting Officer signs off',
    ],
    unavailableReason:
        'The bank reconciliation API is not available to the mobile client '
        'yet, so no statement or match records are displayed.',
  ),
  ModuleDefinition(
    code: '11',
    acronym: 'LBS PE',
    name: 'Loan Billing Schedule & Payment Entry',
    description: 'Installments, payment preview, allocation, and receipts.',
    purpose:
        'Inspect the authoritative loan schedule and prepare a payment for '
        'cashier confirmation.',
    domain: ModuleDomain.loans,
    icon: Icons.calendar_month_outlined,
    routeSegment: 'lbs-pe',
    source: ModuleDataSource.loans,
    capabilities: [
      'Open the loan behind a schedule',
      'Review principal, interest, penalty, and remaining balances',
      'Preview allocations once the schedule API is enabled',
      'Cashier posts the confirmed payment through the treasury workflow',
    ],
    dataNote:
        'This view lists authoritative loans. Installment-level schedules and '
        'payment preview await the loan schedule API.',
  ),
  ModuleDefinition(
    code: '12',
    acronym: 'DCA GL',
    name: 'Data Consolidation and Aggregator Center for GL',
    description: 'Trial balance, statements, and consolidation run history.',
    purpose:
        'Consolidate posted general ledger records into period and branch '
        'reports.',
    domain: ModuleDomain.consolidation,
    icon: Icons.functions_outlined,
    routeSegment: 'dca-gl',
    source: ModuleDataSource.unavailable,
    capabilities: [
      'Review trial balance, balance sheet, and income statement',
      'Consume posted journals only',
      'Track consolidation run history and completion status',
      'Show actionable errors instead of publishing a partial report',
    ],
    unavailableReason:
        'The general ledger consolidation API is not available to the mobile '
        'client yet, so no consolidated statements are displayed.',
  ),
  ModuleDefinition(
    code: '13',
    acronym: 'DCA SL',
    name: 'Data Consolidation and Aggregator Center for SL',
    description:
        'Subsidiary ledger reconciliation against GL control accounts.',
    purpose:
        'Compare savings, share capital, and loan subsidiary totals with their '
        'general ledger control accounts.',
    domain: ModuleDomain.consolidation,
    icon: Icons.call_split_outlined,
    routeSegment: 'dca-sl',
    source: ModuleDataSource.unavailable,
    capabilities: [
      'Compare subsidiary totals with control accounts',
      'Show difference, record count, period, and as-of time',
      'Bookkeeper prepares and the Accounting Officer approves',
      'Never force totals to match',
    ],
    unavailableReason:
        'The subsidiary ledger reconciliation API is not available to the '
        'mobile client yet, so no control totals are displayed.',
  ),
  ModuleDefinition(
    code: '14',
    acronym: 'DCA LPAT',
    name: 'Data Consolidation and Aggregator Center for LPAT',
    description: 'Consolidated portfolio, PAR, classification, and provisions.',
    purpose:
        'Consolidate approved loan and accounting data for portfolio and '
        'provision reporting.',
    domain: ModuleDomain.consolidation,
    icon: Icons.stacked_bar_chart_outlined,
    routeSegment: 'dca-lpat',
    source: ModuleDataSource.unavailable,
    capabilities: [
      'Review consolidated portfolio and branch comparison',
      'Compare PAR and aging across branches',
      'Apply the approved loan classification methodology',
      'Display the methodology and as-of date on every report',
    ],
    unavailableReason:
        'The portfolio consolidation API is not available to the mobile '
        'client yet, so no consolidated portfolio is displayed.',
  ),
  ModuleDefinition(
    code: '15',
    acronym: 'Loan Monitor',
    name: 'Loan Monitoring',
    description: 'Lifecycle, approvals, release, repayment, and closure.',
    purpose:
        'Trace every loan from application through release, repayment, and '
        'closure with its linked records.',
    domain: ModuleDomain.loans,
    icon: Icons.monitor_heart_outlined,
    routeSegment: 'loan-monitor',
    source: ModuleDataSource.loans,
    capabilities: [
      'Review the loan lifecycle and approval state',
      'Inspect released amount, remaining balance, and next due date',
      'Link to the member and repayment context',
      'Full audit timeline awaits the audit API',
    ],
    dataNote:
        'Source: cooperative loan records. Lifecycle transitions are enforced '
        'by the backend.',
  ),
];

ModuleDefinition? moduleByCode(String code) {
  for (final module in maisModules) {
    if (module.code == code) return module;
  }
  return null;
}

ModuleDefinition? moduleBySegment(String segment) {
  for (final module in maisModules) {
    if (module.routeSegment == segment) return module;
  }
  return null;
}

/// Search accepts a catalogue code, a numeric code without leading zeros, an
/// acronym, a module name, or a domain label.
List<ModuleDefinition> searchModules(String query) {
  final normalized = query.trim().toLowerCase();
  if (normalized.isEmpty) return maisModules;

  final numeric = int.tryParse(normalized);
  return maisModules.where((module) {
    final code = module.code.toLowerCase();
    final codeNumber = int.tryParse(code);
    return code == normalized ||
        (numeric != null && codeNumber == numeric) ||
        module.acronym.toLowerCase().contains(normalized) ||
        module.name.toLowerCase().contains(normalized) ||
        module.domain.label.toLowerCase().contains(normalized);
  }).toList();
}

List<ModuleDefinition> modulesForDomain(ModuleDomain domain) {
  return maisModules.where((module) => module.domain == domain).toList();
}
