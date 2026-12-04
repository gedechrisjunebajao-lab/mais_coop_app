import 'dart:math';

import 'package:flutter/material.dart';

/// Authoritative CLASECCO 2026 Cooperative Policies, Loan Computation Engine,
/// and Financial Security Utilities (Single Source of Truth).
class ClaseccoPolicyConstants {
  const ClaseccoPolicyConstants._();

  static const String coopName = 'CLASECCO';
  static const String coopFullName =
      'Claveria Servants Credit Cooperative (CLASECCO)';
  static const double minMaintainingSavings = 2000.0;
  static const double initialShareCapital = 1000.0;
  static const double monthlyShareBuildup = 100.0;
  static const double monthlySavingsBuildup = 100.0;
  static const double notarialFee = 200.0;
  static const int gracePeriodDays = 5;
  static const int pastDueHoldDays = 15;
  static const double deathMemberBenefit = 30000.0;
  static const double deathFamilyBenefit = 20000.0;
  static const double deathAidContribution = 50.0;
  static const double hospitalizationAidContribution = 20.0;

  static const List<String> allowedPaymentMethods = [
    'Cash',
    'Bank Transfer',
    'Cooperative Check',
    'Payroll Deduction',
  ];
}

class ClaseccoSecurity {
  const ClaseccoSecurity._();

  static final Random _secureRandom = Random.secure();

  /// Parses strictly formatted peso currency up to 2 decimal places into cents.
  static int? parseStrictCents(String raw) {
    final trimmed = raw.trim();
    if (!RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(trimmed)) {
      return null;
    }
    final parts = trimmed.split('.');
    final pesos = int.tryParse(parts[0]);
    if (pesos == null) return null;
    final centPart = parts.length == 2 ? parts[1].padRight(2, '0') : '00';
    final centavos = int.tryParse(centPart);
    if (centavos == null) return null;
    return pesos * 100 + centavos;
  }

  static int toCents(double value) => (value * 100).round();

  static double fromCents(int cents) => cents / 100.0;

  static String formatPeso(double value) {
    final parts = value.toStringAsFixed(2).split('.');
    final integerPart = parts[0].replaceAllMapped(
      RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
      (match) => '${match[1]},',
    );
    return '₱$integerPart.${parts[1]}';
  }

  /// Generates a cryptographically random per-submission idempotency key.
  static String generateIdempotencyKey() {
    final buffer = StringBuffer('rep_');
    for (var i = 0; i < 16; i++) {
      buffer.write(_secureRandom.nextInt(256).toRadixString(16).padLeft(2, '0'));
    }
    return buffer.toString();
  }
}

enum ClaseccoRateType { annual, quincena, monthly, monthlyUpfront, flat }

class ClaseccoLoanRule {
  final String key;
  final String label;
  final ClaseccoRateType rateType;
  final double rateValue;
  final double monthlyRate;
  final bool upfrontInterest;
  final int notarialFeeCents;
  final double serviceFeeRate;
  final int serviceFeeMinCents;
  final double shareDeductionRate;
  final double savingsDeductionRate;
  final int savingsDeductionFixedCents;
  final double lpfRate;
  final int lpfMinCents;
  final String lpfNote;
  final int requiredShareMinCents;
  final double requiredShareRatio;
  final int requiredSavingsCents;
  final double latePenaltyMonthly;
  final int requiredCoMakers;
  final List<int> allowedTermsMonths;
  final List<double> quickAmounts;
  final String rateLabel;
  final String releaseRule;
  final String renewalRule;

  const ClaseccoLoanRule({
    required this.key,
    required this.label,
    required this.rateType,
    required this.rateValue,
    required this.monthlyRate,
    required this.upfrontInterest,
    required this.notarialFeeCents,
    required this.serviceFeeRate,
    required this.serviceFeeMinCents,
    required this.shareDeductionRate,
    required this.savingsDeductionRate,
    required this.savingsDeductionFixedCents,
    required this.lpfRate,
    required this.lpfMinCents,
    required this.lpfNote,
    required this.requiredShareMinCents,
    required this.requiredShareRatio,
    required this.requiredSavingsCents,
    required this.latePenaltyMonthly,
    required this.requiredCoMakers,
    required this.allowedTermsMonths,
    required this.quickAmounts,
    required this.rateLabel,
    required this.releaseRule,
    required this.renewalRule,
  });

