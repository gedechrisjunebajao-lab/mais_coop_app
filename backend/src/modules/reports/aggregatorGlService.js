const {
  computeTrialBalanceCents,
} = require('../accounting/accountingService');

const UTC_DATE = /^\d{4}-\d{2}-\d{2}$/;
const UTC_TIMESTAMP = /^\d{4}-\d{2}-\d{2}T(?:[01]\d|2[0-3]):[0-5]\d:[0-5]\d(?:\.\d{1,3})?Z$/;

class AggregatorGlError extends Error {
  constructor(statusCode, message) {
    super(message);
    this.name = 'AggregatorGlError';
    this.statusCode = statusCode;
  }
}

function getDependencies(dependencies = {}) {
  return {
    computeTrialBalanceCents: dependencies.computeTrialBalanceCents || computeTrialBalanceCents,
    now: dependencies.now || (() => new Date()),
  };
}

function requireString(value, label) {
  if (typeof value !== 'string' || value.trim() === '') {
    throw new AggregatorGlError(400, `${label} must be a non-empty string.`);
  }
  return value.trim();
}

function isValidUtcDateOnly(value) {
  if (!UTC_DATE.test(value)) return false;
  const date = new Date(`${value}T00:00:00.000Z`);
  return !Number.isNaN(date.getTime()) && date.toISOString().slice(0, 10) === value;
}

function parseScope(query = {}) {
  if (!query || typeof query !== 'object' || Array.isArray(query)) {
    throw new AggregatorGlError(400, 'A report scope is required.');
  }
  const hasPeriod = query.period !== undefined;
  const hasAsOf = query.asOf !== undefined;
  const hasStartDate = query.startDate !== undefined;
  const hasEndDate = query.endDate !== undefined;
  const scopeCount = Number(hasPeriod) + Number(hasAsOf) +
    Number(hasStartDate || hasEndDate);

  if (scopeCount !== 1 || hasStartDate !== hasEndDate) {
    throw new AggregatorGlError(
      400,
      'Specify exactly one scope: period, asOf, or both startDate and endDate.',
    );
  }

  if (hasPeriod) {
    const period = requireString(query.period, 'period');
    if (!/^\d{4}-(0[1-9]|1[0-2])$/.test(period)) {
      throw new AggregatorGlError(400, 'period must use YYYY-MM format.');
    }
    return {
      serviceScope: { period },
      contextScope: {
        type: 'periodActivity',
        period,
        filterField: 'accountingPeriod',
      },
    };
  }

  if (hasAsOf) {
    const rawAsOf = requireString(query.asOf, 'asOf');
    if (!UTC_TIMESTAMP.test(rawAsOf) || !isValidUtcDateOnly(rawAsOf.slice(0, 10))) {
      throw new AggregatorGlError(400, 'asOf must be a valid ISO-8601 UTC timestamp ending in Z.');
    }
    const asOf = new Date(rawAsOf);
    if (Number.isNaN(asOf.getTime())) {
      throw new AggregatorGlError(400, 'asOf must be a valid ISO-8601 UTC timestamp ending in Z.');
    }
    return {
      serviceScope: { asOf },
      contextScope: {
        type: 'cumulativeAsOfPosition',
        asOf: asOf.toISOString(),
        filterField: 'postingDate',
      },
    };
  }

  const startDate = requireString(query.startDate, 'startDate');
  const endDate = requireString(query.endDate, 'endDate');
  if (!isValidUtcDateOnly(startDate) || !isValidUtcDateOnly(endDate)) {
    throw new AggregatorGlError(400, 'startDate and endDate must be valid YYYY-MM-DD UTC dates.');
  }
  if (startDate > endDate) {
    throw new AggregatorGlError(400, 'startDate cannot be after endDate.');
  }
  const startInstant = new Date(`${startDate}T00:00:00.000Z`);
  const endInstant = new Date(`${endDate}T23:59:59.999Z`);
  return {
    serviceScope: { startDate: startInstant, endDate: endInstant },
    contextScope: {
      type: 'postingDateActivity',
      startDate,
      endDate,
      filterField: 'postingDate',
      boundary: 'inclusive UTC calendar dates',
    },
  };
}

function requireCurrency(dependencies) {
  const currency = dependencies.currency === undefined
    ? process.env.COOPERATIVE_BASE_CURRENCY
    : dependencies.currency;
  if (currency !== 'PHP') {
    throw new AggregatorGlError(
      503,
      'M12 is disabled until COOPERATIVE_BASE_CURRENCY is explicitly configured as PHP.',
    );
  }
  return currency;
}

