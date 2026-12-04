const { randomUUID } = require('crypto');
const mongoose = require('mongoose');
const Loan = require('./Loan');
const RepaymentSchedule = require('./RepaymentSchedule');
const Transaction = require('../payments/Transaction');
const AuditLog = require('../audit/AuditLog');
const { toCentsStrict } = require('../cooperative/loanComputationService');

class LbcmError extends Error {
  constructor(statusCode, message) {
    super(message);
    this.name = 'LbcmError';
    this.statusCode = statusCode;
  }
}

const RELEASED_LOAN_STATUSES = Object.freeze(['Active', 'Overdue', 'Paid']);
const DUE_WINDOWS = Object.freeze(['All', 'Upcoming', 'Due Today', 'Overdue']);
const PAYMENT_STATUS_FILTERS = Object.freeze(['Pending', 'Partial', 'Overdue', 'Paid']);
const DEFAULT_UPCOMING_DAYS = 30;
const MS_PER_DAY = 86400000;

function getModels(dependencies = {}) {
  return {
    mongoose: dependencies.mongoose || mongoose,
    Loan: dependencies.Loan || Loan,
    RepaymentSchedule: dependencies.RepaymentSchedule || RepaymentSchedule,
    Transaction: dependencies.Transaction || Transaction,
    AuditLog: dependencies.AuditLog || AuditLog,
  };
}

function centsFromDecimal(value) {
  if (value == null) return 0;
  const parsed = toCentsStrict(value.toString());
  return parsed == null ? 0 : parsed;
}

function parseOptionalDate(raw, label) {
  if (raw == null || String(raw).trim() === '') return null;
  const date = new Date(String(raw).trim());
  if (Number.isNaN(date.getTime())) {
    throw new LbcmError(400, `Invalid ${label} date filter.`);
  }
  return date;
}

function utcDayStartMs(date) {
  return Date.UTC(date.getUTCFullYear(), date.getUTCMonth(), date.getUTCDate());
}

function utcDayEndMs(date) {
  return utcDayStartMs(date) + MS_PER_DAY - 1;
}

function memberDisplayName(user) {
  if (!user || typeof user !== 'object') return 'Member';
  const full = [user.firstName, user.middleName, user.lastName]
    .filter((p) => p != null && String(p).trim() !== '')
    .join(' ')
    .trim();
  return full || user.memberId || user.userId || 'Member';
}

function classifyDueWindow(dueDayMs, asOfDayStart, upcomingEndDayMs, remainingCents) {
  if (remainingCents <= 0) return 'Paid';
  if (dueDayMs < asOfDayStart) return 'Overdue';
  if (dueDayMs === asOfDayStart) return 'Due Today';
  if (dueDayMs <= upcomingEndDayMs) return 'Upcoming';
  return 'Future';
}

/**
 * Computes the Loan Billing and Collection Monitor (Module 08 LBCM) view.
 * Read-only: never mutates Loan, RepaymentSchedule, Account, or Transaction.
 */
