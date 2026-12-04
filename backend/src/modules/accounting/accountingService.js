const mongoose = require('mongoose');
const { randomUUID } = require('crypto');
const JournalEntry = require('./JournalEntry');
const ChartOfAccount = require('./ChartOfAccount');
const GeneralLedger = require('./GeneralLedger');
const AccountingPeriod = require('./AccountingPeriod');
const AuditLog = require('../audit/AuditLog');
const Transaction = require('../payments/Transaction');
const { toCentsStrict } = require('../cooperative/loanComputationService');

class AccountingError extends Error {
  constructor(statusCode, message) {
    super(message);
    this.name = 'AccountingError';
    this.statusCode = statusCode;
  }
}

const ACCOUNT_TYPES = Object.freeze(['Asset', 'Liability', 'Equity', 'Income', 'Expense']);
const NORMAL_BALANCES = Object.freeze(['Debit', 'Credit']);
const ACCOUNT_NORMAL_BALANCES = Object.freeze({
  Asset: 'Debit',
  Expense: 'Debit',
  Liability: 'Credit',
  Equity: 'Credit',
  Income: 'Credit',
});

const JOURNAL_STATUSES = Object.freeze([
  'Draft',
  'For Verification',
  'Verified',
  'For Approval',
  'Approved',
  'Posted',
  'Reversed',
]);

function getModels(dependencies = {}) {
  return {
    mongoose: dependencies.mongoose || mongoose,
    JournalEntry: dependencies.JournalEntry || JournalEntry,
    ChartOfAccount: dependencies.ChartOfAccount || ChartOfAccount,
    GeneralLedger: dependencies.GeneralLedger || GeneralLedger,
    AccountingPeriod: dependencies.AccountingPeriod || AccountingPeriod,
    AuditLog: dependencies.AuditLog || AuditLog,
    Transaction: dependencies.Transaction || Transaction,
  };
}

function decimalValue(value) {
  if (value == null) return 0;
  const parsed = Number(value.toString());
  return Number.isFinite(parsed) ? parsed : 0;
}

function decimalFromCents(cents) {
  return mongoose.Types.Decimal128.fromString((cents / 100).toFixed(2));
}

function strictCentsFromValue(value, label = 'Amount', statusCode = 400) {
  const raw = value == null ? '0' : value.toString();
  const cents = toCentsStrict(raw);
  if (cents == null) {
    throw new AccountingError(statusCode, `${label} must be a valid non-negative amount with at most 2 decimal places.`);
  }
  return cents;
}

function addSafeCents(left, right, label) {
  const total = left + right;
  if (!Number.isSafeInteger(total)) {
    throw new AccountingError(500, `${label} exceeds the safe integer-cent range.`);
  }
  return total;
}

function formatUtcPeriod(date) {
  const year = date.getUTCFullYear();
  const month = String(date.getUTCMonth() + 1).padStart(2, '0');
  return `${year}-${month}`;
}

function parseJournalDate(rawDate) {
  const date = rawDate ? new Date(rawDate) : new Date();
  if (!(date instanceof Date) || Number.isNaN(date.getTime())) {
    throw new AccountingError(400, 'Valid journal date is required.');
  }
  return date;
}

function normalizePeriod(rawPeriod) {
  const period = String(rawPeriod || '').trim();
  if (!period || !/^\d{4}-(0[1-9]|1[0-2])$/.test(period)) {
    throw new AccountingError(400, 'Valid accounting period (YYYY-MM) is required.');
  }
  return period;
}

function normalizeAccountCode(rawCode) {
  return String(rawCode || '').trim().toUpperCase();
}

function isTransientTransactionError(error) {
  return Boolean(
    error &&
    typeof error.hasErrorLabel === 'function' &&
    error.hasErrorLabel('TransientTransactionError'),
  );
}

async function runInTransaction(db, work) {
  const maxAttempts = 3;
  for (let attempt = 1; attempt <= maxAttempts; attempt += 1) {
    const session = await db.startSession();
    try {
      session.startTransaction();
      const result = await work(session);
      await session.commitTransaction();
      return result;
    } catch (error) {
      try {
        await session.abortTransaction();
      } catch (_) {
        // Ignore abort errors when transaction was already aborted.
      }
      if (isTransientTransactionError(error) && attempt < maxAttempts) {
        continue;
      }
      throw error;
    } finally {
      session.endSession();
    }
  }
}

async function ensurePeriodOpen(period, models, session = null) {
  const query = models.AccountingPeriod.findOne({ period });
  if (session) query.session(session);
  const periodDoc = await query;
  if (periodDoc && periodDoc.status !== 'Open') {
    throw new AccountingError(
      409,
      `Accounting period ${period} is ${periodDoc.status.toLowerCase()} and cannot accept this action.`,
    );
  }
}

async function writeAuditLog(models, session, {
  actor,
  action,
  relatedRecordId,
  previousValue = null,
  newValue = null,
  reason = '',
}) {
  const payload = {
    auditId: `AUD-${randomUUID()}`,
    userId: actor.sub,
    employeeName: actor.userId || actor.name || String(actor.sub),
    role: actor.role,
    action,
    module: 'GLTX',
    relatedRecordId: String(relatedRecordId || ''),
    previousValue,
    newValue,
    reason: String(reason || ''),
  };
  if (session) {
    await models.AuditLog.create([payload], { session });
  } else {
    await models.AuditLog.create(payload);
  }
}

