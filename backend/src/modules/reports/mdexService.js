const Account = require('../users/Account');
const JournalEntry = require('../accounting/JournalEntry');
const Loan = require('../loans/Loan');
const Transaction = require('../payments/Transaction');
const User = require('../users/User');
const { summarizeTrialBalanceByType } = require('../accounting/accountingService');
const { getLoanPortfolioAnalysis } = require('../loans/lpatService');
const { getLoanAgingReport } = require('../loans/ladcService');
const { getBillingAndCollectionMonitor } = require('../loans/loanBillingAndCollectionMonitorService');
const { toCentsStrict, centsToNumber } = require('../cooperative/loanComputationService');

class MdexError extends Error {
  constructor(statusCode, message) {
    super(message);
    this.name = 'MdexError';
    this.statusCode = statusCode;
  }
}

const PENDING_APPLICATION_STATUSES = Object.freeze([
  'Submitted',
  'Pending Review',
  'Under Evaluation',
  'For Verification',
  'For Pre-Audit',
  'For Final Approval',
]);
const UNPOSTED_JOURNAL_STATUSES = Object.freeze([
  'Draft',
  'For Verification',
  'Verified',
  'For Approval',
  'Approved',
]);
const PENDING_VOUCHER_STATUSES = Object.freeze(['Pending', 'For Verification']);

function getDependencies(dependencies = {}) {
  return {
    Account: dependencies.Account || Account,
    JournalEntry: dependencies.JournalEntry || JournalEntry,
    Loan: dependencies.Loan || Loan,
    Transaction: dependencies.Transaction || Transaction,
    User: dependencies.User || User,
    summarizeTrialBalanceByType: dependencies.summarizeTrialBalanceByType || summarizeTrialBalanceByType,
    getLoanPortfolioAnalysis: dependencies.getLoanPortfolioAnalysis || getLoanPortfolioAnalysis,
    getLoanAgingReport: dependencies.getLoanAgingReport || getLoanAgingReport,
    getBillingAndCollectionMonitor: dependencies.getBillingAndCollectionMonitor || getBillingAndCollectionMonitor,
  };
}

function parseAsOf(rawAsOf, now) {
  if (rawAsOf == null || String(rawAsOf).trim() === '') return new Date(now);
  const asOf = new Date(String(rawAsOf).trim());
  if (Number.isNaN(asOf.getTime())) {
    throw new MdexError(400, 'asOf must be a valid ISO date or timestamp.');
  }
  return asOf;
}

function isValidUtcDateOnly(value) {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(value)) return false;
  const date = new Date(`${value}T00:00:00.000Z`);
  return !Number.isNaN(date.getTime()) && date.toISOString().slice(0, 10) === value;
}

function dateOnlyBounds(startDate, endDate) {
  if (!isValidUtcDateOnly(startDate) || !isValidUtcDateOnly(endDate)) {
    throw new MdexError(400, 'startDate and endDate must be valid YYYY-MM-DD UTC dates.');
  }
  if (startDate > endDate) {
    throw new MdexError(400, 'startDate cannot be after endDate.');
  }
  return {
    startDate,
    endDate,
    startInstant: new Date(`${startDate}T00:00:00.000Z`),
    endInstant: new Date(`${endDate}T23:59:59.999Z`),
  };
}

function formatUtcDate(date) {
  return date.toISOString().slice(0, 10);
}

function reportingContext(query, asOf) {
  const period = query.period == null ? '' : String(query.period).trim();
  const startDate = query.startDate == null ? '' : String(query.startDate).trim();
  const endDate = query.endDate == null ? '' : String(query.endDate).trim();
  const hasDateRange = Boolean(startDate || endDate);

  if (period && hasDateRange) {
    throw new MdexError(400, 'period cannot be combined with startDate or endDate.');
  }
  if (hasDateRange && (!startDate || !endDate)) {
    throw new MdexError(400, 'Both startDate and endDate are required.');
  }

  if (period) {
    if (!/^\d{4}-(0[1-9]|1[0-2])$/.test(period)) {
      throw new MdexError(400, 'period must use YYYY-MM format.');
    }
    const [year, month] = period.split('-').map(Number);
    const first = new Date(Date.UTC(year, month - 1, 1));
    const last = new Date(Date.UTC(year, month, 0));
    return {
      period,
      startDate: formatUtcDate(first),
      endDate: formatUtcDate(last),
      startInstant: new Date(`${formatUtcDate(first)}T00:00:00.000Z`),
      endInstant: new Date(`${formatUtcDate(last)}T23:59:59.999Z`),
      glScope: { period },
      glActivityBasis: 'accountingPeriod',
    };
  }

  if (hasDateRange) {
    const bounds = dateOnlyBounds(startDate, endDate);
    return {
      period: null,
      ...bounds,
      glScope: {
        startDate: bounds.startInstant,
        endDate: bounds.endInstant,
      },
      glActivityBasis: 'postingDate',
    };
  }

  const defaultPeriod = `${asOf.getUTCFullYear()}-${String(asOf.getUTCMonth() + 1).padStart(2, '0')}`;
  const [year, month] = defaultPeriod.split('-').map(Number);
  const first = new Date(Date.UTC(year, month - 1, 1));
  const last = new Date(Date.UTC(year, month, 0));
  return {
    period: defaultPeriod,
    startDate: formatUtcDate(first),
    endDate: formatUtcDate(last),
    startInstant: new Date(`${formatUtcDate(first)}T00:00:00.000Z`),
    endInstant: new Date(`${formatUtcDate(last)}T23:59:59.999Z`),
    glScope: { period: defaultPeriod },
    glActivityBasis: 'accountingPeriod',
  };
}