  double requiredShareFor(double principal) =>
      max(requiredShareMinCents / 100.0, principal * requiredShareRatio);

  double get requiredSavings => requiredSavingsCents / 100.0;
}

class ClaseccoLoanComputation {
  final ClaseccoLoanRule rule;
  final double principal;
  final int termMonths;
  final int termQuincenas;
  final double previousLoanBalance;
  final double upfrontInterestDeduction;
  final double notarialFee;
  final double serviceFee;
  final double shareDeduction;
  final double savingsDeduction;
  final double lpfDeduction;
  final double totalDeduction;
  final double netProceeds;
  final double totalInterest;
  final double amortizedInterest;
  final double totalPayableAmount;
  final double principalPerMonth;
  final double interestPerMonth;
  final double monthlyShare;
  final double monthlySavings;
  final double loanOnlyPerMonth;
  final double totalPayablePerMonth;
  final double loanOnlyPerQuincena;
  final double totalPayablePerQuincena;

  const ClaseccoLoanComputation({
    required this.rule,
    required this.principal,
    required this.termMonths,
    required this.termQuincenas,
    required this.previousLoanBalance,
    required this.upfrontInterestDeduction,
    required this.notarialFee,
    required this.serviceFee,
    required this.shareDeduction,
    required this.savingsDeduction,
    required this.lpfDeduction,
    required this.totalDeduction,
    required this.netProceeds,
    required this.totalInterest,
    required this.amortizedInterest,
    required this.totalPayableAmount,
    required this.principalPerMonth,
    required this.interestPerMonth,
    required this.monthlyShare,
    required this.monthlySavings,
    required this.loanOnlyPerMonth,
    required this.totalPayablePerMonth,
    required this.loanOnlyPerQuincena,
    required this.totalPayablePerQuincena,
  });
}

class ClaseccoLoanCalculator {
  const ClaseccoLoanCalculator._();