function validateAccountTypeAndBalance(accountType, normalBalance) {
  if (!ACCOUNT_TYPES.includes(accountType)) {
    throw new AccountingError(400, `Account type must be one of: ${ACCOUNT_TYPES.join(', ')}.`);
  }
  if (!NORMAL_BALANCES.includes(normalBalance)) {
    throw new AccountingError(400, 'Normal balance must be Debit or Credit.');
  }
  if (ACCOUNT_NORMAL_BALANCES[accountType] !== normalBalance) {
    throw new AccountingError(
      400,
      `Account type ${accountType} must have normal balance ${ACCOUNT_NORMAL_BALANCES[accountType]}.`,
    );
  }
}

async function createChartOfAccount({ body, actor }, dependencies = {}) {
  const models = getModels(dependencies);
  const accountCode = normalizeAccountCode(body.accountCode);
  const accountName = String(body.accountName || '').trim();
  const accountType = String(body.accountType || '').trim();
  const normalBalance = String(body.normalBalance || '').trim();
  const description = String(body.description || '').trim();

  if (!accountCode || !/^[A-Z0-9_-]{2,32}$/.test(accountCode)) {
    throw new AccountingError(400, 'Valid account code (2-32 alphanumeric/dash/underscore characters) is required.');
  }
  if (!accountName) {
    throw new AccountingError(400, 'Account name is required.');
  }
  validateAccountTypeAndBalance(accountType, normalBalance);

  return runInTransaction(models.mongoose, async (session) => {
    const existing = await models.ChartOfAccount.findOne({ accountCode }).session(session);
    if (existing) {
      throw new AccountingError(409, 'Account code already exists.');
    }

    const [account] = await models.ChartOfAccount.create([{
      accountCode,
      accountName,
      accountType,
      normalBalance,
      description,
      isActive: true,
      createdBy: actor.sub,
      updatedBy: actor.sub,
    }], { session });

    await writeAuditLog(models, session, {
      actor,
      action: 'Created Chart of Account',
      relatedRecordId: account.accountCode,
      newValue: `${account.accountCode} - ${account.accountName} (${account.accountType}/${account.normalBalance})`,
    });

    return account;
  });
}

async function updateChartOfAccount({ idOrCode, body, actor }, dependencies = {}) {
  const models = getModels(dependencies);
  return runInTransaction(models.mongoose, async (session) => {
    const filter = models.mongoose.isValidObjectId(idOrCode)
      ? { _id: idOrCode }
      : { accountCode: normalizeAccountCode(idOrCode) };
    const account = await models.ChartOfAccount.findOne(filter).session(session);
    if (!account) {
      throw new AccountingError(404, 'Chart of Account not found.');
    }

    const previousSnapshot = {
      accountCode: account.accountCode,
      accountName: account.accountName,
      accountType: account.accountType,
      normalBalance: account.normalBalance,
      isActive: account.isActive,
      description: account.description,
    };

    if (body.accountCode !== undefined) {
      const requestedCode = normalizeAccountCode(body.accountCode);
      if (requestedCode !== account.accountCode) {
        const refInJournal = await models.JournalEntry.exists({ 'lines.accountCode': account.accountCode }).session(session);
        const refInLedger = await models.GeneralLedger.exists({ accountCode: account.accountCode }).session(session);
        if (refInJournal || refInLedger) {
          throw new AccountingError(409, 'Cannot change account code of a referenced account.');
        }
        if (!requestedCode || !/^[A-Z0-9_-]{2,32}$/.test(requestedCode)) {
          throw new AccountingError(400, 'Valid account code is required.');
        }
        const conflict = await models.ChartOfAccount.findOne({ accountCode: requestedCode }).session(session);
        if (conflict) {
          throw new AccountingError(409, 'Target account code already exists.');
        }
        account.accountCode = requestedCode;
      }
    }

    if (body.accountName !== undefined) {
      const name = String(body.accountName || '').trim();
      if (!name) throw new AccountingError(400, 'Account name is required.');
      account.accountName = name;
    }

    const nextType = body.accountType !== undefined ? String(body.accountType).trim() : account.accountType;
    const nextBalance = body.normalBalance !== undefined ? String(body.normalBalance).trim() : account.normalBalance;
    if (body.accountType !== undefined || body.normalBalance !== undefined) {
      validateAccountTypeAndBalance(nextType, nextBalance);
      const refInLedger = await models.GeneralLedger.exists({ accountCode: account.accountCode }).session(session);
      if (refInLedger && (nextType !== account.accountType || nextBalance !== account.normalBalance)) {
        throw new AccountingError(409, 'Cannot change account type or normal balance of an account with posted ledger entries.');
      }
      account.accountType = nextType;
      account.normalBalance = nextBalance;
    }

    if (body.description !== undefined) {
      account.description = String(body.description || '').trim();
    }
    if (body.isActive !== undefined) {
      if (typeof body.isActive !== 'boolean') {
        throw new AccountingError(400, 'isActive must be a boolean.');
      }
      account.isActive = body.isActive;
    }

    account.updatedBy = actor.sub;
    await account.save({ session });

    await writeAuditLog(models, session, {
      actor,
      action: 'Updated Chart of Account',
      relatedRecordId: account.accountCode,
      previousValue: previousSnapshot,
      newValue: {
        accountCode: account.accountCode,
        accountName: account.accountName,
        accountType: account.accountType,
        normalBalance: account.normalBalance,
        isActive: account.isActive,
        description: account.description,
      },
    });

    return account;
  });
}

