const Transaction = require('../payments/Transaction');
const JournalEntry = require('../accounting/JournalEntry');
const GeneralLedger = require('../accounting/GeneralLedger');
const {
  computeTrialBalanceCents,
} = require('../accounting/accountingService');
const { toCentsStrict } = require('../cooperative/loanComputationService');

const UTC_DATE = /^\d{4}-\d{2}-\d{2}$/;
const UTC_TIMESTAMP = /^\d{4}-\d{2}-\d{2}T(?:[01]\d|2[0-3]):[0-5]\d:[0-5]\d(?:\.\d{1,3})?Z$/;
const TRANSACTION_STATUSES = [
  'Pending',
  'For Verification',
  'Posted',
  'Returned',
  'Cancelled',
  'Reversed',
];
const TRANSACTION_PROJECTION = [
  '_id',
  'transactionId',
  'referenceNumber',
  'memberId',
  'userId',
  'transactionType',
  'voucherType',
  'amount',
  'paymentMethod',
  'relatedLoanId',
  'status',
  'transactionDate',
  'postedAt',
  'repaymentPosting',
  'repaymentReversal',
].join(' ');

class SubsidiaryLedgerError extends Error {
  constructor(statusCode, message) {
    super(message);
    this.name = 'SubsidiaryLedgerError';
    this.statusCode = statusCode;
  }
}

function getDependencies(dependencies = {}) {
  return {
    Transaction: dependencies.Transaction || Transaction,
    JournalEntry: dependencies.JournalEntry || JournalEntry,
    GeneralLedger: dependencies.GeneralLedger || GeneralLedger,
    computeTrialBalanceCents: dependencies.computeTrialBalanceCents || computeTrialBalanceCents,
    now: dependencies.now || (() => new Date()),
  };
}

function requireString(value, label) {
  if (typeof value !== 'string' || value.trim() === '') {
    throw new SubsidiaryLedgerError(400, `${label} must be a non-empty string.`);
  }
  return value.trim();
}

function validDateOnly(value) {
  if (!UTC_DATE.test(value)) return false;
  const date = new Date(`${value}T00:00:00.000Z`);
  return !Number.isNaN(date.getTime()) && date.toISOString().slice(0, 10) === value;
}

function utcDate(year, monthIndex, day) {
  const date = new Date(0);
  date.setUTCFullYear(year, monthIndex, day);
  date.setUTCHours(0, 0, 0, 0);
  return date;
}

