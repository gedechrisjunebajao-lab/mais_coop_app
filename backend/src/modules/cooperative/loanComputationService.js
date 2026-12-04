/**
 * CLAVERIA SERVANTS CREDIT COOPERATIVE (CLASECCO)
 * Authoritative Loan Computation & Billing Engine
 * Aligned with FINAL POLICY 2026.docx, LOAN COMPUTATION .xlsx, and EXAMPLE OF BILLING .xlsx
 * Uses integer cents exclusively to eliminate floating-point drift.
 */

const POLICY_CONSTANTS = Object.freeze({
  MIN_SAVINGS_BALANCE: 2000,
  INITIAL_SHARE_CAPITAL: 1000,
  GRACE_PERIOD_DAYS: 5,
  PAST_DUE_HOLD_DAYS: 15,
  MONTHLY_SHARE_BUILDUP: 100,
  MONTHLY_SAVINGS_BUILDUP: 100,
  NOTARIAL_FEE: 200,
  DEATH_AID_CONTRIBUTION: 50,
  HOSPITALIZATION_AID_CONTRIBUTION: 20,
});

function toCentsStrict(value) {
  if (value === null || value === undefined) return null;
  const raw = typeof value === 'string' ? value.trim() : String(value);
  if (!raw || !/^\d+(\.\d{1,2})?$/.test(raw)) {
    return null;
  }
  const parsed = Number(raw);
  const cents = Math.round(parsed * 100);
  if (!Number.isSafeInteger(cents) || cents < 0) return null;
  return cents;
}

function centsToDecimalString(cents) {
  return (Math.max(0, Math.round(cents)) / 100).toFixed(2);
}

function centsToNumber(cents) {
  return Math.round(cents) / 100;
}

function resolveProductPolicy(productName = '', fallbackRate = 0.02) {
  const normalized = String(productName || '').toLowerCase();
  if (normalized.includes('long')) {
    return {
      key: 'long_term',
      label: 'Long Term Loan',
      rateType: 'annual',
      annualRate: 0.12,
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
      lpfNote: '1CISP / LPF computation',
      requiredShareMinCents: 0,
      requiredShareRatio: 0.30,
      requiredSavingsCents: 200000,
      latePenaltyRateMonthly: 0.01,
      requiredCoMakers: 2,
      allowedTerms: [12, 24, 36, 48, 60],
    };
  }
  if (normalized.includes('short')) {
    return {
      key: 'short_term',
      label: 'Short Term Loan',
      rateType: 'quincena',
      quincenaRate: 0.015,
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
      lpfNote: '1% LPF (min ₱100.00)',
      requiredShareMinCents: 500000,
      requiredShareRatio: 0,
      requiredSavingsCents: 200000,
      latePenaltyRateMonthly: 0.02,
      requiredCoMakers: 1,
      allowedTerms: [1, 2, 3, 6, 9, 11, 12],
    };
  }
  if (normalized.includes('benefit') || normalized.includes('bonus')) {
    return {
      key: 'employees_benefits',
      label: 'Employees Benefits Loan',
      rateType: 'monthly_upfront',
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
      lpfNote: '1% LPF (min ₱100.00)',
      requiredShareMinCents: 1000000,
      requiredShareRatio: 0,
      requiredSavingsCents: 200000,
      latePenaltyRateMonthly: 0.02,
      requiredCoMakers: 0,
      allowedTerms: [1, 2, 3, 6],
    };
  }
  if (normalized.includes('travel')) {
    return {
      key: 'travel',
      label: 'Travel Loan',
      rateType: 'monthly',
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
      lpfNote: '1% LPF (min ₱100.00)',
      requiredShareMinCents: 1000000,
      requiredShareRatio: 0,
      requiredSavingsCents: 200000,
      latePenaltyRateMonthly: 0.02,
      requiredCoMakers: 1,
      allowedTerms: [3, 6],
    };
  }
  if (normalized.includes('petty')) {
    return {
      key: 'petty_cash',
      label: 'Petty Cash',
      rateType: 'flat',
      flatRate: 0.05,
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
      latePenaltyRateMonthly: 0.02,
      requiredCoMakers: 0,
      allowedTerms: [1],
    };
  }
  const rate = Number(fallbackRate) > 0 ? Number(fallbackRate) : 0.02;
  return {
    key: 'standard',
    label: productName || 'Cooperative Loan',
    rateType: 'monthly',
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
    lpfNote: '1% LPF (min ₱100.00)',
    requiredShareMinCents: 100000,
    requiredShareRatio: 0,
    requiredSavingsCents: 200000,
    latePenaltyRateMonthly: 0.02,
    requiredCoMakers: 1,
    allowedTerms: [1, 3, 6, 12],
  };
}