async function deleteChartOfAccount({ idOrCode, actor }, dependencies = {}) {
  const models = getModels(dependencies);
  return runInTransaction(models.mongoose, async (session) => {
    const filter = models.mongoose.isValidObjectId(idOrCode)
      ? { _id: idOrCode }
      : { accountCode: normalizeAccountCode(idOrCode) };
    const account = await models.ChartOfAccount.findOne(filter).session(session);
    if (!account) {
      throw new AccountingError(404, 'Chart of Account not found.');
    }

    const refInJournal = await models.JournalEntry.exists({ 'lines.accountCode': account.accountCode }).session(session);
    const refInLedger = await models.GeneralLedger.exists({ accountCode: account.accountCode }).session(session);
    if (refInJournal || refInLedger) {
      throw new AccountingError(409, 'Referenced accounts cannot be deleted; deactivate the account instead.');
    }

    await models.ChartOfAccount.deleteOne({ _id: account._id }).session(session);
    await writeAuditLog(models, session, {
      actor,
      action: 'Deleted unused Chart of Account',
      relatedRecordId: account.accountCode,
      previousValue: `${account.accountCode} - ${account.accountName}`,
    });

    return { deleted: true, accountCode: account.accountCode };
  });
}

/**
 * Validates journal entry input against Chart of Accounts, period rules,
 * strict cent precision, double-entry balance, and optional source transaction.
 */
async function validateJournalInput(body, dependencies = {}, session = null, { excludeJournalId = null } = {}) {
  const models = getModels(dependencies);
  const description = String(body.description || '').trim();
  const accountingPeriod = normalizePeriod(body.accountingPeriod);
  const journalDate = parseJournalDate(body.journalDate);
  const rawLines = body.lines;

  if (!description || description.length < 3) {
    throw new AccountingError(400, 'Journal description (at least 3 characters) is required.');
  }

  const datePeriod = formatUtcPeriod(journalDate);
  if (datePeriod !== accountingPeriod) {
    throw new AccountingError(
      400,
      `Journal date (${journalDate.toISOString().slice(0, 10)}) does not match accounting period (${accountingPeriod}).`,
    );
  }

  await ensurePeriodOpen(accountingPeriod, models, session);

  let sourceTransactionId = null;
  if (body.sourceTransactionId != null && String(body.sourceTransactionId).trim() !== '') {
    const rawSourceId = String(body.sourceTransactionId).trim();
    if (!models.mongoose.isValidObjectId(rawSourceId)) {
      throw new AccountingError(400, 'Invalid sourceTransactionId.');
    }
    const txQuery = models.Transaction.findById(rawSourceId);
    if (session) txQuery.session(session);
    const sourceTx = await txQuery;
    if (!sourceTx) {
      throw new AccountingError(400, 'Referenced source transaction does not exist.');
    }
    const dupFilter = {
      sourceTransactionId: sourceTx._id,
      status: { $ne: 'Reversed' },
    };
    if (excludeJournalId) {
      dupFilter._id = { $ne: excludeJournalId };
    }
    const dupQuery = models.JournalEntry.findOne(dupFilter);
    if (session) dupQuery.session(session);
    const existingForSource = await dupQuery;
    if (existingForSource) {
      throw new AccountingError(409, `Source transaction is already linked to journal ${existingForSource.journalNumber}.`);
    }
    sourceTransactionId = sourceTx._id;
  }

  if (!Array.isArray(rawLines) || rawLines.length < 2) {
    throw new AccountingError(400, 'A journal entry requires at least 2 lines (double-entry).');
  }

  let totalDebitCents = 0;
  let totalCreditCents = 0;
  const validatedLines = [];

  for (let index = 0; index < rawLines.length; index += 1) {
    const line = rawLines[index] || {};
    const accountCode = normalizeAccountCode(line.accountCode);
    if (!accountCode) {
      throw new AccountingError(400, `Line ${index + 1}: accountCode is required.`);
    }

    const debitCents = strictCentsFromValue(line.debitAmount ?? 0, `Line ${index + 1} debitAmount`);
    const creditCents = strictCentsFromValue(line.creditAmount ?? 0, `Line ${index + 1} creditAmount`);

    if ((debitCents > 0 && creditCents > 0) || (debitCents === 0 && creditCents === 0)) {
      throw new AccountingError(400, 'Each journal line must have either a positive debit or credit, but not both or neither.');
    }

    const coaQuery = models.ChartOfAccount.findOne({ accountCode, isActive: true });
    if (session) coaQuery.session(session);
    const coa = await coaQuery;
    if (!coa) {
      throw new AccountingError(400, `Account code "${accountCode}" is invalid or inactive.`);
    }

    totalDebitCents += debitCents;
    totalCreditCents += creditCents;

    validatedLines.push({
      lineIndex: index,
      accountCode: coa.accountCode,
      accountName: coa.accountName,
      accountType: coa.accountType,
      normalBalance: coa.normalBalance,
      debitAmount: decimalFromCents(debitCents),
      creditAmount: decimalFromCents(creditCents),
    });
  }

  if (totalDebitCents <= 0 || totalDebitCents !== totalCreditCents) {
    throw new AccountingError(
      400,
      `Journal entry is unbalanced. Total Debits (₱${(totalDebitCents / 100).toFixed(2)}) must equal Total Credits (₱${(totalCreditCents / 100).toFixed(2)}).`,
    );
  }

  return {
    description,
    accountingPeriod,
    journalDate,
    sourceTransactionId,
    lines: validatedLines,
    totalDebit: decimalFromCents(totalDebitCents),
    totalCredit: decimalFromCents(totalCreditCents),
  };
}

function findJournalFilter(idOrNumber, db) {
  return db.isValidObjectId(idOrNumber)
    ? { _id: idOrNumber }
    : { journalNumber: String(idOrNumber || '').trim() };
}