function parseScope(query = {}) {
  if (!query || typeof query !== 'object' || Array.isArray(query)) {
    throw new SubsidiaryLedgerError(400, 'A report scope is required.');
  }

  const hasPeriod = query.period !== undefined;
  const hasAsOf = query.asOf !== undefined;
  const hasStartDate = query.startDate !== undefined;
  const hasEndDate = query.endDate !== undefined;
  const scopeCount = Number(hasPeriod) + Number(hasAsOf) +
    Number(hasStartDate || hasEndDate);

  if (scopeCount !== 1 || hasStartDate !== hasEndDate) {
    throw new SubsidiaryLedgerError(
      400,
      'Specify exactly one scope: period, asOf, or both startDate and endDate.',
    );
  }

  if (hasPeriod) {
    const period = requireString(query.period, 'period');
    if (!/^\d{4}-(0[1-9]|1[0-2])$/.test(period)) {
      throw new SubsidiaryLedgerError(400, 'period must use YYYY-MM format.');
    }
    const [year, month] = period.split('-').map(Number);
    const startDate = utcDate(year, month - 1, 1);
    const endDate = new Date(utcDate(year, month, 1).getTime() - 1);
    return {
      type: 'periodActivity',
      period,
      transactionWindow: { startDate, endDate },
      transactionDateBasis: 'postedAt UTC calendar month',
      glScope: { period },
      glFilter: { accountingPeriod: period },
      glDateBasis: 'accountingPeriod',
    };
  }

  if (hasAsOf) {
    const rawAsOf = requireString(query.asOf, 'asOf');
    if (!UTC_TIMESTAMP.test(rawAsOf) || !validDateOnly(rawAsOf.slice(0, 10))) {
      throw new SubsidiaryLedgerError(400, 'asOf must be a valid ISO-8601 UTC timestamp ending in Z.');
    }
    const asOf = new Date(rawAsOf);
    if (Number.isNaN(asOf.getTime())) {
      throw new SubsidiaryLedgerError(400, 'asOf must be a valid ISO-8601 UTC timestamp ending in Z.');
    }
    return {
      type: 'cumulativeAsOfPosition',
      asOf: asOf.toISOString(),
      glScope: { asOf },
      glFilter: { postingDate: { $lte: asOf } },
      glDateBasis: 'postingDate at or before asOf',
      transactionDateBasis: 'unavailable for historical lifecycle reconstruction',
      transactionWindow: null,
    };
  }

  const startDate = requireString(query.startDate, 'startDate');
  const endDate = requireString(query.endDate, 'endDate');
  if (!validDateOnly(startDate) || !validDateOnly(endDate)) {
    throw new SubsidiaryLedgerError(400, 'startDate and endDate must be valid YYYY-MM-DD UTC dates.');
  }
  if (startDate > endDate) {
    throw new SubsidiaryLedgerError(400, 'startDate cannot be after endDate.');
  }
  const startInstant = new Date(`${startDate}T00:00:00.000Z`);
  const endInstant = new Date(`${endDate}T23:59:59.999Z`);
  return {
    type: 'postingDateActivity',
    startDate,
    endDate,
    transactionWindow: { startDate: startInstant, endDate: endInstant },
    transactionDateBasis: 'postedAt UTC, inclusive calendar dates',
    glScope: { startDate: startInstant, endDate: endInstant },
    glFilter: { postingDate: { $gte: startInstant, $lte: endInstant } },
    glDateBasis: 'postingDate, inclusive UTC calendar dates',
  };
}

function requireCurrency() {
  if (process.env.COOPERATIVE_BASE_CURRENCY !== 'PHP') {
    throw new SubsidiaryLedgerError(
      503,
      'M13 is disabled until COOPERATIVE_BASE_CURRENCY is explicitly configured as PHP.',
    );
  }
  return 'PHP';
}

function safeAddCents(left, right, label) {
  const total = left + right;
  if (!Number.isSafeInteger(total)) {
    throw new SubsidiaryLedgerError(500, `${label} exceeds the safe integer-cent range.`);
  }
  return total;
}

function strictCents(value, label) {
  const cents = toCentsStrict(value == null ? null : value.toString());
  if (cents === null) {
    throw new SubsidiaryLedgerError(
      500,
      `${label} is not a valid non-negative amount with at most two decimal places.`,
    );
  }
  return cents;
}

function validDate(value) {
  if (!value) return null;
  const date = value instanceof Date ? value : new Date(value);
  return Number.isNaN(date.getTime()) ? null : date;
}

function inWindow(value, window) {
  const date = validDate(value);
  return Boolean(
    date &&
    window &&
    date.getTime() >= window.startDate.getTime() &&
    date.getTime() <= window.endDate.getTime(),
  );
}

function transactionEventFilter(scope, extra = {}) {
  if (!scope.transactionWindow) {
    throw new SubsidiaryLedgerError(
      400,
      'Transaction entries do not support historical asOf reconstruction; use period or date-range scope.',
    );
  }
  const range = {
    $gte: scope.transactionWindow.startDate,
    $lte: scope.transactionWindow.endDate,
  };
  return {
    ...extra,
    status: { $in: ['Posted', 'Reversed'] },
    $or: [
      { postedAt: range },
      {
        'repaymentReversal.status': 'Approved',
        'repaymentReversal.reviewedAt': range,
      },
    ],
  };
}

function addException(exceptions, transaction, code, message) {
  exceptions.push({
    transactionId: transaction.transactionId,
    sourceRecordId: String(transaction._id),
    code,
    message,
  });
}

