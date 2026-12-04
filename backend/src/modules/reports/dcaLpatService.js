const Transaction = require('../payments/Transaction');
const { toCentsStrict } = require('../cooperative/loanComputationService');
const { getLoanPortfolioAnalysis } = require('../loans/lpatService');

const TRANSACTION_PROJECTION = [
  'transactionId',
  'transactionType',
  'status',
  'amount',
  'relatedLoanId',
  'postedBy',
  'postedAt',
  'repaymentPosting',
  'repaymentReversal',
].join(' ');
const RELEVANT_TRANSACTION_STATUSES = Object.freeze(['Posted', 'Reversed']);
const MAX_EXCEPTION_DETAILS = 100;

class DcaLpatError extends Error {
  constructor(statusCode, message) {
    super(message);
    this.name = 'DcaLpatError';
    this.statusCode = statusCode;
  }
}

function getDependencies(dependencies = {}) {
  return {
    Transaction: dependencies.Transaction || Transaction,
    getLoanPortfolioAnalysis: dependencies.getLoanPortfolioAnalysis || getLoanPortfolioAnalysis,
    now: dependencies.now || (() => new Date()),
  };
}

function validateOnlyKeys(query, allowedKeys) {
  if (!query || typeof query !== 'object' || Array.isArray(query)) {
    throw new DcaLpatError(400, 'A valid report scope is required.');
  }
  if (Object.keys(query).some((key) => !allowedKeys.includes(key))) {
    throw new DcaLpatError(400, 'Unsupported report query parameter.');
  }
}

function parseDateOnly(value, label) {
  if (typeof value !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(value)) {
    throw new DcaLpatError(400, `${label} must use YYYY-MM-DD UTC format.`);
  }
  const date = new Date(`${value}T00:00:00.000Z`);
  if (Number.isNaN(date.getTime()) || date.toISOString().slice(0, 10) !== value) {
    throw new DcaLpatError(400, `${label} must be a valid UTC calendar date.`);
  }
  return date;
}

function parseDateRange(query) {
  validateOnlyKeys(query, ['scope', 'startDate', 'endDate']);
  if (
    query.scope !== 'dateRange' ||
    query.startDate === undefined ||
    query.endDate === undefined
  ) {
    throw new DcaLpatError(
      400,
      'Specify scope=dateRange and both startDate and endDate.',
    );
  }
  const start = parseDateOnly(query.startDate, 'startDate');
  const endDate = parseDateOnly(query.endDate, 'endDate');
  if (start > endDate) {
    throw new DcaLpatError(400, 'startDate cannot be after endDate.');
  }
  const endExclusive = new Date(endDate.getTime() + 24 * 60 * 60 * 1000);
  return {
    start,
    endExclusive,
    startDate: query.startDate,
    endDate: query.endDate,
  };
}

function asValidDate(value) {
  if (value == null) return null;
  const date = value instanceof Date ? value : new Date(value);
  return Number.isNaN(date.getTime()) ? null : date;
}

function dateInRange(date, range) {
  return date && date >= range.start && date < range.endExclusive;
}

function toStrictCents(value, label) {
  const cents = value == null ? null : toCentsStrict(value.toString());
  if (cents == null) {
    throw new DcaLpatError(
      500,
      `${label} is missing or is not a valid amount with at most two decimal places.`,
    );
  }
  return cents;
}

function safeAdd(total, amount, label) {
  const result = total + amount;
  if (!Number.isSafeInteger(result)) {
    throw new DcaLpatError(500, `${label} exceeds the safe integer-cent range.`);
  }
  return result;
}

function incrementCount(count, label) {
  const result = count + 1;
  if (!Number.isSafeInteger(result)) {
    throw new DcaLpatError(500, `${label} exceeds the safe count range.`);
  }
  return result;
}

function addException(report, transaction, code, message) {
  report.exceptionCount = incrementCount(report.exceptionCount, 'Data-quality exception count');
  if (report.exceptionDetails.length < MAX_EXCEPTION_DETAILS) {
    report.exceptionDetails.push({
      transactionId: String(transaction.transactionId || ''),
      code,
      message,
    });
  }
}