async function getBillingAndCollectionMonitor(query = {}, dependencies = {}) {
  const models = getModels(dependencies);
  const asOf = parseOptionalDate(query.asOf, 'asOf') || new Date();
  const startDate = parseOptionalDate(query.startDate, 'startDate');
  const endDate = parseOptionalDate(query.endDate, 'endDate');
  if (startDate && endDate && startDate > endDate) {
    throw new LbcmError(400, 'startDate cannot be after endDate.');
  }

  const dueWindow = query.dueWindow ? String(query.dueWindow).trim() : 'All';
  if (!DUE_WINDOWS.includes(dueWindow)) {
    throw new LbcmError(400, `dueWindow must be one of: ${DUE_WINDOWS.join(', ')}.`);
  }

  const paymentStatusFilter = query.paymentStatus ? String(query.paymentStatus).trim() : '';
  if (paymentStatusFilter && !PAYMENT_STATUS_FILTERS.includes(paymentStatusFilter)) {
    throw new LbcmError(400, `paymentStatus must be one of: ${PAYMENT_STATUS_FILTERS.join(', ')}.`);
  }

  let upcomingDays = DEFAULT_UPCOMING_DAYS;
  if (query.upcomingDays !== undefined && String(query.upcomingDays).trim() !== '') {
    const parsedDays = Number(query.upcomingDays);
    if (!Number.isInteger(parsedDays) || parsedDays < 1 || parsedDays > 365) {
      throw new LbcmError(400, 'upcomingDays must be an integer between 1 and 365.');
    }
    upcomingDays = parsedDays;
  }

  if (dueWindow !== 'All' && paymentStatusFilter === 'Paid') {
    throw new LbcmError(400, 'paymentStatus=Paid cannot be combined with an unpaid dueWindow.');
  }

  const includePaid = paymentStatusFilter === 'Paid' || query.includePaid === 'true' || query.includePaid === true;
  const searchFilter = query.search ? String(query.search).trim().toLowerCase() : '';
  const page = Math.max(Number.parseInt(query.page, 10) || 1, 1);
  const limit = Math.min(Math.max(Number.parseInt(query.limit, 10) || 25, 1), 100);

  const asOfDayStart = utcDayStartMs(asOf);
  const asOfDayEnd = utcDayEndMs(asOf);
  const upcomingEndDayMs = asOfDayStart + upcomingDays * MS_PER_DAY;
  const periodStartMs = startDate ? utcDayStartMs(startDate) : null;
  const periodEndMs = endDate ? utcDayEndMs(endDate) : asOfDayEnd;

  const [loans, schedules, repaymentTransactions] = await Promise.all([
    models.Loan.find({ status: { $in: RELEASED_LOAN_STATUSES } })
      .populate('userId', 'userId memberId firstName middleName lastName')
      .populate('loanProductId', 'name')
      .lean(),
    models.RepaymentSchedule.find({}).sort({ dueDate: 1 }).lean(),
    models.Transaction.find({ transactionType: 'Loan Repayment' }).lean(),
  ]);

  const loanById = new Map(loans.map((l) => [String(l._id), l]));
  const scheduleLoanIds = new Set();

  let totalExpectedCents = 0;
  let schedulePaidCents = 0;
  let totalOutstandingCents = 0;
  let dueTodayCount = 0;
  let dueTodayAmountCents = 0;
  let upcomingCount = 0;
  let upcomingAmountCents = 0;
  let overdueCount = 0;
  let overdueAmountCents = 0;

  const items = [];

  for (const inst of schedules) {
    const loan = loanById.get(String(inst.loanId));
    if (!loan || !inst.dueDate) continue;
    scheduleLoanIds.add(String(loan._id));

    const dueDate = new Date(inst.dueDate);
    if (Number.isNaN(dueDate.getTime())) continue;
    const dueMs = dueDate.getTime();
    const dueDayMs = utcDayStartMs(dueDate);

    const scheduledCents = centsFromDecimal(inst.totalAmortization);
    const paidCents = centsFromDecimal(inst.paidAmount);
    const remainingCents = centsFromDecimal(inst.remainingAmount);
    const windowTag = classifyDueWindow(dueDayMs, asOfDayStart, upcomingEndDayMs, remainingCents);

    const inBillingPeriod = (periodStartMs === null || dueMs >= periodStartMs) && dueMs <= periodEndMs;
    if (inBillingPeriod) {
      totalExpectedCents += scheduledCents;
      schedulePaidCents += paidCents;
      totalOutstandingCents += remainingCents;
    }

    if (windowTag === 'Due Today') {
      dueTodayCount += 1;
      dueTodayAmountCents += remainingCents;
    } else if (windowTag === 'Upcoming') {
      upcomingCount += 1;
      upcomingAmountCents += remainingCents;
    } else if (windowTag === 'Overdue') {
      overdueCount += 1;
      overdueAmountCents += remainingCents;
    }

    if (dueWindow === 'All' && !includePaid && remainingCents <= 0) continue;
    if (dueWindow !== 'All' && windowTag !== dueWindow) continue;
    if (paymentStatusFilter && String(inst.paymentStatus) !== paymentStatusFilter) continue;
    if (startDate && dueMs < periodStartMs) continue;
    if (endDate && dueMs > periodEndMs) continue;

    const memberName = memberDisplayName(loan.userId);
    if (searchFilter) {
      const match = String(loan.loanId || '').toLowerCase().includes(searchFilter) ||
        String(loan.memberId || '').toLowerCase().includes(searchFilter) ||
        memberName.toLowerCase().includes(searchFilter);
      if (!match) continue;
    }

    items.push({
      scheduleId: inst._id ? String(inst._id) : null,
      loanId: loan.loanId,
      memberId: loan.memberId,
      memberName,
      productName: loan.loanProductId?.name || 'Unspecified Product',
      loanStatus: loan.status,
      loanPrincipalRemaining: centsFromDecimal(loan.remainingBalance) / 100,
      dueDate: dueDate.toISOString(),
      dueWindow: windowTag,
      paymentStatus: inst.paymentStatus,
      principalAmount: centsFromDecimal(inst.principalAmount) / 100,
      interestAmount: centsFromDecimal(inst.interestAmount) / 100,
      totalAmortization: scheduledCents / 100,
      paidAmount: paidCents / 100,
      scheduleRemainingAmount: remainingCents / 100,
    });
  }

  // Cash-basis collections: strictly Posted Loan Repayments linked to released loans
  let totalCollectedCents = 0;
  let pendingRepaymentCount = 0;
  let pendingRepaymentCents = 0;

  for (const tx of repaymentTransactions) {
    const loan = tx.relatedLoanId ? loanById.get(String(tx.relatedLoanId)) : null;
    if (!loan || String(tx.memberId) !== String(loan.memberId)) continue;

    const amtCents = centsFromDecimal(tx.amount);
    if (tx.status === 'Pending' || tx.status === 'For Verification') {
      pendingRepaymentCount += 1;
      pendingRepaymentCents += amtCents;
      continue;
    }
    if (tx.status !== 'Posted') continue;

    const collectionDate = tx.postedAt
      ? new Date(tx.postedAt)
      : (tx.transactionDate ? new Date(tx.transactionDate) : null);
    if (!collectionDate || Number.isNaN(collectionDate.getTime())) continue;
    const colMs = collectionDate.getTime();
    if ((periodStartMs === null || colMs >= periodStartMs) && colMs <= periodEndMs) {
      totalCollectedCents += amtCents;
    }
  }

  const loansMissingSchedule = loans
    .filter((l) => ['Active', 'Overdue'].includes(l.status) && !scheduleLoanIds.has(String(l._id)))
    .map((l) => l.loanId);

  const total = items.length;
  const skip = (page - 1) * limit;

  return {
    asOf: asOf.toISOString(),
    billingPeriod: {
      startDate: periodStartMs !== null ? new Date(periodStartMs).toISOString() : null,
      endDate: new Date(periodEndMs).toISOString(),
      upcomingWindowDays: upcomingDays,
    },
    summary: {
      totalExpectedAmount: totalExpectedCents / 100,
      schedulePaidAmount: schedulePaidCents / 100,
      totalOutstandingAmount: totalOutstandingCents / 100,
      totalCollectedAmount: totalCollectedCents / 100,
      pendingRepaymentCount,
      pendingRepaymentAmount: pendingRepaymentCents / 100,
      dueTodayCount,
      dueTodayAmount: dueTodayAmountCents / 100,
      upcomingCount,
      upcomingAmount: upcomingAmountCents / 100,
      overdueCount,
      overdueAmount: overdueAmountCents / 100,
      loansMissingScheduleCount: loansMissingSchedule.length,
      loansMissingSchedule,
    },
    installments: items.slice(skip, skip + limit),
    pagination: {
      page,
      limit,
      total,
      totalPages: Math.max(Math.ceil(total / limit), 1),
      hasMore: skip + limit < total,
    },
  };
}