function validateRepaymentAllocationEvidence(transaction, transactionCents, exceptions) {
  const posting = transaction.repaymentPosting;
  if (!posting) {
    if (transaction.transactionType === 'Loan Repayment') {
      addException(
        exceptions,
        transaction,
        'repayment_allocations_unavailable',
        'No persisted M11 installment allocation evidence is available; no principal/interest split was inferred.',
      );
      return { status: 'unavailable', allocations: [] };
    }
    return null;
  }

  if (!Number.isSafeInteger(posting.amountCents) || posting.amountCents !== transactionCents) {
    addException(
      exceptions,
      transaction,
      'repayment_amount_mismatch',
      'Persisted M11 posting amount does not match the transaction amount.',
    );
    return { status: 'mismatch', allocations: [] };
  }

  if (!Array.isArray(posting.allocations)) {
    addException(
      exceptions,
      transaction,
      'repayment_allocations_unavailable',
      'Persisted M11 allocation evidence is unavailable.',
    );
    return { status: 'unavailable', allocations: [] };
  }

  let allocatedCents = 0;
  const allocations = [];
  for (const allocation of posting.allocations) {
    if (!Number.isSafeInteger(allocation.amountCents) || allocation.amountCents < 1) {
      addException(
        exceptions,
        transaction,
        'repayment_allocation_invalid',
        'Persisted M11 allocation contains an invalid amount.',
      );
      return { status: 'mismatch', allocations: [] };
    }
    allocatedCents = safeAddCents(allocatedCents, allocation.amountCents, 'M11 allocation total');
    allocations.push({
      scheduleId: allocation.scheduleId ? String(allocation.scheduleId) : null,
      dueDate: validDate(allocation.dueDate)?.toISOString() || null,
      amountCents: allocation.amountCents,
    });
  }

  if (allocatedCents !== transactionCents || posting.amountCents !== allocatedCents) {
    addException(
      exceptions,
      transaction,
      'repayment_allocation_total_mismatch',
      'Persisted M11 allocation total does not equal the transaction amount.',
    );
    return { status: 'mismatch', allocations };
  }

  return { status: 'verified', allocations };
}

function transactionEvents(transaction, scope, exceptions) {
  const status = transaction.status;
  const reversal = transaction.repaymentReversal || {};
  const postedAt = validDate(transaction.postedAt);
  const hasApprovedM11Reversal = (
    status === 'Reversed' &&
    reversal.status === 'Approved' &&
    Boolean(reversal.reversalReference)
  );

  if (status === 'Reversed' && !hasApprovedM11Reversal) {
    addException(
      exceptions,
      transaction,
      'reversal_evidence_unavailable',
      'Reversed transaction lacks approved M11 reversal evidence; no activity amount was inferred.',
    );
    return { events: [], allocationEvidence: null };
  }
  if (!['Posted', 'Reversed'].includes(status)) {
    return { events: [], allocationEvidence: null };
  }
  if (!postedAt) {
    addException(
      exceptions,
      transaction,
      'posted_at_unavailable',
      'Posted transaction has no valid postedAt timestamp.',
    );
    return { events: [], allocationEvidence: null };
  }

  const amountCents = strictCents(transaction.amount, 'Transaction amount');
  const allocationEvidence = validateRepaymentAllocationEvidence(
    transaction,
    amountCents,
    exceptions,
  );
  const events = [];
  if (inWindow(postedAt, scope.transactionWindow)) {
    events.push({
      eventType: 'posted',
      occurredAt: postedAt.toISOString(),
      amountCents,
    });
  }

  if (hasApprovedM11Reversal) {
    const reviewedAt = validDate(reversal.reviewedAt);
    const posting = transaction.repaymentPosting;
    if (
      !reviewedAt ||
      !posting ||
      !Number.isSafeInteger(posting.amountCents) ||
      posting.amountCents !== amountCents
    ) {
      addException(
        exceptions,
        transaction,
        'approved_reversal_evidence_incomplete',
        'Approved M11 reversal lacks complete posting amount or review timestamp evidence.',
      );
    } else if (inWindow(reviewedAt, scope.transactionWindow)) {
      events.push({
        eventType: 'approvedReversal',
        occurredAt: reviewedAt.toISOString(),
        reversalReference: reversal.reversalReference,
        amountCents,
      });
    }
  } else if (reversal.status === 'Approved') {
    addException(
      exceptions,
      transaction,
      'reversal_status_conflict',
      'Approved reversal metadata conflicts with the transaction status.',
    );
  }

  return { events, allocationEvidence };
}