  static ClaseccoLoanRule resolveRule(
    String productName, {
    double fallbackMonthlyRate = 0.02,
    int maxTermMonths = 60,
  }) {
    final normalized = productName.toLowerCase();
    if (normalized.contains('long')) {
      return const ClaseccoLoanRule(
        key: 'long_term',
        label: 'Long Term Loan',
        rateType: ClaseccoRateType.annual,
        rateValue: 0.12,
        monthlyRate: 0.01,
        upfrontInterest: false,
        notarialFeeCents: 20000,
        serviceFeeRate: 0.03,
        serviceFeeMinCents: 0,
        shareDeductionRate: 0.02,
        savingsDeductionRate: 0.01,
        savingsDeductionFixedCents: 10000,
        lpfRate: 0.01,
        lpfMinCents: 10000,
        lpfNote: '1CISP / LPF (est. 1%, min ₱100)',
        requiredShareMinCents: 0,
        requiredShareRatio: 0.30,
        requiredSavingsCents: 200000,
        latePenaltyMonthly: 0.01,
        requiredCoMakers: 2,
        allowedTermsMonths: [12, 24, 36, 48, 60],
        quickAmounts: [50000, 150000, 300000, 500000],
        rateLabel: '12% per annum (1%/month)',
        releaseRule: 'Official Cooperative Check (Mon–Fri, 9:00 AM–2:00 PM)',
        renewalRule: 'After 6 months and 6 months paid amortization',
      );
    }
    if (normalized.contains('short')) {
      return const ClaseccoLoanRule(
        key: 'short_term',
        label: 'Short Term Loan',
        rateType: ClaseccoRateType.quincena,
        rateValue: 0.015,
        monthlyRate: 0.03,
        upfrontInterest: false,
        notarialFeeCents: 0,
        serviceFeeRate: 0.02,
        serviceFeeMinCents: 10000,
        shareDeductionRate: 0.02,
        savingsDeductionRate: 0.01,
        savingsDeductionFixedCents: 10000,
        lpfRate: 0.01,
        lpfMinCents: 10000,
        lpfNote: '1% LPF (min ₱100)',
        requiredShareMinCents: 500000,
        requiredShareRatio: 0,
        requiredSavingsCents: 200000,
        latePenaltyMonthly: 0.02,
        requiredCoMakers: 1,
        allowedTermsMonths: [1, 2, 3, 6, 9, 11],
        quickAmounts: [10000, 20000, 50000, 100000],
        rateLabel: '1.5% per quincena (3%/month)',
        releaseRule: 'Official Cooperative Check (Mon–Fri, 9:00 AM–2:00 PM)',
        renewalRule: '50% of total repayments (JO/Non-LGU)',
      );
    }
    if (normalized.contains('benefit') || normalized.contains('bonus')) {
      return const ClaseccoLoanRule(
        key: 'employees_benefits',
        label: 'Employees Benefits Loan',
        rateType: ClaseccoRateType.monthlyUpfront,
        rateValue: 0.02,
        monthlyRate: 0.02,
        upfrontInterest: true,
        notarialFeeCents: 0,
        serviceFeeRate: 0.02,
        serviceFeeMinCents: 10000,
        shareDeductionRate: 0.02,
        savingsDeductionRate: 0.01,
        savingsDeductionFixedCents: 10000,
        lpfRate: 0.01,
        lpfMinCents: 10000,
        lpfNote: '1% LPF (min ₱100)',
        requiredShareMinCents: 1000000,
        requiredShareRatio: 0,
        requiredSavingsCents: 200000,
        latePenaltyMonthly: 0.02,
        requiredCoMakers: 0,
        allowedTermsMonths: [1, 2, 3, 6],
        quickAmounts: [10000, 15000, 30000, 50000],
        rateLabel: '2% per month (deducted upfront from proceeds)',
        releaseRule: 'Official Cooperative Check upon benefit eligibility',
        renewalRule: 'Upon release of employee benefits (1 mo default window)',
      );
    }
    if (normalized.contains('travel')) {
      return const ClaseccoLoanRule(
        key: 'travel',
        label: 'Travel Loan',
        rateType: ClaseccoRateType.monthly,
        rateValue: 0.02,
        monthlyRate: 0.02,
        upfrontInterest: false,
        notarialFeeCents: 0,
        serviceFeeRate: 0,
        serviceFeeMinCents: 0,
        shareDeductionRate: 0,
        savingsDeductionRate: 0,
        savingsDeductionFixedCents: 0,
        lpfRate: 0.01,
        lpfMinCents: 10000,
        lpfNote: '1% LPF (min ₱100)',
        requiredShareMinCents: 1000000,
        requiredShareRatio: 0,
        requiredSavingsCents: 200000,
        latePenaltyMonthly: 0.02,
        requiredCoMakers: 1,
        allowedTermsMonths: [3, 6],
        quickAmounts: [20000, 30000, 40000, 50000],
        rateLabel: '2% per month (Valid Passport required)',
        releaseRule: 'Official Cooperative Check (Mon–Fri, 9:00 AM–2:00 PM)',
        renewalRule: '1 month after due date settlement',
      );
    }
    if (normalized.contains('petty')) {
      return const ClaseccoLoanRule(
        key: 'petty_cash',
        label: 'Petty Cash',
        rateType: ClaseccoRateType.flat,
        rateValue: 0.05,
        monthlyRate: 0.05,
        upfrontInterest: false,
        notarialFeeCents: 0,
        serviceFeeRate: 0,
        serviceFeeMinCents: 0,
        shareDeductionRate: 0,
        savingsDeductionRate: 0,
        savingsDeductionFixedCents: 0,
        lpfRate: 0,
        lpfMinCents: 0,
        lpfNote: 'None',
        requiredShareMinCents: 500000,
        requiredShareRatio: 0,
        requiredSavingsCents: 200000,
        latePenaltyMonthly: 0.02,
        requiredCoMakers: 0,
        allowedTermsMonths: [1],
        quickAmounts: [1000, 2000],
        rateLabel: '5% (1-month term, zero upfront deductions)',
        releaseRule: 'Official Cooperative Check (₱1,000 JO / ₱2,000 Regular)',
        renewalRule: 'After full settlement (1 month term)',
      );
    }

    final rate = fallbackMonthlyRate > 0 ? fallbackMonthlyRate : 0.02;
    final defaultTerms = [1, 3, 6, 12]
        .where((t) => t <= maxTermMonths)
        .toList();
    return ClaseccoLoanRule(
      key: 'standard',
      label: productName,
      rateType: ClaseccoRateType.monthly,
      rateValue: rate,
      monthlyRate: rate,
      upfrontInterest: false,
      notarialFeeCents: 0,
      serviceFeeRate: 0.02,
      serviceFeeMinCents: 10000,
      shareDeductionRate: 0.02,
      savingsDeductionRate: 0.01,
      savingsDeductionFixedCents: 10000,
      lpfRate: 0.01,
      lpfMinCents: 10000,
      lpfNote: '1% LPF (min ₱100)',
      requiredShareMinCents: 100000,
      requiredShareRatio: 0,
      requiredSavingsCents: 200000,
      latePenaltyMonthly: 0.02,
      requiredCoMakers: 1,
      allowedTermsMonths: defaultTerms.isEmpty ? [maxTermMonths] : defaultTerms,
      quickAmounts: const [],
      rateLabel: '${(rate * 100).toStringAsFixed(1)}% per month',
      releaseRule: 'Official Cooperative Check',
      renewalRule: 'Per cooperative policy',
    );
  }