async function prepareJournal({ body, actor, idempotencyKey }, dependencies = {}) {
  const models = getModels(dependencies);
  const cleanKey = idempotencyKey ? String(idempotencyKey).trim() : undefined;
  if (idempotencyKey !== undefined && !cleanKey) {
    throw new AccountingError(400, 'Idempotency key cannot be blank.');
  }

  return runInTransaction(models.mongoose, async (session) => {
    if (cleanKey) {
      const existing = await models.JournalEntry.findOne({
        preparedBy: actor.sub,
        idempotencyKey: cleanKey,
      }).session(session);
      if (existing) {
        return { journal: existing, idempotentReplay: true };
      }
    }

    const validated = await validateJournalInput(body, dependencies, session);
    const journalNumber = `JRN-${validated.journalDate.getUTCFullYear()}-${randomUUID().slice(0, 8).toUpperCase()}`;

    const [journal] = await models.JournalEntry.create([{
      journalNumber,
      journalDate: validated.journalDate,
      accountingPeriod: validated.accountingPeriod,
      description: validated.description,
      sourceTransactionId: validated.sourceTransactionId,
      idempotencyKey: cleanKey,
      status: 'Draft',
      lines: validated.lines,
      totalDebit: validated.totalDebit,
      totalCredit: validated.totalCredit,
      preparedBy: actor.sub,
      stageHistory: [{
        status: 'Draft',
        actorId: actor.sub,
        role: actor.role,
        at: new Date(),
        remarks: String(body.remarks || 'Journal entry prepared').trim(),
      }],
    }], { session });

    await writeAuditLog(models, session, {
      actor,
      action: 'Prepared draft journal entry',
      relatedRecordId: journal.journalNumber,
      newValue: journal.status,
    });

    return { journal, idempotentReplay: false };
  });
}

async function updateDraftJournal({ idOrNumber, body, actor }, dependencies = {}) {
  const models = getModels(dependencies);
  return runInTransaction(models.mongoose, async (session) => {
    const journal = await models.JournalEntry.findOne(findJournalFilter(idOrNumber, models.mongoose)).session(session);
    if (!journal) {
      throw new AccountingError(404, 'Journal entry not found.');
    }
    if (journal.status !== 'Draft') {
      throw new AccountingError(409, 'Only Draft journal entries can be edited.');
    }

    const validated = await validateJournalInput(body, dependencies, session, {
      excludeJournalId: journal._id,
    });

    journal.journalDate = validated.journalDate;
    journal.accountingPeriod = validated.accountingPeriod;
    journal.description = validated.description;
    journal.sourceTransactionId = validated.sourceTransactionId;
    journal.lines = validated.lines;
    journal.totalDebit = validated.totalDebit;
    journal.totalCredit = validated.totalCredit;
    journal.stageHistory.push({
      status: 'Draft',
      actorId: actor.sub,
      role: actor.role,
      at: new Date(),
      remarks: String(body.remarks || 'Draft journal entry updated').trim(),
    });
    await journal.save({ session });

    await writeAuditLog(models, session, {
      actor,
      action: 'Updated draft journal entry',
      relatedRecordId: journal.journalNumber,
      previousValue: 'Draft',
      newValue: 'Draft (edited)',
    });

    return journal;
  });
}

function actorTouchedPriorStages(journal, actorId, forbiddenStatuses) {
  const actorStr = String(actorId);
  if (forbiddenStatuses.includes('Draft') && String(journal.preparedBy) === actorStr) {
    return true;
  }
  if (forbiddenStatuses.includes('Verified') && journal.verifiedBy && String(journal.verifiedBy) === actorStr) {
    return true;
  }
  const history = Array.isArray(journal.stageHistory) ? journal.stageHistory : [];
  return history.some((entry) => forbiddenStatuses.includes(entry.status) && String(entry.actorId) === actorStr);
}

async function transitionJournalStatus({
  idOrNumber,
  fromStatuses,
  toStatus,
  actor,
  remarks,
  requireRemarks = false,
  actionLabel,
  enforceSeparationFrom = [],
  onApply,
}, dependencies = {}) {
  const models = getModels(dependencies);
  const cleanRemarks = String(remarks || '').trim();
  if (requireRemarks && !cleanRemarks) {
    throw new AccountingError(400, 'Remarks are required for this action.');
  }

  return runInTransaction(models.mongoose, async (session) => {
    const journal = await models.JournalEntry.findOne(findJournalFilter(idOrNumber, models.mongoose)).session(session);
    if (!journal) {
      throw new AccountingError(404, 'Journal entry not found.');
    }
    if (!fromStatuses.includes(journal.status)) {
      throw new AccountingError(
        409,
        `Cannot transition journal from "${journal.status}" to "${toStatus}".`,
      );
    }
    if (enforceSeparationFrom.length > 0 && actorTouchedPriorStages(journal, actor.sub, enforceSeparationFrom)) {
      throw new AccountingError(
        403,
        'Separation of duties violation: you cannot approve or post a journal you prepared or verified.',
      );
    }

    await ensurePeriodOpen(journal.accountingPeriod, models, session);

    const previousStatus = journal.status;
    journal.status = toStatus;
    if (onApply) {
      onApply(journal, actor);
    }
    journal.stageHistory.push({
      status: toStatus,
      actorId: actor.sub,
      role: actor.role,
      at: new Date(),
      remarks: cleanRemarks || actionLabel,
    });
    await journal.save({ session });

    await writeAuditLog(models, session, {
      actor,
      action: actionLabel,
      relatedRecordId: journal.journalNumber,
      previousValue: previousStatus,
      newValue: toStatus,
      reason: cleanRemarks,
    });

    return journal;
  });
}

