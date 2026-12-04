const Loan = require('./Loan');
const RepaymentSchedule = require('./RepaymentSchedule');
const Transaction = require('../payments/Transaction');
const AuditLog = require('../audit/AuditLog');
const { toCentsStrict } = require('../cooperative/loanComputationService');

const DEFAULT_LIMIT = 25;
const MAX_LIMIT = 100;
const MAX_TIMELINE_SOURCE_RECORDS = 500;
const MONEY_FIELDS = Object.freeze([
  ['requestedAmount', 'requestedAmountCents'],
  ['approvedAmount', 'approvedAmountCents'],
  ['releasedAmount', 'releasedAmountCents'],
  ['interestAmount', 'interestAmountCents'],
  ['penaltyAmount', 'penaltyAmountCents'],
  ['remainingBalance', 'remainingBalanceCents'],
  ['monthlyAmortization', 'monthlyAmortizationCents'],
]);

class LoanMonitorError extends Error {
  constructor(statusCode, message) {
    super(message);
    this.name = 'LoanMonitorError';
    this.statusCode = statusCode;
  }
}

function getModels(dependencies = {}) {
  return {
    Loan: dependencies.Loan || Loan,
    RepaymentSchedule: dependencies.RepaymentSchedule || RepaymentSchedule,
    Transaction: dependencies.Transaction || Transaction,
    AuditLog: dependencies.AuditLog || AuditLog,
    now: dependencies.now || (() => new Date()),
  };
}

function parseLimit(raw, fallback = DEFAULT_LIMIT) {
  if (raw == null || String(raw).trim() === '') return fallback;
  const limit = Number(raw);
  if (!Number.isInteger(limit) || limit < 1 || limit > MAX_LIMIT) {
    throw new LoanMonitorError(400, `limit must be an integer between 1 and ${MAX_LIMIT}.`);
  }
  return limit;
}

function parseDateBoundary(raw, label, endOfDay = false) {
  if (raw == null || String(raw).trim() === '') return null;
  const value = String(raw).trim();
  if (!/^\d{4}-\d{2}-\d{2}$/.test(value)) {
    throw new LoanMonitorError(400, `${label} must use YYYY-MM-DD.`);
  }
  const date = new Date(`${value}T00:00:00.000Z`);
  if (Number.isNaN(date.getTime()) || date.toISOString().slice(0, 10) !== value) {
    throw new LoanMonitorError(400, `Invalid ${label} date.`);
  }
  if (endOfDay) date.setUTCHours(23, 59, 59, 999);
  return date;
}

function toIso(value) {
  if (value == null) return null;
  const date = new Date(value);
  return Number.isNaN(date.getTime()) ? null : date.toISOString();
}

function toId(value) {
  return value == null ? null : String(value);
}

function cents(value, label) {
  const result = value == null ? null : toCentsStrict(value.toString());
  if (result == null) {
    throw new LoanMonitorError(500, `${label} is missing, invalid, or outside the safe integer-cent range.`);
  }
  return result;
}

function safeAddCents(left, right, label) {
  const total = left + right;
  if (!Number.isSafeInteger(total)) {
    throw new LoanMonitorError(500, `${label} exceeds the safe integer-cent range.`);
  }
  return total;
}

function serializeLoan(loan) {
  const amounts = {};
  for (const [sourceField, outputField] of MONEY_FIELDS) {
    amounts[outputField] = cents(loan[sourceField], `Loan ${loan.loanId} ${sourceField}`);
  }
  return {
    loanId: loan.loanId,
    memberId: loan.memberId,
    status: loan.status,
    loanTerm: loan.loanTerm,
    applicationDate: toIso(loan.applicationDate),
    approvalDate: toIso(loan.approvalDate),
    releaseDate: toIso(loan.releaseDate),
    nextDueDate: toIso(loan.nextDueDate),
    ...amounts,
  };
}

