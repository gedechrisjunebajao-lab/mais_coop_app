const mongoose = require('mongoose');
const Loan = require('./Loan');
const LoanProduct = require('./LoanProduct');
const RepaymentSchedule = require('./RepaymentSchedule');
const { toCentsStrict } = require('../cooperative/loanComputationService');

class LpatError extends Error {
  constructor(statusCode, message) {
    super(message);
    this.name = 'LpatError';
    this.statusCode = statusCode;
  }
}

const ACTIVE_PORTFOLIO_STATUSES = Object.freeze(['Active', 'Overdue']);
const RELEASED_STATUSES = Object.freeze(['Active', 'Overdue', 'Paid']);
const APPROVED_OR_BEYOND_STATUSES = Object.freeze([
  'Approved',
  'For Release',
  'Active',
  'Overdue',
  'Paid',
]);
const PENDING_RELEASE_STATUSES = Object.freeze(['Approved', 'For Release']);

function getModels(dependencies = {}) {
  return {
    mongoose: dependencies.mongoose || mongoose,
    Loan: dependencies.Loan || Loan,
    LoanProduct: dependencies.LoanProduct || LoanProduct,
    RepaymentSchedule: dependencies.RepaymentSchedule || RepaymentSchedule,
  };
}

function centsFromDecimal(value, strictMoney = false, label = 'amount') {
  const parsed = value == null ? null : toCentsStrict(value.toString());
  if (parsed == null) {
    if (strictMoney) {
      throw new LpatError(500, `${label} is missing or is not a valid amount with at most two decimal places.`);
    }
    return 0;
  }
  return parsed;
}

function addCents(total, amount, strictMoney, label) {
  const result = total + amount;
  if (strictMoney && !Number.isSafeInteger(result)) {
    throw new LpatError(500, `${label} exceeds the safe integer-cent range.`);
  }
  return result;
}

function parseOptionalDate(raw, label) {
  if (raw == null || String(raw).trim() === '') return null;
  const date = new Date(String(raw).trim());
  if (Number.isNaN(date.getTime())) {
    throw new LpatError(400, `Invalid ${label} date filter.`);
  }
  return date;
}

function memberDisplayName(user) {
  if (!user || typeof user !== 'object') return 'Member';
  const full = [user.firstName, user.middleName, user.lastName]
    .filter((p) => p != null && String(p).trim() !== '')
    .join(' ')
    .trim();
  return full || user.memberId || user.userId || 'Member';
}

function productDisplayName(product) {
  if (!product || typeof product !== 'object') return 'Unspecified Product';
  return String(product.name || 'Unspecified Product').trim() || 'Unspecified Product';
}

/**
 * Computes read-only Loan Portfolio Analysis (Module 06 LPAT Center) from
 * authoritative Loan, LoanProduct, and RepaymentSchedule records.
 *
 * Documented Metric Definitions:
 * - Active Portfolio Exposure: Loans with status in ['Active', 'Overdue'] and
 *   remainingBalance > 0. Unreleased/draft/declined/cancelled loans are excluded.
 * - PAR (Portfolio at Risk, 1+ days): Sum of total remainingBalance across unique
 *   active-exposure loans (remainingBalance > 0, status in ['Active', 'Overdue'])
 *   that EITHER have status === 'Overdue' OR have >= 1 RepaymentSchedule row with
 *   dueDate < asOf and remainingAmount > 0 (or paymentStatus === 'Overdue').
 *   Fully paid loans (remainingBalance <= 0 or status === 'Paid') are excluded.
 *   overdueInstallmentAmount is also reported separately.
 * - Collection Rate: For released loans (Active/Overdue/Paid), considers
 *   RepaymentSchedule rows with dueDate <= asOf (and within startDate..endDate if
 *   provided). totalPaidAmount / totalScheduledAmount * 100 over that exact same
 *   schedule set; null when totalScheduledAmount === 0.
 * - Approved vs Released: Approved includes loans in Approved/For Release/Active/
 *   Overdue/Paid with approvedAmount > 0. Released uses actual releasedAmount > 0
 *   on Active/Overdue/Paid loans. Pending release = Approved/For Release with
 *   releasedAmount === 0.
 */