async function postJournal({ idOrNumber, remarks, idempotencyKey, actor }, dependencies = {}) {
  const models = getModels(dependencies);
  const cleanKey = idempotencyKey ? String(idempotencyKey).trim() : undefined;
  if (idempotencyKey !== undefined && !cleanKey) {
    throw new AccountingError(400, 'Idempotency key cannot be blank.');
  }

  return runInTransaction(models.mongoose, async (session) => {
    const journal = await models.JournalEntry.findOne(findJournalFilter(idOrNumber, models.mongoose)).session(session);
    if (!journal) {
      throw new AccountingError(404, 'Journal entry not found.');
    }

    if (journal.status === 'Posted') {
      if (cleanKey && journal.postIdempotencyKey === cleanKey) {
        const ledgerCount = await models.GeneralLedger.countDocuments({ journalEntryId: journal._id }).session(session);
        if (ledgerCount === journal.lines.length) {
          return { success: true, idempotentReplay: true, journal };
        }
      }
      throw new AccountingError(409, 'Journal entry has already been posted.');
    }

    if (journal.status !== 'Approved') {
      throw new AccountingError(409, 'Journal entry must be Approved before posting.');
    }

    if (actorTouchedPriorStages(journal, actor.sub, ['Draft', 'For Verification', 'Verified'])) {
      throw new AccountingError(
        403,
        'Separation of duties violation: you cannot post a journal you prepared or verified.',
      );
    }

    await ensurePeriodOpen(journal.accountingPeriod, models, session);

    const datePeriod = formatUtcPeriod(parseJournalDate(journal.journalDate));
    if (datePeriod !== journal.accountingPeriod) {
      throw new AccountingError(409, 'Journal date does not match accounting period.');
    }

    if (!Array.isArray(journal.lines) || journal.lines.length < 2) {
      throw new AccountingError(409, 'Journal entry has fewer than 2 lines.');
    }

    let totalDebitCents = 0;
    let totalCreditCents = 0;
    const ledgerPayloads = [];
    const postedAt = new Date();

    for (let index = 0; index < journal.lines.length; index += 1) {
      const line = journal.lines[index];
      const lineIndex = Number.isInteger(line.lineIndex) ? line.lineIndex : index;
      const coa = await models.ChartOfAccount.findOne({
        accountCode: normalizeAccountCode(line.accountCode),
        isActive: true,
      }).session(session);
      if (!coa) {
        throw new AccountingError(409, `Account code "${line.accountCode}" is invalid or inactive.`);
      }

      const debitCents = strictCentsFromValue(line.debitAmount, `Line ${lineIndex + 1} debitAmount`, 409);
      const creditCents = strictCentsFromValue(line.creditAmount, `Line ${lineIndex + 1} creditAmount`, 409);
      if ((debitCents > 0 && creditCents > 0) || (debitCents === 0 && creditCents === 0)) {
        throw new AccountingError(409, 'Persisted journal line has invalid debit/credit amounts.');
      }

      totalDebitCents += debitCents;
      totalCreditCents += creditCents;

      ledgerPayloads.push({
        journalEntryId: journal._id,
        journalId: journal.journalNumber,
        lineIndex,
        lineKey: `${journal.journalNumber}#${lineIndex}`,
        transactionId: journal.sourceTransactionId || null,
        accountingPeriod: journal.accountingPeriod,
        accountCode: coa.accountCode,
        accountName: coa.accountName,
        accountType: coa.accountType,
        normalBalance: coa.normalBalance,
        debitAmount: decimalFromCents(debitCents),
        creditAmount: decimalFromCents(creditCents),
        journalDate: journal.journalDate,
        postingDate: postedAt,
        description: journal.description,
        preparedBy: journal.preparedBy,
        postedBy: actor.sub,
        reconciledStatus: 'Pending',
      });
    }

    if (totalDebitCents <= 0 || totalDebitCents !== totalCreditCents) {
      throw new AccountingError(409, 'Journal entry debits and credits do not balance.');
    }

    const updatedJournal = await models.JournalEntry.findOneAndUpdate(
      { _id: journal._id, status: 'Approved' },
      {
        $set: {
          status: 'Posted',
          postedBy: actor.sub,
          postedAt,
          ...(cleanKey ? { postIdempotencyKey: cleanKey } : {}),
        },
        $push: {
          stageHistory: {
            status: 'Posted',
            actorId: actor.sub,
            role: actor.role,
            at: postedAt,
            remarks: String(remarks || 'Posted to General Ledger').trim(),
          },
        },
      },
      { new: true, session },
    );

    if (!updatedJournal) {
      throw new AccountingError(409, 'Journal entry status changed concurrently and could not be posted.');
    }

    await models.GeneralLedger.insertMany(ledgerPayloads, { session, ordered: true });

    await writeAuditLog(models, session, {
      actor,
      action: 'Posted journal entry to General Ledger',
      relatedRecordId: updatedJournal.journalNumber,
      previousValue: 'Approved',
      newValue: 'Posted',
      reason: String(remarks || '').trim(),
    });

    return { success: true, idempotentReplay: false, journal: updatedJournal };
  });
}