function requiredCents(value, label) {
  if (value == null) {
    throw new MdexError(500, `${label} is missing from an authoritative account record.`);
  }
  const cents = toCentsStrict(value.toString());
  if (cents == null) {
    throw new MdexError(500, `${label} is not a valid amount with at most two decimal places.`);
  }
  return cents;
}

function amountFromCents(cents) {
  return centsToNumber(cents);
}

async function getMdexSummary(query = {}, dependencies = {}) {
  const models = getDependencies(dependencies);
  const now = dependencies.now ? new Date(dependencies.now) : new Date();
  const asOf = parseAsOf(query.asOf, now);
  const period = reportingContext(query, asOf);
  const generatedAt = now.toISOString();

  const loanQuery = {
    asOf: asOf.toISOString(),
    startDate: period.startInstant.toISOString(),
    endDate: period.endInstant.toISOString(),
  };
  const billingQuery = {
    asOf: asOf.toISOString(),
    startDate: period.startDate,
    endDate: period.endDate,
  };

  const [
    totalMembers,
    activeMembers,
    accounts,
    pendingApplications,
    unpostedJournals,
    pendingVouchers,
    loanPortfolio,
    delinquency,
    billing,
    financialPosition,
    financialPerformance,
  ] = await Promise.all([
    models.User.countDocuments({ role: 'member' }),
    models.User.countDocuments({ role: 'member', membershipStatus: 'Active' }),
    models.Account.find({}).select('shareCapital savingsBalance').lean(),
    models.Loan.countDocuments({ status: { $in: PENDING_APPLICATION_STATUSES } }),
    models.JournalEntry.countDocuments({ status: { $in: UNPOSTED_JOURNAL_STATUSES } }),
    models.Transaction.countDocuments({
      voucherType: { $type: 'string', $regex: /\S/ },
      status: { $in: PENDING_VOUCHER_STATUSES },
    }),
    models.getLoanPortfolioAnalysis(loanQuery),
    models.getLoanAgingReport({ asOf: asOf.toISOString() }),
    models.getBillingAndCollectionMonitor(billingQuery),
    models.summarizeTrialBalanceByType({ asOf }),
    models.summarizeTrialBalanceByType(period.glScope),
  ]);

  let shareCapitalCents = 0;
  let totalSavingsCents = 0;
  for (const account of accounts) {
    shareCapitalCents += requiredCents(account.shareCapital, 'Account.shareCapital');
    totalSavingsCents += requiredCents(account.savingsBalance, 'Account.savingsBalance');
  }

  const positionCents = financialPosition.accountTypeTotalsCents;
  const performanceCents = financialPerformance.accountTypeTotalsCents;
  const netSurplusOrDeficitCents = performanceCents.Income - performanceCents.Expense;

  return {
    reportingContext: {
      period: {
        period: period.period,
        startDate: period.startDate,
        endDate: period.endDate,
        glActivityBasis: period.glActivityBasis,
      },
      asOf: asOf.toISOString(),
      generatedAt,
      workloadCountsAsOf: generatedAt,
      historicalSnapshotAvailable: false,
      sourceLimitations: [
        'Account and loan balances come from current persisted records; historical balances are not available. Posted GL position is reconstructed from GeneralLedger rows by postingDate, not from a stored snapshot.',
        'VTX voucher transactions share the Transaction collection; voucherType is a free-form marker, not a separate model or enum.',
      ],
    },
    membership: {
      totalMembers,
      activeMembers,
    },
    memberAccounts: {
      shareCapital: amountFromCents(shareCapitalCents),
      totalSavings: amountFromCents(totalSavingsCents),
      snapshotAsOf: generatedAt,
    },
    portfolio: {
      asOf: loanPortfolio.asOf,
      activeLoanCount: loanPortfolio.portfolioSummary.activeLoanCount,
      outstandingLoanBalance: loanPortfolio.portfolioSummary.totalOutstandingBalance,
      par: loanPortfolio.portfolioSummary.par,
      delinquencyAging: delinquency.agingSummary,
    },
    billingAndCollections: {
      period: billing.billingPeriod,
      expectedBilling: billing.summary.totalExpectedAmount,
      actualCollections: billing.summary.totalCollectedAmount,
    },
    postedFinancials: {
      positionAsOf: {
        assets: amountFromCents(positionCents.Asset),
        liabilities: amountFromCents(positionCents.Liability),
        equity: amountFromCents(positionCents.Equity),
        trialBalanceIsBalanced: financialPosition.isBalanced,
      },
      performancePeriod: {
        income: amountFromCents(performanceCents.Income),
        expenses: amountFromCents(performanceCents.Expense),
        netSurplusOrDeficit: amountFromCents(netSurplusOrDeficitCents),
        trialBalanceIsBalanced: financialPerformance.isBalanced,
      },
    },
    workloadCounts: {
      pendingApplications,
      unpostedJournals,
      pendingVouchers,
    },
  };
}

module.exports = {
  MdexError,
  PENDING_APPLICATION_STATUSES,
  PENDING_VOUCHER_STATUSES,
  UNPOSTED_JOURNAL_STATUSES,
  getMdexSummary,
};
