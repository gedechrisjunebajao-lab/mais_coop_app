const { randomUUID } = require('crypto');
const mongoose = require('mongoose');
const Loan = require('./Loan');
const RepaymentSchedule = require('./RepaymentSchedule');
const AuditLog = require('../audit/AuditLog');
const { POLICY_CONSTANTS, toCentsStrict } = require('../cooperative/loanComputationService');

class LadcError extends Error {
  constructor(statusCode, message) {
    super(message);
    this.name = 'LadcError';
    this.statusCode = statusCode;
  }
}

const ACTIVE_EXPOSURE_STATUSES = Object.freeze(['Active', 'Overdue']);
const AGING_BUCKETS = Object.freeze(['Current', '1-30', '31-60', '61-90', '90+']);
const FOLLOW_UP_OUTCOMES = Object.freeze([
  'Contacted',
  'Promise to Pay',
  'No Answer',
  'Escalated',
  'Other',
]);
const MS_PER_DAY = 86400000;

function getModels(dependencies = {}) {
  return {
    mongoose: dependencies.mongoose || mongoose,
    Loan: dependencies.Loan || Loan,
    RepaymentSchedule: dependencies.RepaymentSchedule || RepaymentSchedule,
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
    throw new LadcError(400, `Invalid ${label} date filter.`);
  }
  return date;
}

function utcDayMs(date) {
  return Date.UTC(date.getUTCFullYear(), date.getUTCMonth(), date.getUTCDate());
}

function classifyBucket(dpd) {
  if (dpd <= 0) return 'Current';
  if (dpd <= 30) return '1-30';
  if (dpd <= 60) return '31-60';
  if (dpd <= 90) return '61-90';
  return '90+';
}

function memberDisplayName(user) {
  if (!user || typeof user !== 'object') return 'Member';
  const full = [user.firstName, user.middleName, user.lastName]
    .filter((p) => p != null && String(p).trim() !== '')
    .join(' ')
    .trim();
  return full || user.memberId || user.userId || 'Member';
}

/**
 * Computes read-only Loan Aging & Delinquency report (Module 07 LADC).
 * Never mutates Loan.status, balances, or RepaymentSchedule records.
 */