function encodeCursor(loanId) {
  return Buffer.from(JSON.stringify({ loanId }), 'utf8')
    .toString('base64')
    .replace(/\+/g, '-')
    .replace(/\//g, '_')
    .replace(/=+$/g, '');
}

function decodeCursor(cursor) {
  if (cursor == null || String(cursor).trim() === '') return null;
  if (String(cursor).length > 512) {
    throw new LoanMonitorError(400, 'Invalid pagination cursor.');
  }
  try {
    const rawCursor = String(cursor);
    if (!/^[A-Za-z0-9_-]+$/.test(rawCursor)) throw new Error('Invalid cursor.');
    const normalized = rawCursor.replace(/-/g, '+').replace(/_/g, '/');
    const padded = normalized + '='.repeat((4 - (normalized.length % 4)) % 4);
    const parsed = JSON.parse(Buffer.from(padded, 'base64').toString('utf8'));
    if (
      !parsed ||
      typeof parsed.loanId !== 'string' ||
      parsed.loanId.trim() === '' ||
      Object.keys(parsed).length !== 1 ||
      encodeCursor(parsed.loanId) !== rawCursor
    ) {
      throw new Error('Invalid cursor.');
    }
    return parsed.loanId;
  } catch (_error) {
    throw new LoanMonitorError(400, 'Invalid pagination cursor.');
  }
}

function baseQuery(query, fields) {
  let result = query;
  if (typeof result.select === 'function') result = result.select(fields);
  if (typeof result.lean === 'function') result = result.lean();
  return result;
}

async function getLoanMonitorLoans(query = {}, dependencies = {}) {
  const models = getModels(dependencies);
  if (query.asOf != null) {
    throw new LoanMonitorError(400, 'Historical loan snapshots are not available.');
  }
  if (query.status != null) {
    throw new LoanMonitorError(400, 'Status filtering is unavailable; use the bounded loan list and its current status field.');
  }

  const limit = parseLimit(query.limit);
  const after = decodeCursor(query.after);
  const filter = {};
  if (after) filter.loanId = { $gt: after };
  if (query.memberId != null && String(query.memberId).trim() !== '') {
    filter.memberId = String(query.memberId).trim();
  }

  let findQuery = models.Loan.find(filter);
  if (typeof findQuery.select === 'function') {
    findQuery = findQuery.select([
      'loanId', 'memberId', 'status', 'loanTerm',
      'requestedAmount', 'approvedAmount', 'releasedAmount',
      'interestAmount', 'penaltyAmount', 'remainingBalance',
      'monthlyAmortization', 'applicationDate', 'approvalDate',
      'releaseDate', 'nextDueDate',
    ].join(' '));
  }
  if (typeof findQuery.sort === 'function') findQuery = findQuery.sort({ loanId: 1 });
  if (typeof findQuery.limit === 'function') findQuery = findQuery.limit(limit + 1);
  if (typeof findQuery.lean === 'function') findQuery = findQuery.lean();
  const rows = await findQuery;
  const hasMore = rows.length > limit;
  const page = hasMore ? rows.slice(0, limit) : rows;
  const generatedAt = models.now().toISOString();
  const items = page.map((loan) => ({
    ...serializeLoan(loan),
    generatedAt,
  }));

  return {
    snapshotType: 'current',
    generatedAt,
    amountUnit: 'cents',
    items,
    page: {
      limit,
      hasMore,
      nextCursor: hasMore && page.length > 0 ? encodeCursor(page[page.length - 1].loanId) : null,
    },
    historicalSnapshotAvailable: false,
  };
}

function statusAuditRecord(audit) {
  const action = String(audit.action || '');
  return (
    action.startsWith('Transitioned loan status from ') ||
    action === 'Updated loan application status'
  ) && typeof audit.newValue === 'string';
}

function stageHistoryEvents(loan, auditLogs) {
  const history = Array.isArray(loan.stageHistory) ? loan.stageHistory : [];
  const audits = auditLogs.filter(statusAuditRecord);
  const usedAudits = new Set();
  const historyDuplicates = new Map();
  for (const entry of history) {
    const key = JSON.stringify([
      String(entry.status),
      toId(entry.actorId),
      String(entry.role || ''),
      String(entry.remarks || ''),
      toIso(entry.at),
    ]);
    historyDuplicates.set(key, (historyDuplicates.get(key) || 0) + 1);
  }
  const events = [];

  for (let index = 0; index < history.length; index += 1) {
    const entry = history[index];
    const actorId = toId(entry.actorId);
    const candidates = audits
      .map((audit, auditIndex) => ({ audit, auditIndex }))
      .filter(({ audit, auditIndex }) => (
        !usedAudits.has(auditIndex) &&
        String(audit.newValue) === String(entry.status) &&
        toId(audit.userId) === actorId &&
        String(audit.role || '') === String(entry.role || '') &&
        String(audit.reason || '') === String(entry.remarks || '')
      ));

    if (candidates.length === 1) {
      const { audit, auditIndex } = candidates[0];
      usedAudits.add(auditIndex);
      const duplicateKey = JSON.stringify([
        String(entry.status),
        actorId,
        String(entry.role || ''),
        String(entry.remarks || ''),
        toIso(entry.at),
      ]);
      const duplicate = historyDuplicates.get(duplicateKey) > 1;
      const integrityFlags = [];
      if (duplicate) integrityFlags.push('duplicate_stage_history_record');
      if (!toIso(entry.at) || !toIso(audit.createdAt)) {
        integrityFlags.push('status_event_timestamp_missing');
      }
      events.push({
        type: 'status_transition',
        eventAt: toIso(entry.at),
        status: entry.status,
        previousStatus: typeof audit.previousValue === 'string' ? audit.previousValue : null,
        actorId,
        role: entry.role,
        remarks: entry.remarks || '',
        sources: [
          { type: 'Loan.stageHistory', timestamp: toIso(entry.at) },
          { type: 'AuditLog', auditId: audit.auditId, timestamp: toIso(audit.createdAt) },
        ],
        historyEntryId: toId(entry._id),
        correlation: duplicate ? 'duplicate' : 'corroborated',
        timestampDisagreement: Boolean(
          toIso(entry.at) &&
          toIso(audit.createdAt) &&
          toIso(entry.at) !== toIso(audit.createdAt)
        ),
        integrityFlags,
        integrityFlag: integrityFlags[0] || null,
      });
    } else {
      const ambiguous = candidates.length > 1 || audits.some((audit, auditIndex) => (
        !usedAudits.has(auditIndex) &&
        String(audit.newValue) === String(entry.status) &&
        toId(audit.userId) === actorId &&
        String(audit.role || '') === String(entry.role || '')
      ));
      const duplicateKey = JSON.stringify([
        String(entry.status),
        actorId,
        String(entry.role || ''),
        String(entry.remarks || ''),
        toIso(entry.at),
      ]);
      const duplicate = historyDuplicates.get(duplicateKey) > 1;
      const integrityFlags = [];
      if (ambiguous) integrityFlags.push('status_history_correlation_ambiguous');
      if (duplicate) integrityFlags.push('duplicate_stage_history_record');
      if (!toIso(entry.at)) integrityFlags.push('stage_history_missing_timestamp');
      events.push({
        type: 'status_transition',
        eventAt: toIso(entry.at),
        status: entry.status,
        previousStatus: null,
        actorId,
        role: entry.role,
        remarks: entry.remarks || '',
        historyEntryId: toId(entry._id),
        sources: [{ type: 'Loan.stageHistory', timestamp: toIso(entry.at) }],
        correlation: ambiguous ? 'ambiguous' : duplicate ? 'duplicate' : 'stage_history_only',
        integrityFlags,
        integrityFlag: integrityFlags[0] || null,
      });
    }
  }

  audits.forEach((audit, auditIndex) => {
    if (usedAudits.has(auditIndex)) return;
    const statusConflict = history.some((entry) => (
      String(entry.status) === String(audit.newValue) &&
      toId(entry.actorId) === toId(audit.userId) &&
      String(entry.role || '') === String(audit.role || '')
    ));
    const integrityFlags = [];
    if (statusConflict) integrityFlags.push('status_history_conflict');
    if (!toIso(audit.createdAt)) integrityFlags.push('audit_status_event_missing_timestamp');
    events.push({
      type: 'status_transition',
      eventAt: toIso(audit.createdAt),
      status: audit.newValue,
      previousStatus: typeof audit.previousValue === 'string' ? audit.previousValue : null,
      actorId: toId(audit.userId),
      role: audit.role || null,
      remarks: audit.reason || '',
      sources: [{ type: 'AuditLog', auditId: audit.auditId, timestamp: toIso(audit.createdAt) }],
      correlation: statusConflict ? 'conflicting' : 'audit_only',
      integrityFlags,
      integrityFlag: integrityFlags[0] || null,
    });
  });

  return events;
}

function repaymentPostingEvidence(transaction) {
  const posting = transaction.repaymentPosting;
  if (!posting || !Array.isArray(posting.allocations) || posting.allocations.length === 0) {
    return { valid: false, reason: 'repayment_posting_evidence_missing' };
  }
  if (!Number.isSafeInteger(posting.amountCents) || posting.amountCents <= 0) {
    return { valid: false, reason: 'repayment_posting_amount_invalid' };
  }

  const transactionCents = cents(transaction.amount, `Transaction ${transaction.transactionId} amount`);
  if (transactionCents !== posting.amountCents) {
    return { valid: false, reason: 'repayment_posting_amount_mismatch' };
  }

  let allocatedCents = 0;
  for (const allocation of posting.allocations) {
    const values = [
      allocation.amountCents,
      allocation.previousPaidAmountCents,
      allocation.previousRemainingAmountCents,
      allocation.resultingPaidAmountCents,
      allocation.resultingRemainingAmountCents,
    ];
    if (values.some((value) => !Number.isSafeInteger(value) || value < 0) ||
      allocation.amountCents <= 0 ||
      allocation.resultingPaidAmountCents - allocation.previousPaidAmountCents !== allocation.amountCents ||
      allocation.previousRemainingAmountCents - allocation.resultingRemainingAmountCents !== allocation.amountCents
    ) {
      return { valid: false, reason: 'repayment_allocation_invalid' };
    }
    allocatedCents = safeAddCents(allocatedCents, allocation.amountCents, 'Repayment allocation total');
  }
  if (allocatedCents !== posting.amountCents) {
    return { valid: false, reason: 'repayment_allocation_total_mismatch' };
  }
  return { valid: true, amountCents: posting.amountCents, postingId: posting.postingId };
}

function transactionEvents(transactions) {
  const events = [];
  for (const transaction of transactions) {
    if (transaction.transactionType !== 'Loan Repayment') continue;

    if (!['Posted', 'Reversed'].includes(transaction.status)) {
      events.push({
        type: 'repayment_workflow_record',
        eventAt: null,
        transactionId: transaction.transactionId,
        status: transaction.status,
        sources: [{ type: 'Transaction', transactionId: transaction.transactionId, timestamp: null }],
        integrityFlag: 'workflow_status_has_no_persisted_status_event_timestamp',
      });
      continue;
    }

    const posting = repaymentPostingEvidence(transaction);
    const postedAt = toIso(transaction.postedAt);
    events.push({
      type: posting.valid ? 'repayment_posted' : 'repayment_posting_exception',
      eventAt: postedAt,
      transactionId: transaction.transactionId,
      currentTransactionStatus: transaction.status,
      postingStatus: 'Posted',
      amountCents: posting.valid ? posting.amountCents : null,
      postingId: posting.valid ? posting.postingId : null,
      allocationCount: Array.isArray(transaction.repaymentPosting?.allocations)
        ? transaction.repaymentPosting.allocations.length
        : 0,
      loanAfterStatus: transaction.repaymentPosting?.loanAfter?.status || null,
      sources: [{
        type: 'Transaction.repaymentPosting',
        transactionId: transaction.transactionId,
        timestamp: postedAt,
      }],
      integrityFlags: [
        !postedAt ? 'posted_repayment_missing_posted_at' : null,
        posting.reason || null,
      ].filter(Boolean),
      integrityFlag: !postedAt
        ? 'posted_repayment_missing_posted_at'
        : posting.reason || null,
    });

    const reversal = transaction.repaymentReversal || {};
    if (reversal.status === 'Requested') {
      events.push({
        type: 'repayment_reversal_requested',
        eventAt: toIso(reversal.requestedAt),
        transactionId: transaction.transactionId,
        reason: reversal.requestReason || '',
        sources: [{
          type: 'Transaction.repaymentReversal',
          transactionId: transaction.transactionId,
          timestamp: toIso(reversal.requestedAt),
        }],
        integrityFlag: toIso(reversal.requestedAt) ? null : 'reversal_request_missing_timestamp',
      });
    }
    if (reversal.status === 'Rejected') {
      events.push({
        type: 'repayment_reversal_rejected',
        eventAt: toIso(reversal.reviewedAt),
        transactionId: transaction.transactionId,
        reason: reversal.reviewReason || '',
        sources: [{
          type: 'Transaction.repaymentReversal',
          transactionId: transaction.transactionId,
          timestamp: toIso(reversal.reviewedAt),
        }],
        integrityFlag: toIso(reversal.reviewedAt) ? null : 'reversal_review_missing_timestamp',
      });
    }
    if (reversal.status === 'Approved') {
      const validReversal = transaction.status === 'Reversed' &&
        posting.valid &&
        Boolean(toIso(transaction.postedAt)) &&
        Boolean(toIso(reversal.reviewedAt)) &&
        Boolean(String(reversal.reversalReference || '').trim());
      events.push({
        type: validReversal ? 'repayment_reversal_approved' : 'repayment_reversal_exception',
        eventAt: toIso(reversal.reviewedAt),
        transactionId: transaction.transactionId,
        reversalReference: reversal.reversalReference || null,
        reason: reversal.reviewReason || '',
        amountCents: posting.valid ? posting.amountCents : null,
        sources: [{
          type: 'Transaction.repaymentReversal',
          transactionId: transaction.transactionId,
          timestamp: toIso(reversal.reviewedAt),
        }],
        integrityFlag: validReversal ? null : 'approved_reversal_evidence_inconsistent',
      });
    }
    if (transaction.status === 'Reversed' && reversal.status !== 'Approved') {
      events.push({
        type: 'repayment_reversal_exception',
        eventAt: toIso(reversal.reviewedAt),
        transactionId: transaction.transactionId,
        sources: [{
          type: 'Transaction.repaymentReversal',
          transactionId: transaction.transactionId,
          timestamp: toIso(reversal.reviewedAt),
        }],
        integrityFlag: 'reversed_transaction_missing_approved_reversal_evidence',
      });
    }
  }
  return events;
}

function scheduleEvents(schedules) {
  return schedules.map((schedule) => ({
    type: 'schedule_current_state',
    eventAt: null,
    scheduleId: toId(schedule._id),
    dueDate: toIso(schedule.dueDate),
    paymentStatus: schedule.paymentStatus,
    principalAmountCents: cents(schedule.principalAmount, `Schedule ${schedule._id} principalAmount`),
    interestAmountCents: cents(schedule.interestAmount, `Schedule ${schedule._id} interestAmount`),
    totalAmortizationCents: cents(schedule.totalAmortization, `Schedule ${schedule._id} totalAmortization`),
    paidAmountCents: cents(schedule.paidAmount, `Schedule ${schedule._id} paidAmount`),
    remainingAmountCents: cents(schedule.remainingAmount, `Schedule ${schedule._id} remainingAmount`),
    sources: [{ type: 'RepaymentSchedule', scheduleId: toId(schedule._id), timestamp: null }],
    integrityFlag: toIso(schedule.dueDate) ? null : 'schedule_due_date_missing_or_invalid',
  }));
}

function followUpEvents(loan) {
  const followUps = Array.isArray(loan.collectionFollowUps) ? loan.collectionFollowUps : [];
  return followUps.map((followUp) => ({
    type: 'collection_follow_up',
    eventAt: toIso(followUp.at),
    actorId: toId(followUp.actorId),
    actorName: followUp.actorName || '',
    role: followUp.role || null,
    outcome: followUp.outcome || '',
    note: followUp.note || '',
    sources: [{ type: 'Loan.collectionFollowUps', timestamp: toIso(followUp.at) }],
    integrityFlag: toIso(followUp.at) ? null : 'follow_up_missing_timestamp',
  }));
}

function releaseEvents(transactions, auditLogs) {
  const disbursements = transactions.filter((transaction) => transaction.transactionType === 'Loan Disbursement');
  const releaseAudits = auditLogs.filter((audit) => audit.action === 'Released approved loan');

  if (disbursements.length === 1 && releaseAudits.length === 1) {
    const [transaction] = disbursements;
    const [audit] = releaseAudits;
    const postedAt = toIso(transaction.postedAt);
    const auditAt = toIso(audit.createdAt);
    const consistent = transaction.status === 'Posted' && Boolean(postedAt);
    return [{
      type: consistent ? 'loan_release' : 'loan_release_exception',
      eventAt: postedAt,
      transactionId: transaction.transactionId,
      status: transaction.status,
      amountCents: cents(transaction.amount, `Transaction ${transaction.transactionId} amount`),
      previousStatus: typeof audit.previousValue === 'string' ? audit.previousValue : null,
      newStatus: typeof audit.newValue === 'string' ? audit.newValue : null,
      actorId: toId(audit.userId),
      role: audit.role || null,
      sources: [
        { type: 'Transaction', transactionId: transaction.transactionId, timestamp: postedAt },
        { type: 'AuditLog', auditId: audit.auditId, timestamp: auditAt },
      ],
      correlation: 'corroborated_by_loan_link',
      timestampDisagreement: Boolean(postedAt && auditAt && postedAt !== auditAt),
      integrityFlag: !consistent
        ? 'release_transaction_status_or_timestamp_invalid'
        : !auditAt
          ? 'release_audit_missing_timestamp'
          : null,
    }];
  }

  const ambiguous = disbursements.length > 1 || releaseAudits.length > 1;
  return [
    ...disbursements.map((transaction) => ({
      type: 'loan_disbursement',
      eventAt: transaction.status === 'Posted' ? toIso(transaction.postedAt) : null,
      transactionId: transaction.transactionId,
      status: transaction.status,
      amountCents: cents(transaction.amount, `Transaction ${transaction.transactionId} amount`),
      sources: [{
        type: 'Transaction',
        transactionId: transaction.transactionId,
        timestamp: toIso(transaction.postedAt),
      }],
      correlation: ambiguous ? 'ambiguous' : 'transaction_only',
      integrityFlag: ambiguous
        ? 'release_source_correlation_ambiguous'
        : 'release_audit_evidence_missing',
    })),
    ...releaseAudits.map((audit) => ({
      type: 'loan_release_audit',
      eventAt: toIso(audit.createdAt),
      previousStatus: typeof audit.previousValue === 'string' ? audit.previousValue : null,
      newStatus: typeof audit.newValue === 'string' ? audit.newValue : null,
      actorId: toId(audit.userId),
      role: audit.role || null,
      sources: [{ type: 'AuditLog', auditId: audit.auditId, timestamp: toIso(audit.createdAt) }],
      correlation: ambiguous ? 'ambiguous' : 'audit_only',
      integrityFlag: ambiguous
        ? 'release_source_correlation_ambiguous'
        : 'release_transaction_evidence_missing',
    })),
  ];
}

function compareEvents(left, right) {
  const leftTime = left.eventAt ? Date.parse(left.eventAt) : Number.NEGATIVE_INFINITY;
  const rightTime = right.eventAt ? Date.parse(right.eventAt) : Number.NEGATIVE_INFINITY;
  if (leftTime !== rightTime) return rightTime - leftTime;
  return String(left.type).localeCompare(String(right.type)) ||
    String(left.transactionId || left.scheduleId || left.sources?.[0]?.auditId || '').localeCompare(
      String(right.transactionId || right.scheduleId || right.sources?.[0]?.auditId || ''),
    );
}

function applyEventDateRange(events, startDate, endDate) {
  if (!startDate && !endDate) return { events, unfilterableEventCount: 0 };
  const filtered = [];
  let unfilterableEventCount = 0;
  for (const event of events) {
    if (!event.eventAt) {
      unfilterableEventCount += 1;
      continue;
    }
    const eventTime = Date.parse(event.eventAt);
    if (startDate && eventTime < startDate.getTime()) continue;
    if (endDate && eventTime > endDate.getTime()) continue;
    filtered.push(event);
  }
  return { events: filtered, unfilterableEventCount };
}

async function getLoanTimeline(loanId, query = {}, dependencies = {}) {
  const models = getModels(dependencies);
  if (query.asOf != null) {
    throw new LoanMonitorError(400, 'Historical loan snapshots are not available.');
  }
  if (!loanId || !String(loanId).trim()) {
    throw new LoanMonitorError(400, 'A loanId is required.');
  }
  const limit = parseLimit(query.limit, 50);
  const page = query.page == null || String(query.page).trim() === '' ? 1 : Number(query.page);
  const skip = (page - 1) * limit;
  if (
    !Number.isInteger(page) ||
    page < 1 ||
    !Number.isSafeInteger(skip) ||
    !Number.isSafeInteger(skip + limit)
  ) {
    throw new LoanMonitorError(400, 'page must be a positive safe integer.');
  }
  const startDate = parseDateBoundary(query.startDate, 'startDate');
  const endDate = parseDateBoundary(query.endDate, 'endDate', true);
  if (startDate && endDate && startDate > endDate) {
    throw new LoanMonitorError(400, 'startDate cannot be after endDate.');
  }

  const loanQuery = baseQuery(
    models.Loan.findOne({ loanId: String(loanId).trim() }),
    [
      'loanId', 'memberId', 'status', 'loanTerm',
      'requestedAmount', 'approvedAmount', 'releasedAmount',
      'interestAmount', 'penaltyAmount', 'remainingBalance',
      'monthlyAmortization', 'applicationDate', 'approvalDate',
      'releaseDate', 'nextDueDate', 'stageHistory', 'collectionFollowUps',
    ].join(' '),
  );
  const loan = await loanQuery;
  if (!loan) throw new LoanMonitorError(404, 'Loan not found.');

  let schedulesQuery = models.RepaymentSchedule.find({ loanId: loan._id });
  if (typeof schedulesQuery.sort === 'function') schedulesQuery = schedulesQuery.sort({ dueDate: 1 });
  if (typeof schedulesQuery.limit === 'function') {
    schedulesQuery = schedulesQuery.limit(MAX_TIMELINE_SOURCE_RECORDS + 1);
  }
  schedulesQuery = baseQuery(
    schedulesQuery,
    '_id loanId dueDate principalAmount interestAmount totalAmortization paidAmount remainingAmount paymentStatus',
  );

  let transactionsQuery = models.Transaction.find({
    relatedLoanId: loan._id,
    transactionType: { $in: ['Loan Disbursement', 'Loan Repayment'] },
  });
  if (typeof transactionsQuery.sort === 'function') {
    transactionsQuery = transactionsQuery.sort({ postedAt: -1, _id: -1 });
  }
  if (typeof transactionsQuery.limit === 'function') {
    transactionsQuery = transactionsQuery.limit(MAX_TIMELINE_SOURCE_RECORDS + 1);
  }
  transactionsQuery = baseQuery(
    transactionsQuery,
    [
      '_id transactionId transactionType amount status transactionDate postedAt',
      'repaymentPosting repaymentReversal createdAt',
    ].join(' '),
  );

  let auditQuery = models.AuditLog.find({ relatedRecordId: loan.loanId, module: 'Loans' });
  if (typeof auditQuery.sort === 'function') auditQuery = auditQuery.sort({ createdAt: -1, _id: -1 });
  if (typeof auditQuery.limit === 'function') {
    auditQuery = auditQuery.limit(MAX_TIMELINE_SOURCE_RECORDS + 1);
  }
  auditQuery = baseQuery(
    auditQuery,
    '_id auditId userId role action relatedRecordId previousValue newValue reason createdAt',
  );

  const [scheduleRows, transactionRows, auditRows] = await Promise.all([
    schedulesQuery,
    transactionsQuery,
    auditQuery,
  ]);
  const truncatedSources = [];
  if (scheduleRows.length > MAX_TIMELINE_SOURCE_RECORDS) truncatedSources.push('RepaymentSchedule');
  if (transactionRows.length > MAX_TIMELINE_SOURCE_RECORDS) truncatedSources.push('Transaction');
  if (auditRows.length > MAX_TIMELINE_SOURCE_RECORDS) truncatedSources.push('AuditLog');
  const schedules = scheduleRows.slice(0, MAX_TIMELINE_SOURCE_RECORDS);
  const transactions = transactionRows.slice(0, MAX_TIMELINE_SOURCE_RECORDS);
  const auditLogs = auditRows.slice(0, MAX_TIMELINE_SOURCE_RECORDS);
  const events = [
    ...stageHistoryEvents(loan, auditLogs),
    ...releaseEvents(transactions, auditLogs),
    ...followUpEvents(loan),
    ...transactionEvents(transactions),
    ...scheduleEvents(schedules),
  ];
  events.sort(compareEvents);

  const ranged = applyEventDateRange(events, startDate, endDate);
  const total = ranged.events.length;
  const pageEvents = ranged.events.slice(skip, skip + limit);
  const hasMore = skip + limit < total;
  const current = serializeLoan(loan);
  current.generatedAt = models.now().toISOString();
  const paidPosting = loan.status === 'Paid'
    ? events.find((event) => (
      event.type === 'repayment_posted' &&
      event.currentTransactionStatus === 'Posted' &&
      event.loanAfterStatus === 'Paid' &&
      event.eventAt
    ))
    : null;
  current.closureEvidence = {
    currentStatusIsPaid: loan.status === 'Paid',
    paidAt: paidPosting ? paidPosting.eventAt : null,
    source: paidPosting ? 'M11 repaymentPosting.loanAfter.status' : null,
    timestampAvailable: Boolean(paidPosting),
    integrityFlag: loan.status === 'Paid' && !paidPosting
      ? 'qualifying_paid_posting_not_found_in_available_evidence'
      : null,
  };

  return {
    snapshotType: 'current',
    generatedAt: current.generatedAt,
    amountUnit: 'cents',
    currentLoan: current,
    timeline: {
      events: pageEvents,
      page: {
        page,
        limit,
        total: truncatedSources.length === 0 ? total : null,
        availableEventCount: total,
        hasMore,
      },
      eventDateRange: {
        startDate: startDate ? startDate.toISOString() : null,
        endDate: endDate ? endDate.toISOString() : null,
        boundaries: 'inclusive UTC',
      },
      unfilterableEventCount: ranged.unfilterableEventCount,
      historyCompleteness: {
        stageHistoryPresent: Array.isArray(loan.stageHistory) && loan.stageHistory.length > 0,
        stageHistoryArrayAvailable: Array.isArray(loan.stageHistory),
        auditStatusEventCount: auditLogs.filter(statusAuditRecord).length,
        sourceHistoryMayBePartial: true,
        truncatedSources,
        sourceRecordLimit: MAX_TIMELINE_SOURCE_RECORDS,
        crossCollectionSnapshotConsistent: false,
      },
      historicalSnapshotAvailable: false,
    },
  };
}

module.exports = {
  LoanMonitorError,
  getLoanMonitorLoans,
  getLoanTimeline,
  cents,
  safeAddCents,
};