function validateAllocationEvidence(transaction, report) {
  const transactionCents = toStrictCents(transaction.amount, 'Transaction.amount');
  const posting = transaction.repaymentPosting;
  if (!posting || typeof posting.postingId !== 'string' || !posting.postingId.trim()) {
    addException(
      report,
      transaction,
      'posting_evidence_missing',
      'No valid M11 posting identifier is present.',
    );
    return null;
  }

  const postingCents = posting.amountCents;
  if (!Number.isSafeInteger(postingCents) || postingCents <= 0) {
    addException(
      report,
      transaction,
      'posting_amount_invalid',
      'M11 posting amount is not a positive safe integer-cent value.',
    );
    return null;
  }
  if (transactionCents !== postingCents) {
    addException(
      report,
      transaction,
      'posting_amount_mismatch',
      'Transaction amount does not match the persisted M11 posting amount.',
    );
    return null;
  }

  if (!Array.isArray(posting.allocations) || posting.allocations.length === 0) {
    addException(
      report,
      transaction,
      'allocation_evidence_missing',
      'M11 installment allocation evidence is missing.',
    );
    return null;
  }

  let allocationTotal = 0;
  for (const allocation of posting.allocations) {
    if (
      !allocation ||
      !allocation.scheduleId ||
      !Number.isSafeInteger(allocation.amountCents) ||
      allocation.amountCents <= 0
    ) {
      addException(
        report,
        transaction,
        'allocation_evidence_invalid',
        'An M11 installment allocation is incomplete or invalid.',
      );
      return null;
    }
    allocationTotal = safeAdd(
      allocationTotal,
      allocation.amountCents,
      'M11 allocation total',
    );
  }
  if (allocationTotal !== transactionCents) {
    addException(
      report,
      transaction,
      'allocation_total_mismatch',
      'M11 allocation total does not equal the posted transaction amount.',
    );
    return null;
  }
  return transactionCents;
}

function createDailyBucket(date, buckets) {
  const key = date.toISOString().slice(0, 10);
  if (!buckets.has(key)) {
    buckets.set(key, {
      date: key,
      postedTransactionCount: 0,
      postedAmountCents: 0,
      approvedReversalCount: 0,
      approvedReversalAmountCents: 0,
    });
  }
  return buckets.get(key);
}

function addPostedEvent(report, transaction, amountCents, postedAt, buckets) {
  report.postedTransactionCount = incrementCount(
    report.postedTransactionCount,
    'Posted repayment count',
  );
  report.postedAmountCents = safeAdd(
    report.postedAmountCents,
    amountCents,
    'Posted repayment total',
  );
  const bucket = createDailyBucket(postedAt, buckets);
  bucket.postedTransactionCount = incrementCount(
    bucket.postedTransactionCount,
    'Daily posted repayment count',
  );
  bucket.postedAmountCents = safeAdd(
    bucket.postedAmountCents,
    amountCents,
    'Daily posted repayment total',
  );
}

function addApprovedReversalEvent(report, amountCents, reviewedAt, buckets) {
  report.approvedReversalCount = incrementCount(
    report.approvedReversalCount,
    'Approved reversal count',
  );
  report.approvedReversalAmountCents = safeAdd(
    report.approvedReversalAmountCents,
    amountCents,
    'Approved reversal total',
  );
  const bucket = createDailyBucket(reviewedAt, buckets);
  bucket.approvedReversalCount = incrementCount(
    bucket.approvedReversalCount,
    'Daily approved reversal count',
  );
  bucket.approvedReversalAmountCents = safeAdd(
    bucket.approvedReversalAmountCents,
    amountCents,
    'Daily approved reversal total',
  );
}

async function* iterateTransactions(model, filter) {
  const query = model.find(filter).select(TRANSACTION_PROJECTION).lean();
  if (typeof query.cursor !== 'function') {
    throw new DcaLpatError(500, 'Transaction query does not support cursor processing.');
  }
  const cursor = query.cursor();
  for await (const transaction of cursor) {
    yield transaction;
  }
}

async function getCurrentPortfolioSummary(query = {}, dependencies = {}) {
  validateOnlyKeys(query, ['scope']);
  if (query.scope !== 'current') {
    throw new DcaLpatError(400, 'Specify scope=current; historical portfolio snapshots are unavailable.');
  }

  const models = getDependencies(dependencies);
  const generatedAt = asValidDate(models.now());
  if (!generatedAt) {
    throw new DcaLpatError(500, 'Report generation time is invalid.');
  }

  const portfolio = await models.getLoanPortfolioAnalysis(
    { asOf: generatedAt.toISOString() },
    { strictMoney: true },
  );
  return {
    reportType: 'currentPortfolioState',
    scope: 'current',
    generatedAt: generatedAt.toISOString(),
    portfolioAsOf: generatedAt.toISOString(),
    historicalPortfolioSnapshotAvailable: false,
    source: 'M06 LPAT',
    sourceLimitations: [
      'Loan status, balance, and repayment schedule values are current persisted projections; this report is not a historical portfolio snapshot.',
      'M06 schedule-based collection performance uses current schedule paid amounts and is not historical cash collection activity.',
      'M06 reads loans and repayment schedules separately; the response is not a transactionally consistent cross-collection snapshot.',
    ],
    definitions: portfolio.definitions,
    portfolioSummary: portfolio.portfolioSummary,
  };
}