async function getLoanAgingReport(query = {}, dependencies = {}) {
  const models = getModels(dependencies);
  const asOf = parseOptionalDate(query.asOf, 'asOf') || new Date();
  const startDate = parseOptionalDate(query.startDate, 'startDate');
  const endDate = parseOptionalDate(query.endDate, 'endDate');
  if (startDate && endDate && startDate > endDate) {
    throw new LadcError(400, 'startDate cannot be after endDate.');
  }

  const bucketFilter = query.bucket ? String(query.bucket).trim() : '';
  if (bucketFilter && !AGING_BUCKETS.includes(bucketFilter)) {
    throw new LadcError(400, `Bucket must be one of: ${AGING_BUCKETS.join(', ')}.`);
  }

  const delinquentOnly = query.delinquentOnly === 'true' || query.delinquentOnly === true;
  const searchFilter = query.search ? String(query.search).trim().toLowerCase() : '';
  const page = Math.max(Number.parseInt(query.page, 10) || 1, 1);
  const limit = Math.min(Math.max(Number.parseInt(query.limit, 10) || 25, 1), 100);

  const asOfDay = utcDayMs(asOf);

  const [loans, schedules] = await Promise.all([
    models.Loan.find({ status: { $in: ACTIVE_EXPOSURE_STATUSES } })
      .populate('userId', 'userId memberId firstName middleName lastName')
      .populate('loanProductId', 'name')
      .lean(),
    models.RepaymentSchedule.find({}).lean(),
  ]);

  const schedulesByLoanId = new Map();
  for (const s of schedules) {
    const key = String(s.loanId);
    if (!schedulesByLoanId.has(key)) schedulesByLoanId.set(key, []);
    schedulesByLoanId.get(key).push(s);
  }

  const bucketSummaryMap = new Map(
    AGING_BUCKETS.map((b) => [
      b,
      { bucket: b, count: 0, outstandingCents: 0, overdueInstallmentCents: 0 },
    ]),
  );

  const evaluatedLoans = [];

  for (const loan of loans) {
    const remainingBalanceCents = centsFromDecimal(loan.remainingBalance);
    if (remainingBalanceCents <= 0) continue;

    const loanSchedules = schedulesByLoanId.get(String(loan._id)) || [];
    let earliestDueDay = null;
    let earliestDueDate = null;
    let overdueInstallmentCents = 0;

    for (const inst of loanSchedules) {
      const instRemainingCents = centsFromDecimal(inst.remainingAmount);
      if (instRemainingCents <= 0 || !inst.dueDate) continue;
      const dueDate = new Date(inst.dueDate);
      if (Number.isNaN(dueDate.getTime())) continue;
      const dueDay = utcDayMs(dueDate);
      if (dueDay < asOfDay) {
        overdueInstallmentCents += instRemainingCents;
        if (earliestDueDay === null || dueDay < earliestDueDay) {
          earliestDueDay = dueDay;
          earliestDueDate = dueDate;
        }
      }
    }

    const daysPastDue = earliestDueDay === null
      ? 0
      : Math.max(0, Math.floor((asOfDay - earliestDueDay) / MS_PER_DAY));
    const bucket = classifyBucket(daysPastDue);
    const withinGracePeriod = daysPastDue > 0 && daysPastDue <= POLICY_CONSTANTS.GRACE_PERIOD_DAYS;

    const summaryBucket = bucketSummaryMap.get(bucket);
    summaryBucket.count += 1;
    summaryBucket.outstandingCents += remainingBalanceCents;
    summaryBucket.overdueInstallmentCents += overdueInstallmentCents;

    const followUps = Array.isArray(loan.collectionFollowUps) ? loan.collectionFollowUps : [];
    const lastFollowUp = followUps.length > 0 ? followUps[followUps.length - 1] : null;

    evaluatedLoans.push({
      loanId: loan.loanId,
      memberId: loan.memberId,
      memberName: memberDisplayName(loan.userId),
      productName: loan.loanProductId?.name || 'Unspecified Product',
      status: loan.status,
      earliestOverdueDueDate: earliestDueDate ? earliestDueDate.toISOString() : null,
      nextDueDate: loan.nextDueDate ? new Date(loan.nextDueDate).toISOString() : null,
      daysPastDue,
      bucket,
      withinGracePeriod,
      overdueAmount: overdueInstallmentCents / 100,
      outstandingBalance: remainingBalanceCents / 100,
      followUpCount: followUps.length,
      lastFollowUp,
      collectionFollowUps: followUps,
    });
  }

  // Sort most delinquent first, then by loanId
  evaluatedLoans.sort((a, b) => b.daysPastDue - a.daysPastDue || a.loanId.localeCompare(b.loanId));

  const filtered = evaluatedLoans.filter((item) => {
    if (bucketFilter && item.bucket !== bucketFilter) return false;
    if (delinquentOnly && item.daysPastDue <= 0) return false;
    if (startDate || endDate) {
      const refDateStr = item.earliestOverdueDueDate || item.nextDueDate;
      if (!refDateStr) return false;
      const refDate = new Date(refDateStr);
      if (startDate && refDate < startDate) return false;
      if (endDate && refDate > endDate) return false;
    }
    if (searchFilter) {
      const match = item.loanId.toLowerCase().includes(searchFilter) ||
        item.memberId.toLowerCase().includes(searchFilter) ||
        item.memberName.toLowerCase().includes(searchFilter);
      if (!match) return false;
    }
    return true;
  });

  const total = filtered.length;
  const skip = (page - 1) * limit;

  return {
    asOf: asOf.toISOString(),
    policy: {
      gracePeriodDays: POLICY_CONSTANTS.GRACE_PERIOD_DAYS,
      gracePeriodNote: 'Informational only; aging buckets are based on UTC days past earliest unpaid dueDate.',
      buckets: ['Current (0)', '1-30 (1-30)', '31-60 (31-60)', '61-90 (61-90)', '90+ (91+)'],
    },
    agingSummary: {
      scope: 'portfolio-wide',
      totalActiveExposureLoans: evaluatedLoans.length,
      delinquentLoansCount: evaluatedLoans.filter((l) => l.daysPastDue > 0).length,
      buckets: Array.from(bucketSummaryMap.values()).map((b) => ({
        bucket: b.bucket,
        count: b.count,
        outstandingBalance: b.outstandingCents / 100,
        overdueAmount: b.overdueInstallmentCents / 100,
      })),
    },
    loans: filtered.slice(skip, skip + limit),
    pagination: {
      page,
      limit,
      total,
      totalPages: Math.max(Math.ceil(total / limit), 1),
      hasMore: skip + limit < total,
    },
  };
}

/**
 * Appends an immutable collection follow-up note to an existing Loan without
 * modifying Loan.status, balances, or RepaymentSchedule.
 */
async function addCollectionFollowUp({ loanId, note, outcome, actor }, dependencies = {}) {
  const models = getModels(dependencies);
  const cleanNote = String(note || '').trim();
  const cleanOutcome = String(outcome || 'Contacted').trim();

  if (!cleanNote || cleanNote.length < 3) {
    throw new LadcError(400, 'Collection follow-up note (at least 3 characters) is required.');
  }
  if (!FOLLOW_UP_OUTCOMES.includes(cleanOutcome)) {
    throw new LadcError(400, `Outcome must be one of: ${FOLLOW_UP_OUTCOMES.join(', ')}.`);
  }

  const entry = {
    note: cleanNote,
    outcome: cleanOutcome,
    actorId: actor.sub,
    actorName: actor.userId || actor.name || String(actor.sub),
    role: actor.role,
    at: new Date(),
  };

  const updated = await models.Loan.findOneAndUpdate(
    { loanId: String(loanId || '').trim() },
    { $push: { collectionFollowUps: entry } },
    { new: true },
  );

  if (!updated) {
    throw new LadcError(404, 'Loan not found.');
  }

  await models.AuditLog.create({
    auditId: `AUD-${randomUUID()}`,
    userId: actor.sub,
    employeeName: entry.actorName,
    role: actor.role,
    action: 'Added collection follow-up note',
    module: 'LADC',
    affectedMemberId: updated.memberId,
    relatedRecordId: updated.loanId,
    newValue: `${cleanOutcome}: ${cleanNote}`,
  });

  return {
    loanId: updated.loanId,
    followUp: entry,
    followUpCount: Array.isArray(updated.collectionFollowUps) ? updated.collectionFollowUps.length : 1,
  };
}

module.exports = {
  AGING_BUCKETS,
  FOLLOW_UP_OUTCOMES,
  LadcError,
  addCollectionFollowUp,
  classifyBucket,
  getLoanAgingReport,
};
