const mongoose = require('mongoose');
const { randomUUID, createHash } = require('node:crypto');
const BankAccount = require('./BankAccount');
const BankStatementPeriod = require('./BankStatementPeriod');
const BankStatement = require('./BankStatement');
const BankStatementLine = require('./BankStatementLine');
const BankReconciliationCase = require('./BankReconciliationCase');
const BankReconciliationRun = require('./BankReconciliationRun');
const BankReconciliationOperation = require('./BankReconciliationOperation');
const ChartOfAccount = require('../accounting/ChartOfAccount');
const AccountingPeriod = require('../accounting/AccountingPeriod');
const GeneralLedger = require('../accounting/GeneralLedger');
const Transaction = require('../payments/Transaction');
const AuditLog = require('../audit/AuditLog');
const {
  getBankAccountLedgerSnapshot,
  AccountingError,
} = require('../accounting/accountingService');
const { normalizePeriod } = require('./bankReconciliationValidation');

const LEASE_MS = 30000;
const IDEMPOTENCY_KEY = /^[A-Za-z0-9_-]{8,128}$/;
const TRANSACTION_SUPPORT = new WeakMap();

class BankReconciliationError extends Error {
  constructor(statusCode, message, details = null) {
    super(message);
    this.name = 'BankReconciliationError';
    this.statusCode = statusCode;
    this.details = details;
  }
}

function getModels(dependencies = {}) {
  return {
    mongoose: dependencies.mongoose || mongoose,
    BankAccount: dependencies.BankAccount || BankAccount,
    BankStatementPeriod: dependencies.BankStatementPeriod || BankStatementPeriod,
    BankStatement: dependencies.BankStatement || BankStatement,
    BankStatementLine: dependencies.BankStatementLine || BankStatementLine,
    BankReconciliationCase: dependencies.BankReconciliationCase || BankReconciliationCase,
    BankReconciliationRun: dependencies.BankReconciliationRun || BankReconciliationRun,
    BankReconciliationOperation: dependencies.BankReconciliationOperation || BankReconciliationOperation,
    ChartOfAccount: dependencies.ChartOfAccount || ChartOfAccount,
    AccountingPeriod: dependencies.AccountingPeriod || AccountingPeriod,
    GeneralLedger: dependencies.GeneralLedger || GeneralLedger,
    Transaction: dependencies.Transaction || Transaction,
    AuditLog: dependencies.AuditLog || AuditLog,
    getBankAccountLedgerSnapshot: dependencies.getBankAccountLedgerSnapshot || getBankAccountLedgerSnapshot,
    now: dependencies.now || (() => new Date()),
  };
}

function requireBaseCurrency() {
  if (process.env.COOPERATIVE_BASE_CURRENCY !== 'PHP') {
    throw new BankReconciliationError(503, 'M10 is disabled until COOPERATIVE_BASE_CURRENCY is explicitly configured as PHP.');
  }
}

function requireRole(actor, roles) {
  if (!actor || !roles.includes(actor.role)) {
    throw new BankReconciliationError(403, 'Insufficient permissions.');
  }
}

function requireText(value, label, maxLength = 1000) {
  const text = String(value == null ? '' : value).trim();
  if (!text || text.length > maxLength) {
    throw new BankReconciliationError(400, `${label} is required and must be at most ${maxLength} characters.`);
  }
  return text;
}

function requireIdempotencyKey(value) {
  const key = String(value == null ? '' : value).trim();
  if (!IDEMPOTENCY_KEY.test(key)) {
    throw new BankReconciliationError(400, 'A valid idempotency key (8-128 letters, digits, _ or -) is required.');
  }
  return key;
}

function requirePeriod(value) {
  const period = String(value == null ? '' : value).trim();
  if (!/^\d{4}-(0[1-9]|1[0-2])$/.test(period)) {
    throw new BankReconciliationError(400, 'A valid accounting period (YYYY-MM) is required.');
  }
  return period;
}