  static ClaseccoLoanComputation computeLoan({
    required String productName,
    required double loanAmount,
    required int termMonths,
    double fallbackMonthlyRate = 0.02,
    double previousLoanBalance = 0,
    double monthlyShare = ClaseccoPolicyConstants.monthlyShareBuildup,
    double monthlySavings = ClaseccoPolicyConstants.monthlySavingsBuildup,
  }) {
    final rule = resolveRule(
      productName,
      fallbackMonthlyRate: fallbackMonthlyRate,
      maxTermMonths: termMonths,
    );
    final amountCents = max(0, (loanAmount * 100).round());
    final term = max(1, termMonths);
    final quincenas = term * 2;
    final prevLoanCents = max(0, (previousLoanBalance * 100).round());

    final totalInterestCents = switch (rule.rateType) {
      ClaseccoRateType.annual =>
        (amountCents * rule.rateValue * (term / 12.0)).round(),
      ClaseccoRateType.quincena =>
        (amountCents * rule.rateValue * quincenas).round(),
      ClaseccoRateType.flat => (amountCents * rule.rateValue).round(),
      ClaseccoRateType.monthly ||
      ClaseccoRateType.monthlyUpfront =>
        (amountCents * rule.rateValue * term).round(),
    };

    final upfrontInterestCents = rule.upfrontInterest ? totalInterestCents : 0;
    final amortizedInterestCents = rule.upfrontInterest ? 0 : totalInterestCents;

    final notarialFeeCents = rule.notarialFeeCents;
    final serviceFeeCents = rule.serviceFeeRate > 0
        ? max(
            (amountCents * rule.serviceFeeRate).round(),
            rule.serviceFeeMinCents,
          )
        : 0;
    final shareDeductionCents = rule.shareDeductionRate > 0
        ? (amountCents * rule.shareDeductionRate).round()
        : 0;
    final savingsDeductionCents =
        (rule.savingsDeductionRate > 0 || rule.savingsDeductionFixedCents > 0)
            ? (amountCents * rule.savingsDeductionRate).round() +
                rule.savingsDeductionFixedCents
            : 0;
    final lpfDeductionCents = rule.lpfRate > 0
        ? max((amountCents * rule.lpfRate).round(), rule.lpfMinCents)
        : 0;

    final totalDeductionCents = prevLoanCents +
        upfrontInterestCents +
        notarialFeeCents +
        serviceFeeCents +
        shareDeductionCents +
        savingsDeductionCents +
        lpfDeductionCents;

    final netProceedsCents = max(amountCents - totalDeductionCents, 0);
    final totalPayableCents = amountCents + amortizedInterestCents;

    final monthlyShareCents = max(0, (monthlyShare * 100).round());
    final monthlySavingsCents = max(0, (monthlySavings * 100).round());

    final principalPerMonthCents = (amountCents / term).round();
    final interestPerMonthCents = (amortizedInterestCents / term).round();
    final loanOnlyPerMonthCents = (totalPayableCents / term).round();
    final totalPayablePerMonthCents =
        loanOnlyPerMonthCents + monthlyShareCents + monthlySavingsCents;
    final loanOnlyPerQuincenaCents = (totalPayableCents / quincenas).round();
    final totalPayablePerQuincenaCents =
        (totalPayablePerMonthCents / 2).round();

    return ClaseccoLoanComputation(
      rule: rule,
      principal: amountCents / 100.0,
      termMonths: term,
      termQuincenas: quincenas,
      previousLoanBalance: prevLoanCents / 100.0,
      upfrontInterestDeduction: upfrontInterestCents / 100.0,
      notarialFee: notarialFeeCents / 100.0,
      serviceFee: serviceFeeCents / 100.0,
      shareDeduction: shareDeductionCents / 100.0,
      savingsDeduction: savingsDeductionCents / 100.0,
      lpfDeduction: lpfDeductionCents / 100.0,
      totalDeduction: totalDeductionCents / 100.0,
      netProceeds: netProceedsCents / 100.0,
      totalInterest: totalInterestCents / 100.0,
      amortizedInterest: amortizedInterestCents / 100.0,
      totalPayableAmount: totalPayableCents / 100.0,
      principalPerMonth: principalPerMonthCents / 100.0,
      interestPerMonth: interestPerMonthCents / 100.0,
      monthlyShare: monthlyShareCents / 100.0,
      monthlySavings: monthlySavingsCents / 100.0,
      loanOnlyPerMonth: loanOnlyPerMonthCents / 100.0,
      totalPayablePerMonth: totalPayablePerMonthCents / 100.0,
      loanOnlyPerQuincena: loanOnlyPerQuincenaCents / 100.0,
      totalPayablePerQuincena: totalPayablePerQuincenaCents / 100.0,
    );
  }
}