async function getLoanPortfolioAnalysis(query = {}, dependencies = {}) {
  const models = getModels(dependencies);
  const strictMoney = dependencies.strictMoney === true;
  const asOf = parseOptionalDate(query.asOf, 'asOf') || new Date();
  const startDate = parseOptionalDate(query.startDate, 'startDate');
  const endDate = parseOptionalDate(query.endDate, 'endDate');
  if (startDate && endDate && startDate > endDate) {
    throw new LpatError(400, 'startDate cannot be after endDate.');
  }

  const statusFilter = query.status ? String(query.status).trim() : '';
  const productFilter = query.productId ? String(query.productId).trim() : '';
  const searchFilter = query.search ? String(query.search).trim().toLowerCase() : '';
  const page = Math.max(Number.parseInt(query.page, 10) || 1, 1);
  const limit = Math.min(Math.max(Number.parseInt(query.limit, 10) || 25, 1), 100);

  const [loans, schedules] = await Promise.all([
    models.Loan.find({})
      .populate('userId', 'userId memberId firstName middleName lastName')
      .populate('loanProductId', 'name')
      .sort({ applicationDate: -1, _id: -1 })
      .lean(),
    models.RepaymentSchedule.find({}).lean(),
  ]);

  const schedulesByLoanId = new Map();
  for (const s of schedules) {
    const key = String(s.loanId);
    if (!schedulesByLoanId.has(key)) schedulesByLoanId.set(key, []);
    schedulesByLoanId.get(key).push(s);
  }

  // 1. Portfolio-wide KPI calculations (unfiltered)
  let activeLoanCount = 0;
  let totalReleasedPrincipalCents = 0;
  let totalOutstandingBalanceCents = 0;

  let approvedCount = 0;
  let totalApprovedAmountCents = 0;
  let releasedCount = 0;
  let totalReleasedAllCents = 0;
  let pendingReleaseCount = 0;
  let pendingReleaseAmountCents = 0;

  const parLoanIds = new Set();
  let parBalanceCents = 0;
  let overdueInstallmentCents = 0;

  let totalScheduledCents = 0;
  let totalPaidCents = 0;

  for (const loan of loans) {
    const status = String(loan.status || '');
    const approvedCents = centsFromDecimal(loan.approvedAmount, strictMoney, 'Loan.approvedAmount');
    const releasedCents = centsFromDecimal(loan.releasedAmount, strictMoney, 'Loan.releasedAmount');
    const remainingCents = centsFromDecimal(loan.remainingBalance, strictMoney, 'Loan.remainingBalance');
    const loanSchedules = schedulesByLoanId.get(String(loan._id)) || [];

    if (APPROVED_OR_BEYOND_STATUSES.includes(status) && approvedCents > 0) {
      approvedCount += 1;
      totalApprovedAmountCents = addCents(
        totalApprovedAmountCents,
        approvedCents,
        strictMoney,
        'Total approved amount',
      );
    }

    if (RELEASED_STATUSES.includes(status) && releasedCents > 0) {
      releasedCount += 1;
      totalReleasedAllCents = addCents(
        totalReleasedAllCents,
        releasedCents,
        strictMoney,
        'Total released amount',
      );
    }

    if (PENDING_RELEASE_STATUSES.includes(status) && releasedCents === 0 && approvedCents > 0) {
      pendingReleaseCount += 1;
      pendingReleaseAmountCents = addCents(
        pendingReleaseAmountCents,
        approvedCents,
        strictMoney,
        'Pending release amount',
      );
    }

    if (ACTIVE_PORTFOLIO_STATUSES.includes(status) && remainingCents > 0) {
      activeLoanCount += 1;
      totalReleasedPrincipalCents = addCents(
        totalReleasedPrincipalCents,
        releasedCents,
        strictMoney,
        'Total released principal',
      );
      totalOutstandingBalanceCents = addCents(
        totalOutstandingBalanceCents,
        remainingCents,
        strictMoney,
        'Total outstanding balance',
      );

      let hasPastDueInstallment = false;
      for (const inst of loanSchedules) {
        const instRemainingCents = centsFromDecimal(
          inst.remainingAmount,
          strictMoney,
          'RepaymentSchedule.remainingAmount',
        );
        const dueDate = inst.dueDate ? new Date(inst.dueDate) : null;
        const isPastDue = instRemainingCents > 0 &&
          ((dueDate && dueDate < asOf) || inst.paymentStatus === 'Overdue');
        if (isPastDue) {
          hasPastDueInstallment = true;
          overdueInstallmentCents = addCents(
            overdueInstallmentCents,
            instRemainingCents,
            strictMoney,
            'Overdue installment amount',
          );
        }
      }

      if (status === 'Overdue' || hasPastDueInstallment) {
        const key = String(loan._id);
        if (!parLoanIds.has(key)) {
          parLoanIds.add(key);
          parBalanceCents = addCents(parBalanceCents, remainingCents, strictMoney, 'PAR balance');
        }
      }
    }

    if (RELEASED_STATUSES.includes(status)) {
      for (const inst of loanSchedules) {
        const dueDate = inst.dueDate ? new Date(inst.dueDate) : null;
        if (!dueDate || dueDate > asOf) continue;
        if (startDate && dueDate < startDate) continue;
        if (endDate && dueDate > endDate) continue;
        totalScheduledCents = addCents(
          totalScheduledCents,
          centsFromDecimal(inst.totalAmortization, strictMoney, 'RepaymentSchedule.totalAmortization'),
          strictMoney,
          'Total scheduled amount',
        );
        totalPaidCents = addCents(
          totalPaidCents,
          centsFromDecimal(inst.paidAmount, strictMoney, 'RepaymentSchedule.paidAmount'),
          strictMoney,
          'Total paid amount',
        );
      }
    }
  }

  const parRatioPercent = totalOutstandingBalanceCents > 0
    ? Number(((parBalanceCents / totalOutstandingBalanceCents) * 100).toFixed(2))
    : 0;
  const collectionRatePercent = totalScheduledCents > 0
    ? Number(((totalPaidCents / totalScheduledCents) * 100).toFixed(2))
    : null;

  // 2. Filtered breakdown & drill-down list
  const filteredLoans = loans.filter((loan) => {
    if (statusFilter && String(loan.status) !== statusFilter) return false;
    if (productFilter) {
      const pid = loan.loanProductId?._id
        ? String(loan.loanProductId._id)
        : String(loan.loanProductId || '');
      if (pid !== productFilter) return false;
    }
    if (startDate || endDate) {
      const appDate = loan.applicationDate ? new Date(loan.applicationDate) : null;
      if (!appDate) return false;
      if (startDate && appDate < startDate) return false;
      if (endDate && appDate > endDate) return false;
    }
    if (searchFilter) {
      const lid = String(loan.loanId || '').toLowerCase();
      const mid = String(loan.memberId || '').toLowerCase();
      const name = memberDisplayName(loan.userId).toLowerCase();
      if (!lid.includes(searchFilter) && !mid.includes(searchFilter) && !name.includes(searchFilter)) {
        return false;
      }
    }
    return true;
  });

  const statusMap = new Map();
  const productMap = new Map();
  let filteredOutstandingCents = 0;
  let filteredReleasedCents = 0;

  for (const loan of filteredLoans) {
    const status = String(loan.status || 'Unknown');
    const releasedCents = centsFromDecimal(loan.releasedAmount, strictMoney, 'Loan.releasedAmount');
    const remainingCents = centsFromDecimal(loan.remainingBalance, strictMoney, 'Loan.remainingBalance');
    const pName = productDisplayName(loan.loanProductId);
    const pId = loan.loanProductId?._id
      ? String(loan.loanProductId._id)
      : String(loan.loanProductId || 'unspecified');

    filteredOutstandingCents = addCents(
      filteredOutstandingCents,
      remainingCents,
      strictMoney,
      'Filtered outstanding balance',
    );
    filteredReleasedCents = addCents(
      filteredReleasedCents,
      releasedCents,
      strictMoney,
      'Filtered released amount',
    );

    if (!statusMap.has(status)) {
      statusMap.set(status, { status, count: 0, releasedCents: 0, outstandingCents: 0 });
    }
    const sBucket = statusMap.get(status);
    sBucket.count += 1;
    sBucket.releasedCents = addCents(
      sBucket.releasedCents,
      releasedCents,
      strictMoney,
      `Released amount for status ${status}`,
    );
    sBucket.outstandingCents = addCents(
      sBucket.outstandingCents,
      remainingCents,
      strictMoney,
      `Outstanding balance for status ${status}`,
    );

    if (!productMap.has(pId)) {
      productMap.set(pId, { productId: pId, productName: pName, count: 0, releasedCents: 0, outstandingCents: 0 });
    }
    const pBucket = productMap.get(pId);
    pBucket.count += 1;
    pBucket.releasedCents = addCents(
      pBucket.releasedCents,
      releasedCents,
      strictMoney,
      `Released amount for product ${pId}`,
    );
    pBucket.outstandingCents = addCents(
      pBucket.outstandingCents,
      remainingCents,
      strictMoney,
      `Outstanding balance for product ${pId}`,
    );
  }

  const total = filteredLoans.length;
  const skip = (page - 1) * limit;
  const pageLoans = filteredLoans.slice(skip, skip + limit).map((loan) => ({
    loanId: loan.loanId,
    memberId: loan.memberId,
    memberName: memberDisplayName(loan.userId),
    productName: productDisplayName(loan.loanProductId),
    status: loan.status,
    requestedAmount: centsFromDecimal(loan.requestedAmount, strictMoney, 'Loan.requestedAmount') / 100,
    approvedAmount: centsFromDecimal(loan.approvedAmount, strictMoney, 'Loan.approvedAmount') / 100,
    releasedAmount: centsFromDecimal(loan.releasedAmount, strictMoney, 'Loan.releasedAmount') / 100,
    remainingBalance: centsFromDecimal(loan.remainingBalance, strictMoney, 'Loan.remainingBalance') / 100,
    loanTerm: loan.loanTerm,
    applicationDate: loan.applicationDate,
    releaseDate: loan.releaseDate,
    nextDueDate: loan.nextDueDate,
  }));

  return {
    asOf: asOf.toISOString(),
    definitions: {
      parRule: 'Active/Overdue loans with remainingBalance > 0 that are Overdue or have >= 1 unpaid installment with dueDate < asOf.',
      collectionRateRule: 'totalPaidAmount / totalScheduledAmount * 100 over RepaymentSchedule rows with dueDate <= asOf for released loans; null when scheduled = 0.',
    },
    portfolioSummary: {
      scope: 'portfolio-wide',
      totalLoansCount: loans.length,
      activeLoanCount,
      totalReleasedPrincipal: totalReleasedPrincipalCents / 100,
      totalOutstandingBalance: totalOutstandingBalanceCents / 100,
      approvedVsReleased: {
        approvedCount,
        totalApprovedAmount: totalApprovedAmountCents / 100,
        releasedCount,
        totalReleasedAmount: totalReleasedAllCents / 100,
        pendingReleaseCount,
        pendingReleaseAmount: pendingReleaseAmountCents / 100,
      },
      par: {
        overdueLoanCount: parLoanIds.size,
        parBalance: parBalanceCents / 100,
        overdueInstallmentAmount: overdueInstallmentCents / 100,
        parRatioPercent,
      },
      collectionPerformance: {
        totalScheduledAmount: totalScheduledCents / 100,
        totalPaidAmount: totalPaidCents / 100,
        collectionRatePercent,
      },
    },
    filteredSummary: {
      scope: 'filtered',
      loanCount: total,
      totalReleasedAmount: filteredReleasedCents / 100,
      totalOutstandingBalance: filteredOutstandingCents / 100,
      byStatus: Array.from(statusMap.values()).map((b) => ({
        status: b.status,
        count: b.count,
        releasedAmount: b.releasedCents / 100,
        outstandingBalance: b.outstandingCents / 100,
      })),
      byProduct: Array.from(productMap.values()).map((b) => ({
        productId: b.productId,
        productName: b.productName,
        count: b.count,
        releasedAmount: b.releasedCents / 100,
        outstandingBalance: b.outstandingCents / 100,
      })),
    },
    loans: pageLoans,
    pagination: {
      page,
      limit,
      total,
      totalPages: Math.max(Math.ceil(total / limit), 1),
      hasMore: skip + pageLoans.length < total,
    },
  };
}

module.exports = {
  LpatError,
  getLoanPortfolioAnalysis,
};