function createEventSummary() {
  return {
    available: true,
    eventCount: 0,
    postedEventCount: 0,
    postedAmountCents: 0,
    approvedReversalEventCount: 0,
    approvedReversalAmountCents: 0,
    byTransactionType: {},
    exceptions: [],
  };
}

function accumulateTransactionEvents(summary, transaction, scope) {
  const { events } = transactionEvents(transaction, scope, summary.exceptions);
  for (const event of events) {
    const type = String(transaction.transactionType || 'Unspecified');
    if (!summary.byTransactionType[type]) {
      summary.byTransactionType[type] = {
        postedEventCount: 0,
        postedAmountCents: 0,
        approvedReversalEventCount: 0,
        approvedReversalAmountCents: 0,
      };
    }
    const typeSummary = summary.byTransactionType[type];
    summary.eventCount += 1;
    if (!Number.isSafeInteger(summary.eventCount)) {
      throw new SubsidiaryLedgerError(500, 'Transaction event count exceeds the safe integer range.');
    }
    if (event.eventType === 'posted') {
      summary.postedEventCount += 1;
      summary.postedAmountCents = safeAddCents(
        summary.postedAmountCents,
        event.amountCents,
        'Posted transaction amount total',
      );
      typeSummary.postedEventCount += 1;
      typeSummary.postedAmountCents = safeAddCents(
        typeSummary.postedAmountCents,
        event.amountCents,
        `${type} posted amount total`,
      );
    } else {
      summary.approvedReversalEventCount += 1;
      summary.approvedReversalAmountCents = safeAddCents(
        summary.approvedReversalAmountCents,
        event.amountCents,
        'Approved reversal amount total',
      );
      typeSummary.approvedReversalEventCount += 1;
      typeSummary.approvedReversalAmountCents = safeAddCents(
        typeSummary.approvedReversalAmountCents,
        event.amountCents,
        `${type} approved reversal total`,
      );
    }
  }
}

async function summarizeTransactionEvents(models, scope) {
  const summary = createEventSummary();
  const cursor = models.Transaction.find(
    transactionEventFilter(scope),
  ).select(TRANSACTION_PROJECTION).lean().cursor();
  for await (const transaction of cursor) {
    accumulateTransactionEvents(summary, transaction, scope);
  }
  return summary;
}

async function getWorkflowSnapshot(models, generatedAt) {
  const statuses = await Promise.all(
    TRANSACTION_STATUSES.map(async (status) => [
      status,
      await models.Transaction.countDocuments({ status }),
    ]),
  );
  return {
    asOf: generatedAt.toISOString(),
    basis: 'current Transaction.status snapshot; not scoped to the requested reporting period',
    counts: Object.fromEntries(statuses),
  };
}

async function getGlLineageCounts(models, scope, trialBalance) {
  const linkedGlLineCount = await models.GeneralLedger.countDocuments({
    ...scope.glFilter,
    transactionId: { $ne: null },
  });
  if (!Number.isSafeInteger(linkedGlLineCount) || linkedGlLineCount > trialBalance.sourceEntryCount) {
    throw new SubsidiaryLedgerError(500, 'M05 GL lineage count is inconsistent with its Trial Balance source count.');
  }
  return {
    glLineCount: trialBalance.sourceEntryCount,
    linesWithTransactionReference: linkedGlLineCount,
    linesWithoutTransactionReference: trialBalance.sourceEntryCount - linkedGlLineCount,
    note: 'Reference counts do not alter or filter M05 Trial Balance totals.',
  };
}