class ClaseccoPolicyCardItem {
  final String id;
  final String badge;
  final String title;
  final String highlightValue;
  final String subtitle;
  final List<String> bullets;
  final List<String> fullDetails;
  final Color accentColor;
  final IconData icon;

  const ClaseccoPolicyCardItem({
    required this.id,
    required this.badge,
    required this.title,
    required this.highlightValue,
    required this.subtitle,
    required this.bullets,
    required this.fullDetails,
    required this.accentColor,
    required this.icon,
  });
}

class ClaseccoPolicyDirectory {
  const ClaseccoPolicyDirectory._();

  static List<ClaseccoPolicyCardItem> memberPolicyCards({
    required double savingsBalance,
    required double shareCapital,
  }) {
    final meetsSavings =
        savingsBalance >= ClaseccoPolicyConstants.minMaintainingSavings;
    return [
      ClaseccoPolicyCardItem(
        id: 'member_assistance',
        badge: meetsSavings ? 'BENEFITS ACTIVE' : 'MAINTAIN ₱2K SAVINGS',
        title: 'Death & Hospitalization Aid',
        highlightValue: '₱30,000 / ₱5,000',
        subtitle: meetsSavings
            ? 'Your savings (${ClaseccoSecurity.formatPeso(savingsBalance)}) qualifies for 2026 aid'
            : 'Keep ₱2,000.00 savings to activate Death & Hospitalization Aid',
        bullets: const [
          'Death Aid: ₱30,000 (Member) / ₱20,000 (Immediate Family)',
          'Hospitalization (1x/yr): ₱2k (1-2d), ₱3k (3-4d), ₱5k (5+ days)',
        ],
        fullDetails: const [
          'Member Loss Death Assistance: ₱30,000.00 cash benefit.',
          'Immediate Family Loss (spouse, common-law partner, children, parents): ₱20,000.00.',
          'Hospitalization Aid (once/year): ₱2,000 (1–2 days), ₱3,000 (3–4 days), ₱5,000 (5+ days) upon initial billing submission.',
          'Requirement: At least ₱2,000.00 maintaining savings balance.',
          'Member Solidarity Contribution: ₱50.00 per death claim and ₱20.00 per hospitalization claim deducted from savings.',
        ],
        accentColor: const Color(0xFF007A5E),
        icon: Icons.health_and_safety_outlined,
      ),
      const ClaseccoPolicyCardItem(
        id: 'member_credit_lpf',
        badge: 'CREDIT & LPF 2026',
        title: 'Loan Windows & LPF Shield',
        highlightValue: '5 Days Grace',
        subtitle: 'Official Cooperative Check release (Mon–Fri, 9 AM–2 PM)',
        bullets: [
          'Long Term: 12%/yr (1-5 yrs) • Short Term: 1.5%/quincena',
          'LPF Debt Shield: Loan Balance - Share - Savings = Paid by LPF',
        ],
        fullDetails: [
          'Long Term Loan: ₱50,000–₱500,000 at 12%/annum (1–5 years), 30% share capital required, 2 co-makers (or 0 if Share+Savings >= Loan).',
          'Short Term Loan: 1.5%/quincena (3%/mo), ₱5,000+ share required.',
          'Employees Benefits Loan: 2%/mo deducted upfront from proceeds, ₱10,000+ share.',
          'Travel Loan: ₱20,000–₱50,000, 2%/mo, 6 months, Valid Passport required.',
          'Petty Cash: ₱1,000 (JO) / ₱2,000 (Regular), 1 month, 5%, zero upfront deductions.',
          'Disbursement Rule: Official Cooperative Check only; direct cash release is prohibited.',
          'Grace Period: 5 days. 15+ days past due places account on hold and blocks new loan applications.',
        ],
        accentColor: Color(0xFF1D4ED8),
        icon: Icons.verified_user_outlined,
      ),
      ClaseccoPolicyCardItem(
        id: 'member_share_savings',
        badge: 'SHARE & SAVINGS',
        title: 'Dividends & 3% Interest',
        highlightValue: '${ClaseccoSecurity.formatPeso(shareCapital)} Share',
        subtitle: 'Annual dividend on share capital + 3%/yr savings interest',
        bullets: const [
          'Maintaining Savings: ₱2,000.00 (earns 3% interest/annum)',
          'Below ₱5k share / ₱2k savings: 50% patronage auto-build',
        ],
        fullDetails: const [
          'Initial Share Capital: ₱1,000.00 (10 shares @ ₱100/share); Initial Savings >= ₱500.00.',
          'Subscribed Capital Mobilization: At least ₱200.00 monthly deposit if below subscribed share.',
          'Good Standing: At least 1 deposit transaction in the previous CY, updated loan repayments, and General Assembly attendance (1 in 3 years).',
          'Patronage & Dividend Allocation: 50% goes to Share Capital if below ₱5,000; below ₱2,000 savings is replenished first; past-due loans are settled first.',
          'Encumbrance: All share capital and savings are encumbered to borrower & co-maker active loans until fully paid.',
        ],
        accentColor: const Color(0xFF6D28D9),
        icon: Icons.savings_outlined,
      ),
      const ClaseccoPolicyCardItem(
        id: 'member_collection',
        badge: 'PAST DUE POLICY',
        title: 'Timely Payment Protection',
        highlightValue: 'Day 15 Hold',
        subtitle: 'Avoid late fees & co-maker deductions with on-time posting',
        bullets: [
          'Day 6+: 1%/mo (Long Term) or 2%/mo (other loans) late fee',
          'Day 90+: Share/savings charge-off & automatic dismembership',
        ],
        fullDetails: [
          'Day 1: Friendly reminder & similar loan window suspended.',
          'Day 6–90: Late fee (1%/mo Long Term, 2%/mo others) applied monthly up to 3 months.',
          'Day 15+: Account placed on hold; further loan applications blocked; co-maker deductions (5% min ₱200 from loans, 25% max ₱1,000 from dividends).',
          'Day 31: Restructuring, partial payment, or deferral negotiation options.',
          'Day 90: Charge-off to share & savings deposit and automatic dismembership.',
          'RA 10173 (Data Privacy): Cooperative collectors are prohibited from public shaming or contacting personal phone contacts.',
        ],
        accentColor: Color(0xFFB45309),
        icon: Icons.gavel_outlined,
      ),
    ];
  }