async function queryGeneralLedger({
  accountCode,
  period,
  startDate,
  endDate,
  page = 1,
  limit = 50,
}, dependencies = {}) {
  const models = getModels(dependencies);
  const filter = {};

  if (accountCode) {
    const normalizedCode = normalizeAccountCode(accountCode);
    const coa = await models.ChartOfAccount.findOne({ accountCode: normalizedCode }).lean();
    if (!coa) {
      throw new AccountingError(404, `Account code "${normalizedCode}" was not found.`);
    }
    filter.accountCode = normalizedCode;
  }

  if (period) {
    filter.accountingPeriod = normalizePeriod(period);
  }

  if (startDate || endDate) {
    filter.postingDate = {};
    if (startDate) {
      const start = new Date(startDate);
      if (Number.isNaN(start.getTime())) {
        throw new AccountingError(400, 'Invalid startDate filter.');
      }
      filter.postingDate.$gte = start;
    }
    if (endDate) {
      const end = new Date(endDate);
      if (Number.isNaN(end.getTime())) {
        throw new AccountingError(400, 'Invalid endDate filter.');
      }
      filter.postingDate.$lte = end;
    }
    if (filter.postingDate.$gte && filter.postingDate.$lte && filter.postingDate.$gte > filter.postingDate.$lte) {
      throw new AccountingError(400, 'startDate cannot be after endDate.');
    }
  }

  const pageNum = Math.max(Number.parseInt(page, 10) || 1, 1);
  const pageSize = Math.min(Math.max(Number.parseInt(limit, 10) || 50, 1), 200);
  const skip = (pageNum - 1) * pageSize;

  const [total, allPriorAndPageEntries, accounts] = await Promise.all([
    models.GeneralLedger.countDocuments(filter),
    models.GeneralLedger.find(filter)
      .sort({ postingDate: 1, createdAt: 1, _id: 1 })
      .limit(skip + pageSize)
      .lean(),
    models.ChartOfAccount.find({}).lean(),
  ]);

  const accountMap = new Map(accounts.map((acc) => [acc.accountCode, acc]));
  const runningByAccount = new Map();
  const rows = [];

  for (let i = 0; i < allPriorAndPageEntries.length; i += 1) {
    const entry = allPriorAndPageEntries[i];
    const coa = accountMap.get(entry.accountCode);
    if (!coa) {
      throw new AccountingError(500, `Ledger integrity error: unknown account code "${entry.accountCode}".`);
    }

    const debitCents = strictCentsFromValue(entry.debitAmount, 'Ledger debitAmount', 500);
    const creditCents = strictCentsFromValue(entry.creditAmount, 'Ledger creditAmount', 500);
    const prevCents = runningByAccount.get(coa.accountCode) || 0;
    const deltaCents = coa.normalBalance === 'Debit'
      ? (debitCents - creditCents)
      : (creditCents - debitCents);
    const nextCents = prevCents + deltaCents;
    runningByAccount.set(coa.accountCode, nextCents);

    if (i >= skip) {
      rows.push({
        id: entry._id.toString(),
        journalEntryId: entry.journalEntryId ? entry.journalEntryId.toString() : null,
        journalId: entry.journalId,
        lineIndex: entry.lineIndex,
        accountingPeriod: entry.accountingPeriod,
        accountCode: coa.accountCode,
        accountName: coa.accountName,
        accountType: coa.accountType,
        normalBalance: coa.normalBalance,
        debitAmount: debitCents / 100,
        creditAmount: creditCents / 100,
        runningBalance: nextCents / 100,
        journalDate: entry.journalDate,
        postingDate: entry.postingDate,
        description: entry.description,
      });
    }
  }

  return {
    rows,
    pagination: {
      page: pageNum,
      limit: pageSize,
      total,
      totalPages: Math.ceil(total / pageSize) || 1,
      hasMore: skip + rows.length < total,
    },
  };
}

async function getBankAccountLedgerSnapshot({ accountCode, period }, dependencies = {}) {
  const models = getModels(dependencies);
  const normalizedCode = normalizeAccountCode(accountCode);
  const normalizedPeriod = normalizePeriod(period);
  const account = await models.ChartOfAccount.findOne({ accountCode: normalizedCode }).lean();
  if (!account) {
    throw new AccountingError(404, `Account code "${normalizedCode}" was not found.`);
  }
  if (account.accountType !== 'Asset' || account.normalBalance !== 'Debit') {
    throw new AccountingError(400, 'Bank reconciliation requires an Asset account with Debit normal balance.');
  }

  const [year, month] = normalizedPeriod.split('-').map(Number);
  const periodStart = new Date(Date.UTC(year, month - 1, 1));
  const periodEndExclusive = new Date(Date.UTC(year, month, 1));
  const ledgerEntries = await models.GeneralLedger.find({
    accountCode: normalizedCode,
    postingDate: { $lt: periodEndExclusive },
  })
    .sort({ postingDate: 1, createdAt: 1, _id: 1 })
    .lean();

  let openingBookBalanceCents = 0;
  let bookBalanceCents = 0;
  const periodEntries = [];
  const priorEntries = [];
  for (const entry of ledgerEntries) {
    const debitCents = strictCentsFromValue(entry.debitAmount, 'Ledger debitAmount', 500);
    const creditCents = strictCentsFromValue(entry.creditAmount, 'Ledger creditAmount', 500);
    const signedImpactCents = debitCents - creditCents;
    const nextBalance = bookBalanceCents + signedImpactCents;
    if (!Number.isSafeInteger(nextBalance)) {
      throw new AccountingError(500, 'Bank ledger balance exceeds the safe integer-cent range.');
    }
    bookBalanceCents = nextBalance;

    if (entry.postingDate < periodStart) {
      openingBookBalanceCents += signedImpactCents;
      if (!Number.isSafeInteger(openingBookBalanceCents)) {
        throw new AccountingError(500, 'Opening bank ledger balance exceeds the safe integer-cent range.');
      }
      priorEntries.push({
        id: entry._id.toString(),
        transactionId: entry.transactionId ? entry.transactionId.toString() : null,
        journalId: entry.journalId,
        accountCode: entry.accountCode,
        debitCents,
        creditCents,
        signedImpactCents,
        postingDate: entry.postingDate,
        description: entry.description || '',
      });
    } else {
      periodEntries.push({
        id: entry._id.toString(),
        transactionId: entry.transactionId ? entry.transactionId.toString() : null,
        journalId: entry.journalId,
        accountCode: entry.accountCode,
        debitCents,
        creditCents,
        signedImpactCents,
        postingDate: entry.postingDate,
        description: entry.description || '',
      });
    }
  }

  return {
    accountCode: normalizedCode,
    accountingPeriod: normalizedPeriod,
    periodStart,
    periodEndExclusive,
    openingBookBalanceCents,
    bookBalanceCents,
    priorEntries,
    periodEntries,
  };
}