function requireObjectId(value, label) {
  if (!mongoose.isValidObjectId(value)) {
    throw new BankReconciliationError(400, `${label} must be a valid record ID.`);
  }
  return String(value);
}

function safeSum(left, right, label) {
  const result = left + right;
  if (!Number.isSafeInteger(result)) {
    throw new BankReconciliationError(400, `${label} exceeds the safe integer-cent range.`);
  }
  return result;
}

function hash(value) {
  return createHash('sha256').update(value).digest('hex');
}

function periodBounds(period) {
  const [year, month] = normalizePeriod(period).split('-').map(Number);
  return {
    start: new Date(Date.UTC(year, month - 1, 1)),
    endExclusive: new Date(Date.UTC(year, month, 1)),
  };
}

function previousPeriod(period) {
  const [year, month] = normalizePeriod(period).split('-').map(Number);
  return month === 1
    ? `${year - 1}-12`
    : `${year}-${String(month - 1).padStart(2, '0')}`;
}

function nextPeriod(period) {
  const [year, month] = normalizePeriod(period).split('-').map(Number);
  return month === 12
    ? `${year + 1}-01`
    : `${year}-${String(month + 1).padStart(2, '0')}`;
}

function eventFor(actor, action, reason = '') {
  return {
    eventId: randomUUID(),
    action,
    actorId: actor.sub,
    actorRole: actor.role,
    occurredAt: new Date(),
    reason: String(reason || '').trim(),
  };
}

function makeAuditEvent(actor, action, relatedRecordId, reason = '', newValue = null) {
  return {
    ...eventFor(actor, action, reason),
    actorName: actor.userId || actor.name || String(actor.sub),
    relatedRecordId: String(relatedRecordId || ''),
    newValue,
  };
}

async function transactionSupport(models) {
  const connection = models.mongoose.connection || models.mongoose;
  if (!connection || !connection.db) return false;
  if (TRANSACTION_SUPPORT.has(connection)) return TRANSACTION_SUPPORT.get(connection);
  const hello = await connection.db.admin().command({ hello: 1 });
  const supported = Boolean(hello.setName || hello.msg === 'isdbgrid');
  TRANSACTION_SUPPORT.set(connection, supported);
  return supported;
}

async function withOptionalTransaction(models, work) {
  if (!await transactionSupport(models)) return work(null);
  const session = await models.mongoose.startSession();
  try {
    let result;
    await session.withTransaction(async () => {
      result = await work(session);
    });
    return result;
  } finally {
    await session.endSession();
  }
}

function isDuplicateKey(error) {
  return Boolean(error && error.code === 11000);
}

async function writeAuditProjection(models, event) {
  try {
    await models.AuditLog.updateOne(
      { eventId: event.eventId },
      {
        $setOnInsert: {
          auditId: `AUD-${event.eventId}`,
          eventId: event.eventId,
          userId: event.actorId,
          employeeName: event.actorName || event.actorUserId || String(event.actorId),
          role: event.actorRole,
          action: event.action,
          module: 'M10',
          relatedRecordId: event.relatedRecordId || '',
          reason: event.reason || '',
          newValue: event.newValue || null,
        },
      },
      { upsert: true },
    );
  } catch (_error) {
    throw new BankReconciliationError(
      503,
      `The M10 record is committed, but its AuditLog projection is pending (${event.eventId}). Retry the same request.`,
      { eventId: event.eventId },
    );
  }
}

module.exports = {
  BankReconciliationError,
  LEASE_MS,
  getModels,
  requireBaseCurrency,
  requireRole,
  requireText,
  requireIdempotencyKey,
  requirePeriod,
  requireObjectId,
  safeSum,
  hash,
  periodBounds,
  previousPeriod,
  nextPeriod,
  eventFor,
  makeAuditEvent,
  transactionSupport,
  withOptionalTransaction,
  isDuplicateKey,
  writeAuditProjection,
};