  static List<ClaseccoPolicyCardItem> employeePolicyCards({String? roleTitle}) {
    final roleLabel = roleTitle?.trim().isNotEmpty == true
        ? roleTitle!.trim()
        : 'CLASECCO Staff';
    return [
      ClaseccoPolicyCardItem(
        id: 'emp_controls',
        badge: 'OPERATION POLICY 2026',
        title: 'Internal Controls & Treasury',
        highlightValue: 'Check-Only Release',
        subtitle: 'Mandatory safeguards for $roleLabel operations',
        bullets: const [
          'Daily cash deposits reconciled & deposited by 2:30 PM',
          'Direct cash loan release prohibited; Official Check only',
        ],
        fullDetails: const [
          'Segregation of Duties: Cash handling, bank reconciliation, and bookkeeping records must be handled by separate officers.',
          'Official Cooperative Check Only: All loan proceeds & disbursements must be via Cooperative Check (Mon–Fri, 9:00 AM–2:00 PM).',
          'Banking Cutoff: Daily cash collections must be reconciled and deposited no later than 2:30 PM.',
          'Procurement Limit: Manager authority up to ₱50,000.00; purchases above ₱50,000 require BOD approval + 3 competitive bids.',
          'Office Hours: Monday–Saturday, 8:00 AM–12:00 NN and 1:00 PM–5:00 PM.',
        ],
        accentColor: const Color(0xFF007A5E),
        icon: Icons.account_balance_outlined,
      ),
      const ClaseccoPolicyCardItem(
        id: 'emp_compensation',
        badge: 'EMPLOYEE POLICY',
        title: 'Roles, Benefits & 5-Day SIL',
        highlightValue: '6-Mo Probation',
        subtitle: 'Compensation bands, statutory premiums & leave entitlements',
        bullets: [
          'Loan Officer (SG-1 Regular): SSS, Pag-IBIG, PhilHealth + 5d SIL',
          'Account Clerk: ₱11k/mo (₱500/day) • Bookkeeper: ₱3k/mo + SSS',
        ],
        fullDetails: [
          'Manager (Part-time): 5% gross collection performance pay, SSS, ₱600/mo load allowance, Midyear Bonus, 1 mo/yr separation pay.',
          'Loan Officer (Salary Grade 1, Regular): SSS, Pag-IBIG, PhilHealth premiums + 5 days paid Service Incentive Leave (SIL).',
          'Account Clerk (Casual): ₱11,000.00/month (₱500/day).',
          'Bookkeeper (Part-time): ₱3,000.00/month + SSS premiums.',
          'Resignation Notice: Minimum 2 months written notice + exit interview + return of all cooperative property.',
        ],
        accentColor: Color(0xFF1D4ED8),
        icon: Icons.badge_outlined,
      ),
      const ClaseccoPolicyCardItem(
        id: 'emp_allowances',
        badge: 'ALLOWANCES & HR',
        title: 'Field Travel & Discipline Rules',
        highlightValue: '₱600/Day Travel',
        subtitle: 'Reimbursement documentation & progressive discipline standards',
        bullets: [
          'Travel: ₱600/day + fuel w/ Mileage Log & Cert of Appearance',
          'Gross Misconduct (fraud/breach) leads to immediate dismissal',
        ],
        fullDetails: [
          'Travel & Mileage: ₱600.00/day + transportation/fuel with detailed expense report, mileage/itinerary log, and Certificate of Appearance.',
          'Meal Per Diem: Fixed cooperative per diem or receipted actuals for approved overnight travel.',
          'Professional Development: Requires pre-approval and 1-year post-training service commitment.',
          'Progressive Discipline: (1) Verbal Warning -> (2) Written Warning -> (3) Final Warning / Suspension -> (4) Termination.',
          'Immediate Dismissal (Gross Misconduct): Theft, fraud, misuse of funds, violence/harassment, breach of confidentiality, or on-duty intoxication.',
        ],
        accentColor: Color(0xFF6D28D9),
        icon: Icons.directions_car_outlined,
      ),
      const ClaseccoPolicyCardItem(
        id: 'emp_compliance',
        badge: 'COLLECTION & PRIVACY',
        title: 'RA 10173 & Collection Escalation',
        highlightValue: 'Day 1 → Day 365',
        subtitle: 'Ethical debt collection & daily encrypted backup mandate',
        bullets: [
          'Day 1 Reminder → Day 16/31/46 Notices → Day 90 Charge-Off',
          'RA 10173 Data Privacy: Zero public shaming; daily backups',
        ],
        fullDetails: [
          'Day 1: Friendly reminder & suspension of similar loan service.',
          'Day 16 & 31: 1st & 2nd Formal Notice + Restructuring, Partial Payment, or Deferral negotiation.',
          'Day 46 & 61: Final Demand Letter & Credit Committee Mediation.',
          'Day 90 & 105: Share/savings charge-off, dismembership, Barangay/Small Claims legal action.',
          'Day 365: BOD-approved bad debt write-off (reactivation only upon full payment).',
          'Data Security: Encrypted storage, access controls, daily off-site backups, and strict RA 10173 compliance.',
        ],
        accentColor: Color(0xFFB45309),
        icon: Icons.security_outlined,
      ),
    ];
  }
}