function computeClaseccoLoan({
  productName = '',
  loanAmount = 0,
  termMonths = 12,
  interestRate = 0.02,
  previousPrincipal = 0,
  previousInterest = 0,
  previousPenalty = 0,
  monthlyShare = POLICY_CONSTANTS.MONTHLY_SHARE_BUILDUP,
  monthlySavings = POLICY_CONSTANTS.MONTHLY_SAVINGS_BUILDUP,
}) {
  const policy = resolveProductPolicy(productName, interestRate);
  const amountCents = Math.max(0, Math.round((Number(loanAmount) || 0) * 100));
  const term = Math.max(1, Math.trunc(Number(termMonths) || 1));
  const quincenas = term * 2;

  const prevPrincipalCents = Math.max(0, Math.round((Number(previousPrincipal) || 0) * 100));
  const prevInterestCents = Math.max(0, Math.round((Number(previousInterest) || 0) * 100));
  const prevPenaltyCents = Math.max(0, Math.round((Number(previousPenalty) || 0) * 100));
  const prevLoanTotalCents = prevPrincipalCents + prevInterestCents + prevPenaltyCents;

  // Interest calculation per policy & LOAN COMPUTATION .xlsx
  let totalInterestCents = 0;
  if (policy.rateType === 'annual') {
    totalInterestCents = Math.round(amountCents * policy.annualRate * (term / 12));
  } else if (policy.rateType === 'quincena') {
    totalInterestCents = Math.round(amountCents * policy.quincenaRate * quincenas);
  } else if (policy.rateType === 'flat') {
    totalInterestCents = Math.round(amountCents * policy.flatRate);
  } else {
    totalInterestCents = Math.round(amountCents * policy.monthlyRate * term);
  }

  const upfrontInterestCents = policy.upfrontInterest ? totalInterestCents : 0;
  const amortizedInterestCents = policy.upfrontInterest ? 0 : totalInterestCents;

  const notarialFeeCents = policy.notarialFeeCents;
  const serviceFeeCents = policy.serviceFeeRate > 0
    ? Math.max(Math.round(amountCents * policy.serviceFeeRate), policy.serviceFeeMinCents)
    : 0;
  const shareDeductionCents = policy.shareDeductionRate > 0
    ? Math.round(amountCents * policy.shareDeductionRate)
    : 0;
  const savingsDeductionCents = (policy.savingsDeductionRate > 0 || policy.savingsDeductionFixedCents > 0)
    ? Math.round(amountCents * policy.savingsDeductionRate) + policy.savingsDeductionFixedCents
    : 0;
  const lpfDeductionCents = policy.lpfRate > 0
    ? Math.max(Math.round(amountCents * policy.lpfRate), policy.lpfMinCents)
    : 0;

  const totalDeductionCents =
    prevLoanTotalCents +
    upfrontInterestCents +
    notarialFeeCents +
    serviceFeeCents +
    shareDeductionCents +
    savingsDeductionCents +
    lpfDeductionCents;

  const netAmountCents = Math.max(amountCents - totalDeductionCents, 0);
  const totalPayableAmountCents = amountCents + amortizedInterestCents;

  const monthlyShareCents = Math.max(0, Math.round((Number(monthlyShare) || 0) * 100));
  const monthlySavingsCents = Math.max(0, Math.round((Number(monthlySavings) || 0) * 100));

  const principalPerMonthCents = Math.round(amountCents / term);
  const interestPerMonthCents = Math.round(amortizedInterestCents / term);
  const loanOnlyPerMonthCents = Math.round(totalPayableAmountCents / term);
  const totalPayablePerMonthCents = loanOnlyPerMonthCents + monthlyShareCents + monthlySavingsCents;
  const loanOnlyPerQuincenaCents = Math.round(totalPayableAmountCents / quincenas);
  const totalPayablePerQuincenaCents = Math.round(totalPayablePerMonthCents / 2);

  return {
    policyKey: policy.key,
    productLabel: policy.label,
    upfrontInterest: policy.upfrontInterest,
    loanAmount: centsToDecimalString(amountCents),
    previousLoanBalance: centsToDecimalString(prevLoanTotalCents),
    upfrontInterestDeduction: centsToDecimalString(upfrontInterestCents),
    notarialFee: centsToDecimalString(notarialFeeCents),
    serviceFee: centsToDecimalString(serviceFeeCents),
    shareDeduction: centsToDecimalString(shareDeductionCents),
    savingsDeduction: centsToDecimalString(savingsDeductionCents),
    lpfDeduction: centsToDecimalString(lpfDeductionCents),
    totalDeduction: centsToDecimalString(totalDeductionCents),
    netAmount: centsToDecimalString(netAmountCents),
    termMonths: term,
    termQuincenas: quincenas,
    interestRatePerMonth: policy.monthlyRate,
    principalPerMonth: centsToDecimalString(principalPerMonthCents),
    interestPerMonth: centsToDecimalString(interestPerMonthCents),
    totalInterest: centsToDecimalString(totalInterestCents),
    amortizedInterest: centsToDecimalString(amortizedInterestCents),
    totalPayableAmount: centsToDecimalString(totalPayableAmountCents),
    share: centsToDecimalString(monthlyShareCents),
    savings: centsToDecimalString(monthlySavingsCents),
    loanOnlyPerMonth: centsToDecimalString(loanOnlyPerMonthCents),
    totalPayablePerMonth: centsToDecimalString(totalPayablePerMonthCents),
    loanOnlyPerQuincena: centsToDecimalString(loanOnlyPerQuincenaCents),
    totalPayablePerQuincena: centsToDecimalString(totalPayablePerQuincenaCents),
    latePenaltyRateMonthly: policy.latePenaltyRateMonthly,
    gracePeriodDays: POLICY_CONSTANTS.GRACE_PERIOD_DAYS,
    requiredShareCapital: centsToDecimalString(
      Math.max(policy.requiredShareMinCents, Math.round(amountCents * policy.requiredShareRatio)),
    ),
    requiredSavings: centsToDecimalString(policy.requiredSavingsCents),
    requiredCoMakers: policy.requiredCoMakers,
    // Cents fields for atomic server persistence
    _cents: {
      amountCents,
      totalInterestCents,
      amortizedInterestCents,
      totalDeductionCents,
      netAmountCents,
      totalPayableAmountCents,
      loanOnlyPerMonthCents,
      totalPayablePerMonthCents,
    },
  };
}

function calculateLoanComputation(params) {
  return computeClaseccoLoan({
    ...params,
    interestRate: params.interestRatePerMonth ?? params.interestRate ?? 0.02,
  });
}

module.exports = {
  POLICY_CONSTANTS,
  calculateLoanComputation,
  centsToDecimalString,
  centsToNumber,
  computeClaseccoLoan,
  resolveProductPolicy,
  toCentsStrict,
};