function parseTrialBalanceDate(value, label) {
  const date = value instanceof Date ? new Date(value.getTime()) : new Date(String(value));
  if (Number.isNaN(date.getTime())) {
    throw new AccountingError(400, `Invalid ${label} filter.`);
  }
  return date;
}

function normalizeTrialBalanceScope(scope) {
  const options = typeof scope === 'string' ? { period: scope } : (scope || {});
  if (typeof options !== 'object' || Array.isArray(options)) {
    throw new AccountingError(400, 'Invalid trial balance filter.');
  }

  const hasPeriod = options.period != null && String(options.period).trim() !== '';
  const hasStartDate = options.startDate != null;
  const hasEndDate = options.endDate != null;
  const hasAsOf = options.asOf != null;
  const hasDateRange = hasStartDate || hasEndDate;

  if ((hasPeriod && (hasDateRange || hasAsOf)) || (hasAsOf && hasDateRange)) {
    throw new AccountingError(400, 'Use one trial balance scope: period, date range, or asOf.');
  }
  if (hasStartDate !== hasEndDate) {
    throw new AccountingError(400, 'Both startDate and endDate are required for a trial balance date range.');
  }

  const filter = {};
  let normalizedPeriod = null;
  let startDate = null;
  let endDate = null;
  let asOf = null;

  if (hasPeriod) {
    normalizedPeriod = normalizePeriod(options.period);
    filter.accountingPeriod = normalizedPeriod;
  } else if (hasAsOf) {
    asOf = parseTrialBalanceDate(options.asOf, 'asOf');
    filter.postingDate = { $lte: asOf };
  } else if (hasDateRange) {
    startDate = parseTrialBalanceDate(options.startDate, 'startDate');
    endDate = parseTrialBalanceDate(options.endDate, 'endDate');
    if (startDate > endDate) {
      throw new AccountingError(400, 'startDate cannot be after endDate.');
    }
    filter.postingDate = { $gte: startDate, $lte: endDate };
  }

  return { filter, normalizedPeriod, startDate, endDate, asOf };
}

async function buildTrialBalance(scope, dependencies = {}) {
  const models = getModels(dependencies);
  const normalizedScope = normalizeTrialBalanceScope(scope);
  const [ledgerEntries, accounts] = await Promise.all([
    models.GeneralLedger.find(normalizedScope.filter).lean(),
    models.ChartOfAccount.find({}).sort({ accountCode: 1 }).lean(),
  ]);

  const accountBalances = new Map();
  for (const acc of accounts) {
    accountBalances.set(acc.accountCode, {
      accountCode: acc.accountCode,
      accountName: acc.accountName,
      accountType: acc.accountType,
      normalBalance: acc.normalBalance,
      totalDebitCents: 0,
      totalCreditCents: 0,
    });
  }

  for (const entry of ledgerEntries) {
    const code = normalizeAccountCode(entry.accountCode);
    const bucket = accountBalances.get(code);
    if (!bucket) {
      throw new AccountingError(
        500,
        `Trial Balance integrity error: posted ledger references unknown account code "${code}".`,
      );
    }
    bucket.totalDebitCents = addSafeCents(
      bucket.totalDebitCents,
      strictCentsFromValue(entry.debitAmount, 'Ledger debitAmount', 500),
      'Account debit total',
    );
    bucket.totalCreditCents = addSafeCents(
      bucket.totalCreditCents,
      strictCentsFromValue(entry.creditAmount, 'Ledger creditAmount', 500),
      'Account credit total',
    );
  }

  const rows = [];
  let grandDebitCents = 0;
  let grandCreditCents = 0;
  const accountTypeTotalsCents = Object.fromEntries(ACCOUNT_TYPES.map((type) => [type, 0]));

  for (const entry of accountBalances.values()) {
    if (entry.totalDebitCents === 0 && entry.totalCreditCents === 0) continue;
    if (!Object.prototype.hasOwnProperty.call(accountTypeTotalsCents, entry.accountType)) {
      throw new AccountingError(500, `Trial Balance integrity error: unknown account type "${entry.accountType}".`);
    }

    let debitBalanceCents = 0;
    let creditBalanceCents = 0;

    if (entry.normalBalance === 'Debit') {
      const net = entry.totalDebitCents - entry.totalCreditCents;
      if (net >= 0) debitBalanceCents = net;
      else creditBalanceCents = Math.abs(net);
    } else {
      const net = entry.totalCreditCents - entry.totalDebitCents;
      if (net >= 0) creditBalanceCents = net;
      else debitBalanceCents = Math.abs(net);
    }

    grandDebitCents = addSafeCents(grandDebitCents, debitBalanceCents, 'Trial Balance debit total');
    grandCreditCents = addSafeCents(grandCreditCents, creditBalanceCents, 'Trial Balance credit total');
    const normalBalanceCents = entry.normalBalance === 'Debit'
      ? debitBalanceCents - creditBalanceCents
      : creditBalanceCents - debitBalanceCents;
    accountTypeTotalsCents[entry.accountType] = addSafeCents(
      accountTypeTotalsCents[entry.accountType],
      normalBalanceCents,
      `${entry.accountType} total`,
    );

    rows.push({
      accountCode: entry.accountCode,
      accountName: entry.accountName,
      accountType: entry.accountType,
      normalBalance: entry.normalBalance,
      debitBalanceCents,
      creditBalanceCents,
      debitBalance: debitBalanceCents / 100,
      creditBalance: creditBalanceCents / 100,
    });
  }

  return {
    ...normalizedScope,
    rows,
    sourceEntryCount: ledgerEntries.length,
    accountTypeTotalsCents,
    grandDebitCents,
    grandCreditCents,
    isBalanced: grandDebitCents === grandCreditCents,
  };
}