async function getSubsidiaryLedgerSummary(query = {}, dependencies = {}) {
  const models = getDependencies(dependencies);
  const scope = parseScope(query);
  const currency = requireCurrency();
  const generatedAt = new Date(models.now());
  if (Number.isNaN(generatedAt.getTime())) {
    throw new SubsidiaryLedgerError(500, 'Report generation time is invalid.');
  }

  const [trialBalance, workflowSnapshot] = await Promise.all([
    models.computeTrialBalanceCents(scope.glScope),
    getWorkflowSnapshot(models, generatedAt),
  ]);
  const lineage = await getGlLineageCounts(models, scope, trialBalance);

  let transactionActivity;
  if (!scope.transactionWindow) {
    transactionActivity = {
      available: false,
      reason: 'Transaction lifecycle history cannot be reconstructed at an asOf cutoff from current mutable status fields.',
      postedEventCount: null,
      postedAmountCents: null,
      approvedReversalEventCount: null,
      approvedReversalAmountCents: null,
      byTransactionType: null,
      exceptions: [],
    };
  } else {
    transactionActivity = await summarizeTransactionEvents(models, scope);
  }

  return {
    reportingContext: {
      source: 'M13 virtual subsidiary-ledger view',
      generatedAt: generatedAt.toISOString(),
      currency,
      amountUnit: 'integer_cents',
      scope: {
        type: scope.type,
        ...(scope.period ? { period: scope.period } : {}),
        ...(scope.asOf ? { asOf: scope.asOf } : {}),
        ...(scope.startDate ? { startDate: scope.startDate, endDate: scope.endDate } : {}),
        transactionDateBasis: scope.transactionDateBasis,
        glDateBasis: scope.glDateBasis,
        historicalTransactionSnapshotAvailable: false,
      },
      historicalLimitations: [
        'Transaction status history is not fully reconstructible at an asOf cutoff; transaction activity is omitted from asOf totals.',
        'Current Account balances are not used as historical snapshots.',
        'Period transaction events use postedAt while M05 period GL activity uses accountingPeriod.',
        'M05 GL totals include GeneralLedger rows exactly as M05 computes them; lineage exceptions never change those totals.',
        'Transaction, journal, and GL reads are live collection reads, not a cross-collection snapshot.',
      ],
    },
    transactionActivity,
    glControl: {
      source: 'M05 computeTrialBalanceCents over GeneralLedger',
      sourceEntryCount: trialBalance.sourceEntryCount,
      hasPostedEntries: trialBalance.hasPostedEntries,
      accountTypeTotalsCents: trialBalance.accountTypeTotalsCents,
      grandTotalDebitCents: trialBalance.grandTotalDebitCents,
      grandTotalCreditCents: trialBalance.grandTotalCreditCents,
      isBalanced: trialBalance.isBalanced,
    },
    lineage,
    workflowSnapshot,
  };
}

function idString(value) {
  if (!value) return null;
  return String(value._id || value);
}

function validatePagination(query) {
  const page = query.page === undefined ? 1 : Number(query.page);
  const limit = query.limit === undefined ? 50 : Number(query.limit);
  if (!Number.isInteger(page) || page < 1) {
    throw new SubsidiaryLedgerError(400, 'page must be a positive integer.');
  }
  if (!Number.isInteger(limit) || limit < 1 || limit > 100) {
    throw new SubsidiaryLedgerError(400, 'limit must be an integer between 1 and 100.');
  }
  if (!Number.isSafeInteger((page - 1) * limit)) {
    throw new SubsidiaryLedgerError(400, 'page and limit exceed the supported pagination range.');
  }
  return { page, limit };
}