async function getLoanBillingDetail(loanId, dependencies = {}) {
  const models = getModels(dependencies);
  const loan = await models.Loan.findOne({ loanId: String(loanId || '').trim() })
    .populate('userId', 'userId memberId firstName middleName lastName')
    .populate('loanProductId', 'name')
    .lean();
  if (!loan) {
    throw new LbcmError(404, 'Loan not found.');
  }

  const [schedules, transactions] = await Promise.all([
    models.RepaymentSchedule.find({ loanId: loan._id }).sort({ dueDate: 1 }).lean(),
    models.Transaction.find({
      relatedLoanId: loan._id,
      transactionType: 'Loan Repayment',
    }).sort({ transactionDate: -1 }).lean(),
  ]);

  const missingScheduleWarning = RELEASED_LOAN_STATUSES.includes(loan.status) && schedules.length === 0;

  let totalScheduledCents = 0;
  let totalPaidOnScheduleCents = 0;
  let totalRemainingOnScheduleCents = 0;

  const formattedSchedules = schedules.map((s) => {
    const totalCents = centsFromDecimal(s.totalAmortization);
    const paidCents = centsFromDecimal(s.paidAmount);
    const remCents = centsFromDecimal(s.remainingAmount);
    totalScheduledCents += totalCents;
    totalPaidOnScheduleCents += paidCents;
    totalRemainingOnScheduleCents += remCents;
    return {
      dueDate: s.dueDate,
      principalAmount: centsFromDecimal(s.principalAmount) / 100,
      interestAmount: centsFromDecimal(s.interestAmount) / 100,
      totalAmortization: totalCents / 100,
      paidAmount: paidCents / 100,
      scheduleRemainingAmount: remCents / 100,
      paymentStatus: s.paymentStatus,
    };
  });

  const postedPayments = [];
  const pendingPayments = [];
  for (const tx of transactions) {
    const entry = {
      transactionId: tx.transactionId,
      referenceNumber: tx.referenceNumber,
      amount: centsFromDecimal(tx.amount) / 100,
      paymentMethod: tx.paymentMethod,
      status: tx.status,
      transactionDate: tx.transactionDate,
      postedAt: tx.postedAt || null,
    };
    if (tx.status === 'Posted') postedPayments.push(entry);
    else if (tx.status === 'Pending' || tx.status === 'For Verification') pendingPayments.push(entry);
  }

  return {
    loanId: loan.loanId,
    memberId: loan.memberId,
    memberName: memberDisplayName(loan.userId),
    productName: loan.loanProductId?.name || 'Unspecified Product',
    loanStatus: loan.status,
    loanPrincipalRemaining: centsFromDecimal(loan.remainingBalance) / 100,
    missingScheduleWarning,
    scheduleTotals: {
      totalScheduled: totalScheduledCents / 100,
      totalPaidOnSchedule: totalPaidOnScheduleCents / 100,
      totalRemainingOnSchedule: totalRemainingOnScheduleCents / 100,
    },
    installments: formattedSchedules,
    postedPayments,
    pendingPayments,
    collectionFollowUps: loan.collectionFollowUps || [],
  };
}

async function generateLoanBillingStatement({ loanId, asOf, actor }, dependencies = {}) {
  const models = getModels(dependencies);
  const asOfDate = parseOptionalDate(asOf, 'asOf') || new Date();
  const detail = await getLoanBillingDetail(loanId, dependencies);

  const statement = {
    statementId: `BILL-${detail.loanId}-${asOfDate.toISOString().slice(0, 10)}`,
    generatedAt: new Date().toISOString(),
    asOf: asOfDate.toISOString(),
    ...detail,
  };

  await models.AuditLog.create({
    auditId: `AUD-${randomUUID()}`,
    userId: actor.sub,
    employeeName: actor.userId || actor.name || String(actor.sub),
    role: actor.role,
    action: 'Generated loan billing statement',
    module: 'LBCM',
    affectedMemberId: detail.memberId,
    relatedRecordId: detail.loanId,
    newValue: statement.statementId,
  });

  return statement;
}

module.exports = {
  DEFAULT_UPCOMING_DAYS,
  DUE_WINDOWS,
  LbcmError,
  PAYMENT_STATUS_FILTERS,
  generateLoanBillingStatement,
  getBillingAndCollectionMonitor,
  getLoanBillingDetail,
};