async function computeTrialBalanceCents(scope, dependencies = {}) {
  const result = await buildTrialBalance(scope, dependencies);
  return {
    accountingPeriod: result.normalizedPeriod,
    asOf: result.asOf ? result.asOf.toISOString() : null,
    startDate: result.startDate ? result.startDate.toISOString() : null,
    endDate: result.endDate ? result.endDate.toISOString() : null,
    rows: result.rows.map((row) => ({
      accountCode: row.accountCode,
      accountName: row.accountName,
      accountType: row.accountType,
      normalBalance: row.normalBalance,
      debitBalanceCents: row.debitBalanceCents,
      creditBalanceCents: row.creditBalanceCents,
    })),
    accountTypeTotalsCents: result.accountTypeTotalsCents,
    grandTotalDebitCents: result.grandDebitCents,
    grandTotalCreditCents: result.grandCreditCents,
    isBalanced: result.isBalanced,
    sourceEntryCount: result.sourceEntryCount,
    hasPostedEntries: result.sourceEntryCount > 0,
  };
}

async function computeTrialBalance(scope, dependencies = {}) {
  const result = await buildTrialBalance(scope, dependencies);
  return {
    accountingPeriod: result.normalizedPeriod || 'All Periods',
    rows: result.rows.map((row) => ({
      accountCode: row.accountCode,
      accountName: row.accountName,
      accountType: row.accountType,
      normalBalance: row.normalBalance,
      debitBalance: row.debitBalance,
      creditBalance: row.creditBalance,
    })),
    grandTotalDebit: result.grandDebitCents / 100,
    grandTotalCredit: result.grandCreditCents / 100,
    isBalanced: result.isBalanced,
  };
}

async function summarizeTrialBalanceByType(scope, dependencies = {}) {
  const result = await buildTrialBalance(scope, dependencies);

  return {
    accountingPeriod: result.normalizedPeriod || null,
    asOf: result.asOf ? result.asOf.toISOString() : null,
    startDate: result.startDate ? result.startDate.toISOString() : null,
    endDate: result.endDate ? result.endDate.toISOString() : null,
    accountTypeTotalsCents: result.accountTypeTotalsCents,
    grandTotalDebitCents: result.grandDebitCents,
    grandTotalCreditCents: result.grandCreditCents,
    isBalanced: result.isBalanced,
  };
}

async function setAccountingPeriodStatus({ period, status, remarks, actor }, dependencies = {}) {
  const models = getModels(dependencies);
  const normalizedPeriod = normalizePeriod(period);
  if (!['Open', 'Closed', 'Locked'].includes(status)) {
    throw new AccountingError(400, 'Period status must be Open, Closed, or Locked.');
  }

  return runInTransaction(models.mongoose, async (session) => {
    const existing = await models.AccountingPeriod.findOne({ period: normalizedPeriod }).session(session);
    const previousStatus = existing ? existing.status : 'Open (implicit)';

    if (existing && existing.status === 'Locked' && status !== 'Locked') {
      throw new AccountingError(409, `Accounting period ${normalizedPeriod} is Locked and cannot be reopened here.`);
    }

    const now = new Date();
    const update = {
      status,
      remarks: String(remarks || '').trim(),
    };
    if (status === 'Open') update.openedBy = actor.sub;
    if (status === 'Closed') {
      update.closedBy = actor.sub;
      update.closedAt = now;
    }
    if (status === 'Locked') {
      update.lockedBy = actor.sub;
      update.lockedAt = now;
    }

    const doc = await models.AccountingPeriod.findOneAndUpdate(
      { period: normalizedPeriod },
      { $set: update },
      { new: true, upsert: true, session },
    );

    await writeAuditLog(models, session, {
      actor,
      action: `Set accounting period ${normalizedPeriod} to ${status}`,
      relatedRecordId: normalizedPeriod,
      previousValue: previousStatus,
      newValue: status,
      reason: update.remarks,
    });

    return doc;
  });
}

module.exports = {
  ACCOUNT_NORMAL_BALANCES,
  ACCOUNT_TYPES,
  AccountingError,
  JOURNAL_STATUSES,
  NORMAL_BALANCES,
  computeTrialBalance,
  computeTrialBalanceCents,
  getBankAccountLedgerSnapshot,
  summarizeTrialBalanceByType,
  createChartOfAccount,
  deleteChartOfAccount,
  postJournal,
  prepareJournal,
  queryGeneralLedger,
  setAccountingPeriodStatus,
  transitionJournalStatus,
  updateChartOfAccount,
  updateDraftJournal,
  validateJournalInput,
};