async function buildAggregatorGlReport(query = {}, dependencies = {}) {
  const models = getDependencies(dependencies);
  const { serviceScope, contextScope } = parseScope(query);
  const currency = requireCurrency(dependencies);
  const generatedAt = new Date(models.now());
  if (Number.isNaN(generatedAt.getTime())) {
    throw new AggregatorGlError(500, 'Report generation time is invalid.');
  }

  const trialBalance = await models.computeTrialBalanceCents(serviceScope);
  return {
    reportingContext: {
      source: 'M05 GeneralLedger',
      scope: contextScope,
      generatedAt: generatedAt.toISOString(),
      currency,
      amountUnit: 'integer_cents',
      historicalSnapshotAvailable: false,
      sourceLimitations: [
        'As-of totals are reconstructed from available posted GeneralLedger rows by postingDate; no persisted historical GL snapshots are available.',
        'Only M05-posted GL rows are included. Transaction records are not treated as GL entries.',
        'Account names reflect current ChartOfAccount records; historic GL rows do not provide a separate account-name snapshot in Trial Balance output.',
      ],
    },
    hasPostedEntries: trialBalance.hasPostedEntries,
    sourceEntryCount: trialBalance.sourceEntryCount,
    trialBalance: {
      rows: trialBalance.rows,
      accountTypeTotalsCents: trialBalance.accountTypeTotalsCents,
      grandTotalDebitCents: trialBalance.grandTotalDebitCents,
      grandTotalCreditCents: trialBalance.grandTotalCreditCents,
      isBalanced: trialBalance.isBalanced,
    },
  };
}

async function getAggregatorGlSummary(query = {}, dependencies = {}) {
  const report = await buildAggregatorGlReport(query, dependencies);
  return {
    reportingContext: report.reportingContext,
    hasPostedEntries: report.hasPostedEntries,
    sourceEntryCount: report.sourceEntryCount,
    accountTypeTotalsCents: report.trialBalance.accountTypeTotalsCents,
    grandTotalDebitCents: report.trialBalance.grandTotalDebitCents,
    grandTotalCreditCents: report.trialBalance.grandTotalCreditCents,
    isBalanced: report.trialBalance.isBalanced,
  };
}

function csvCell(value) {
  const text = value == null ? '' : String(value);
  return `"${text.replace(/"/g, '""')}"`;
}

function toTrialBalanceCsv(report) {
  const context = report.reportingContext;
  const scope = context.scope;
  const headers = [
    'record_type',
    'scope_type',
    'period',
    'as_of',
    'start_date',
    'end_date',
    'currency',
    'amount_unit',
    'account_code',
    'account_name',
    'account_type',
    'normal_balance',
    'account_type_total_cents',
    'debit_balance_cents',
    'credit_balance_cents',
    'grand_total_debit_cents',
    'grand_total_credit_cents',
    'is_balanced',
    'has_posted_entries',
    'source_entry_count',
    'generated_at',
    'historical_snapshot_available',
    'source_limitations',
  ];
  const scopeFields = [
    scope.type,
    scope.period || '',
    scope.asOf || '',
    scope.startDate || '',
    scope.endDate || '',
  ];
  const rows = [
    headers,
    [
      'metadata',
      ...scopeFields,
      context.currency,
      context.amountUnit,
      '',
      '',
      '',
      '',
      '',
      '',
      '',
      report.trialBalance.grandTotalDebitCents,
      report.trialBalance.grandTotalCreditCents,
      report.trialBalance.isBalanced,
      report.hasPostedEntries,
      report.sourceEntryCount,
      context.generatedAt,
      context.historicalSnapshotAvailable,
      context.sourceLimitations.join(' | '),
    ],
    ...report.trialBalance.rows.map((row) => [
      'account',
      ...scopeFields,
      context.currency,
      context.amountUnit,
      row.accountCode,
      row.accountName,
      row.accountType,
      row.normalBalance,
      '',
      row.debitBalanceCents,
      row.creditBalanceCents,
      '',
      '',
      '',
      '',
      '',
      context.generatedAt,
      '',
      '',
    ]),
    ...Object.entries(report.trialBalance.accountTypeTotalsCents).map(([accountType, totalCents]) => [
      'account_type_total',
      ...scopeFields,
      context.currency,
      context.amountUnit,
      '',
      '',
      accountType,
      '',
      totalCents,
      '',
      '',
      '',
      '',
      '',
      '',
      '',
      '',
      context.generatedAt,
      '',
      '',
    ]),
  ];
  return rows.map((row) => row.map(csvCell).join(',')).join('\r\n') + '\r\n';
}

module.exports = {
  AggregatorGlError,
  buildAggregatorGlReport,
  getAggregatorGlSummary,
  parseScope,
  toTrialBalanceCsv,
};