function buildEntryResponse(transaction, scope, journalEntries, ledgerLines, journalsById, exceptions) {
  const { events, allocationEvidence } = transactionEvents(transaction, scope, exceptions);
  const transactionId = idString(transaction._id);
  const sourceJournals = journalEntries.filter(
    (journal) => idString(journal.sourceTransactionId) === transactionId,
  );
  const relevantJournalIds = new Set(sourceJournals.map((journal) => idString(journal._id)));
  const matchedLines = [];
  const lineExceptions = [];

  for (const line of ledgerLines) {
    const lineTransactionId = idString(line.transactionId);
    const journalId = idString(line.journalEntryId);
    const journal = journalsById.get(journalId);
    const journalTransactionId = journal ? idString(journal.sourceTransactionId) : null;
    const linkedToThisTransaction = (
      lineTransactionId === transactionId ||
      relevantJournalIds.has(journalId)
    );
    if (!linkedToThisTransaction) continue;

    if (
      !journal ||
      lineTransactionId !== transactionId ||
      journalTransactionId !== transactionId
    ) {
      const exception = {
        transactionId: transaction.transactionId,
        sourceRecordId: transactionId,
        code: 'lineage_reference_incomplete',
        glLineId: idString(line._id),
        journalId: journal ? journal.journalNumber : journalId,
        message: 'A transaction, journal, and GL line reference is missing or inconsistent; the line remains in M05 control totals.',
      };
      lineExceptions.push(exception);
      exceptions.push(exception);
      continue;
    }

    matchedLines.push({
      glLineId: idString(line._id),
      journalEntryId: journalId,
      journalNumber: journal.journalNumber,
      journalStatus: journal.status,
      accountingPeriod: line.accountingPeriod,
      accountCode: line.accountCode,
      accountType: line.accountType,
      normalBalance: line.normalBalance,
      debitAmountCents: strictCents(line.debitAmount, 'GL debit amount'),
      creditAmountCents: strictCents(line.creditAmount, 'GL credit amount'),
      journalDate: validDate(line.journalDate)?.toISOString() || null,
      postingDate: validDate(line.postingDate)?.toISOString() || null,
    });
  }

  let lineageStatus = 'unavailable';
  if (matchedLines.length > 0) {
    lineageStatus = lineExceptions.length > 0 ? 'incomplete' : 'verified';
  } else if (lineExceptions.length > 0) {
    lineageStatus = 'inconsistent';
  } else if (sourceJournals.length > 0) {
    lineageStatus = sourceJournals.some((journal) => ['Posted', 'Reversed'].includes(journal.status))
      ? 'noGlLineInScope'
      : 'journalNotPosted';
  }

  return {
    transactionId: transaction.transactionId,
    sourceRecordId: transactionId,
    referenceNumber: transaction.referenceNumber,
    memberId: transaction.memberId,
    transactionType: transaction.transactionType,
    voucherType: transaction.voucherType || null,
    paymentMethod: transaction.paymentMethod,
    status: transaction.status,
    amountCents: strictCents(transaction.amount, 'Transaction amount'),
    transactionDate: validDate(transaction.transactionDate)?.toISOString() || null,
    postedAt: validDate(transaction.postedAt)?.toISOString() || null,
    events,
    repaymentAllocationEvidence: allocationEvidence,
    reversal: transaction.repaymentReversal || null,
    lineage: {
      status: lineageStatus,
      journalReferences: sourceJournals.map((journal) => ({
        journalEntryId: idString(journal._id),
        journalNumber: journal.journalNumber,
        status: journal.status,
      })),
      glLines: matchedLines,
      exceptions: lineExceptions,
    },
  };
}