async function getCollectionActivity(query = {}, dependencies = {}) {
  const range = parseDateRange(query);
  const models = getDependencies(dependencies);
  const generatedAt = asValidDate(models.now());
  if (!generatedAt) {
    throw new DcaLpatError(500, 'Report generation time is invalid.');
  }
  const filter = {
    transactionType: 'Loan Repayment',
    status: { $in: RELEVANT_TRANSACTION_STATUSES },
    $or: [
      { postedAt: { $gte: range.start, $lt: range.endExclusive } },
      {
        status: 'Reversed',
        'repaymentReversal.status': 'Approved',
        'repaymentReversal.reviewedAt': {
          $gte: range.start,
          $lt: range.endExclusive,
        },
      },
    ],
  };
  const report = {
    postedTransactionCount: 0,
    postedAmountCents: 0,
    approvedReversalCount: 0,
    approvedReversalAmountCents: 0,
    exceptionCount: 0,
    exceptionDetails: [],
  };
  const buckets = new Map();

  for await (const transaction of iterateTransactions(models.Transaction, filter)) {
    const postedAt = asValidDate(transaction.postedAt);
    const reversal = transaction.repaymentReversal || {};
    const reviewedAt = asValidDate(reversal.reviewedAt);
    const postedInRange = dateInRange(postedAt, range);
    const reversalInRange = dateInRange(reviewedAt, range);
    if (!postedInRange && !reversalInRange) continue;

    if (!transaction.relatedLoanId) {
      addException(
        report,
        transaction,
        'loan_link_missing',
        'The repayment is not linked to a loan.',
      );
    }

    let amountCents = validateAllocationEvidence(transaction, report);
    if (!transaction.relatedLoanId) {
      amountCents = null;
    }
    if (!transaction.postedBy) {
      addException(
        report,
        transaction,
        'poster_missing',
        'M11 posting does not identify the staff member who posted it.',
      );
      amountCents = null;
    }
    if (
      postedInRange &&
      amountCents &&
      ['Posted', 'Reversed'].includes(transaction.status)
    ) {
      addPostedEvent(report, transaction, amountCents, postedAt, buckets);
    } else if (!postedAt) {
      addException(
        report,
        transaction,
        'posted_timestamp_missing',
        'Original collection has no valid postedAt timestamp.',
      );
    }

    if (reversal.status === 'Approved' || transaction.status === 'Reversed') {
      if (transaction.status !== 'Reversed' || reversal.status !== 'Approved') {
        addException(
          report,
          transaction,
          'reversal_status_inconsistent',
          'Approved reversal evidence and transaction status do not agree.',
        );
      } else if (
        !reviewedAt ||
        !String(reversal.reversalReference || '').trim() ||
        !reversal.reviewedBy ||
        !String(reversal.reviewReason || '').trim()
      ) {
        addException(
          report,
          transaction,
          'reversal_evidence_incomplete',
          'Approved reversal is missing a reviewer, reviewedAt timestamp, or reversal reference.',
        );
      } else if (reversalInRange && amountCents) {
        addApprovedReversalEvent(report, amountCents, reviewedAt, buckets);
      } else if (reversalInRange && !amountCents) {
        addException(
          report,
          transaction,
          'reversal_posting_evidence_invalid',
          'Approved reversal lacks valid original M11 posting evidence.',
        );
      }
    }
  }

  return {
    reportType: 'historicalCollectionActivity',
    generatedAt: generatedAt.toISOString(),
    scope: {
      type: 'dateRange',
      startDate: range.startDate,
      endDate: range.endDate,
      boundaries: 'Inclusive UTC calendar dates',
    },
    timestampBases: {
      originalCollections: 'Transaction.postedAt',
      approvedReversals: 'Transaction.repaymentReversal.reviewedAt',
    },
    historicalPortfolioSnapshotAvailable: false,
    postedCollections: {
      transactionCount: report.postedTransactionCount,
      amount: report.postedAmountCents / 100,
      amountCents: report.postedAmountCents,
    },
    approvedReversals: {
      eventCount: report.approvedReversalCount,
      amount: report.approvedReversalAmountCents / 100,
      amountCents: report.approvedReversalAmountCents,
      nettedAgainstCollections: false,
    },
    dailyActivity: Array.from(buckets.values())
      .sort((left, right) => left.date.localeCompare(right.date))
      .map((bucket) => ({
        date: bucket.date,
        postedTransactionCount: bucket.postedTransactionCount,
        postedAmount: bucket.postedAmountCents / 100,
        postedAmountCents: bucket.postedAmountCents,
        approvedReversalCount: bucket.approvedReversalCount,
        approvedReversalAmount: bucket.approvedReversalAmountCents / 100,
        approvedReversalAmountCents: bucket.approvedReversalAmountCents,
      })),
    dataQuality: {
      exceptionCount: report.exceptionCount,
      exceptions: report.exceptionDetails,
      detailsTruncated: report.exceptionCount > report.exceptionDetails.length,
    },
    sourceLimitations: [
      'Historical collection activity is based on verifiably posted M11 repayment transactions and approved reversal evidence; it does not reconstruct historical loan balances or PAR.',
      'Posted amounts and approved reversals are reported separately and are not netted.',
    ],
  };
}