async function listSubsidiaryLedgerEntries(query = {}, dependencies = {}) {
  const models = getDependencies(dependencies);
  const scope = parseScope(query);
  if (!scope.transactionWindow) {
    throw new SubsidiaryLedgerError(
      400,
      'Transaction entries do not support historical asOf reconstruction; use period or date-range scope.',
    );
  }
  const currency = requireCurrency();
  const generatedAt = new Date(models.now());
  if (Number.isNaN(generatedAt.getTime())) {
    throw new SubsidiaryLedgerError(500, 'Report generation time is invalid.');
  }
  const { page, limit } = validatePagination(query);
  const filter = transactionEventFilter(scope);
  if (query.memberId !== undefined) {
    filter.memberId = requireString(query.memberId, 'memberId');
  }
  if (query.transactionType !== undefined) {
    filter.transactionType = requireString(query.transactionType, 'transactionType');
  }

  const [total, transactions] = await Promise.all([
    models.Transaction.countDocuments(filter),
    models.Transaction.find(filter)
      .select(TRANSACTION_PROJECTION)
      .sort({ postedAt: 1, _id: 1 })
      .skip((page - 1) * limit)
      .limit(limit)
      .lean(),
  ]);
  if (!transactions.length) {
    return {
      reportingContext: {
        source: 'M13 virtual subsidiary-ledger view',
        generatedAt: generatedAt.toISOString(),
        currency,
        amountUnit: 'integer_cents',
        scope: {
          type: scope.type,
          ...(scope.period ? { period: scope.period } : {}),
          ...(scope.startDate ? { startDate: scope.startDate, endDate: scope.endDate } : {}),
          transactionDateBasis: scope.transactionDateBasis,
          glDateBasis: scope.glDateBasis,
        },
      },
      page,
      limit,
      total,
      entries: [],
      lineageExceptions: [],
    };
  }

  const transactionIds = transactions.map((transaction) => transaction._id);
  const journalEntries = await models.JournalEntry.find({
    sourceTransactionId: { $in: transactionIds },
  }).select('_id journalNumber sourceTransactionId status accountingPeriod').lean();
  const journalIds = journalEntries.map((journal) => journal._id);
  const lineFilters = [
    { transactionId: { $in: transactionIds } },
    ...(journalIds.length ? [{ journalEntryId: { $in: journalIds } }] : []),
  ];
  const ledgerLines = await models.GeneralLedger.find({
    ...scope.glFilter,
    $or: lineFilters,
  }).select(
    '_id journalEntryId transactionId accountingPeriod accountCode accountType normalBalance debitAmount creditAmount journalDate postingDate',
  ).lean();

  const journalIdsFromLines = ledgerLines.map((line) => line.journalEntryId);
  const missingJournalIds = journalIdsFromLines.filter(
    (journalId) => !journalEntries.some((journal) => idString(journal._id) === idString(journalId)),
  );
  const additionalJournals = missingJournalIds.length
    ? await models.JournalEntry.find({ _id: { $in: missingJournalIds } })
      .select('_id journalNumber sourceTransactionId status accountingPeriod').lean()
    : [];
  const allJournals = [...journalEntries, ...additionalJournals];
  const journalsById = new Map(allJournals.map((journal) => [idString(journal._id), journal]));
  const exceptions = [];
  const entries = transactions.map((transaction) => buildEntryResponse(
    transaction,
    scope,
    allJournals,
    ledgerLines,
    journalsById,
    exceptions,
  ));

  return {
    reportingContext: {
      source: 'M13 virtual subsidiary-ledger view',
      generatedAt: generatedAt.toISOString(),
      currency,
      amountUnit: 'integer_cents',
      scope: {
        type: scope.type,
        ...(scope.period ? { period: scope.period } : {}),
        ...(scope.startDate ? { startDate: scope.startDate, endDate: scope.endDate } : {}),
        transactionDateBasis: scope.transactionDateBasis,
        glDateBasis: scope.glDateBasis,
      },
      note: 'Transaction amounts and linked M05 GL lines are separate representations and are not combined.',
    },
    page,
    limit,
    total,
    entries,
    lineageExceptions: exceptions,
  };
}

module.exports = {
  SubsidiaryLedgerError,
  getSubsidiaryLedgerSummary,
  listSubsidiaryLedgerEntries,
  parseScope,
};