async function getVerificationSummary(query = {}, dependencies = {}) {
  validateOnlyKeys(query, []);
  const models = getDependencies(dependencies);
  const report = {
    examinedCount: 0,
    exceptionCount: 0,
    exceptionDetails: [],
  };
  const filter = {
    transactionType: 'Loan Repayment',
    status: { $in: RELEVANT_TRANSACTION_STATUSES },
  };

  for await (const transaction of iterateTransactions(models.Transaction, filter)) {
    report.examinedCount = incrementCount(report.examinedCount, 'Examined transaction count');
    const before = report.exceptionCount;
    const postedAt = asValidDate(transaction.postedAt);
    if (!postedAt) {
      addException(
        report,
        transaction,
        'posted_timestamp_missing',
        'M11 repayment has no valid postedAt timestamp.',
      );
    }
    if (!transaction.relatedLoanId) {
      addException(
        report,
        transaction,
        'loan_link_missing',
        'M11 repayment is not linked to a loan.',
      );
    }
    if (!transaction.postedBy) {
      addException(
        report,
        transaction,
        'poster_missing',
        'M11 posting does not identify the staff member who posted it.',
      );
    }
    let amountCents = null;
    try {
      amountCents = validateAllocationEvidence(transaction, report);
    } catch (error) {
      if (!(error instanceof DcaLpatError)) throw error;
      addException(report, transaction, 'transaction_amount_invalid', error.message);
    }

    const reversal = transaction.repaymentReversal || {};
    if (transaction.status === 'Reversed' || reversal.status === 'Approved') {
      const reviewedAt = asValidDate(reversal.reviewedAt);
      if (
        transaction.status !== 'Reversed' ||
        reversal.status !== 'Approved' ||
        !reviewedAt ||
        !String(reversal.reversalReference || '').trim() ||
        !reversal.reviewedBy ||
        !String(reversal.reviewReason || '').trim() ||
        !amountCents
      ) {
        addException(
          report,
          transaction,
          'reversal_evidence_incomplete',
          'Reversal status, reviewer, timestamp, reference, or original posting evidence is incomplete.',
        );
      }
    }
    if (report.exceptionCount === before && transaction.status === 'Posted' && !amountCents) {
      addException(
        report,
        transaction,
        'posting_evidence_invalid',
        'Posted repayment has no valid M11 posting evidence.',
      );
    }
  }

  const generatedAt = asValidDate(models.now());
  if (!generatedAt) {
    throw new DcaLpatError(500, 'Report generation time is invalid.');
  }
  return {
    reportType: 'readOnlySourceVerification',
    scope: 'all M11 Loan Repayment transactions in Posted or Reversed status',
    generatedAt: generatedAt.toISOString(),
    examinedCount: report.examinedCount,
    exceptionCount: report.exceptionCount,
    exceptions: report.exceptionDetails,
    detailsTruncated: report.exceptionCount > report.exceptionDetails.length,
    writesPerformed: false,
  };
}

module.exports = {
  DcaLpatError,
  getCollectionActivity,
  getCurrentPortfolioSummary,
  getVerificationSummary,
};
