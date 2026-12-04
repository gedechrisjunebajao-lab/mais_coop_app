const mongoose = require('mongoose');
const { randomUUID } = require('node:crypto');
const {
  BankReconciliationError,
  LEASE_MS,
  getModels,
  requireBaseCurrency,
  requireRole,
  requireText,
  requireIdempotencyKey,
  requireObjectId,
  requirePeriod,
  previousPeriod,
  nextPeriod,
  makeAuditEvent,
  withOptionalTransaction,
  isDuplicateKey,
  writeAuditProjection,
} = require('./common');
const {
  parseStatementCsv,
  safeFileName,
} = require('./bankReconciliationValidation');

async function ensureSlot(models, bankAccountId, period) {
  try {
    return await models.BankStatementPeriod.findOneAndUpdate(
      { bankAccountId, period },
      { $setOnInsert: { bankAccountId, period } },
      { new: true, upsert: true },
    );
  } catch (error) {
    if (!isDuplicateKey(error)) throw error;
    return models.BankStatementPeriod.findOne({ bankAccountId, period });
  }
}

async function acquireCorrectionCaseLease(models, bankAccountId, period) {
  let caseDoc;
  try {
    caseDoc = await models.BankReconciliationCase.findOneAndUpdate(
      { bankAccountId, period },
      { $setOnInsert: { bankAccountId, period } },
      { new: true, upsert: true },
    );
  } catch (error) {
    if (!isDuplicateKey(error)) throw error;
    caseDoc = await models.BankReconciliationCase.findOne({ bankAccountId, period });
  }
  const owner = randomUUID();
  const now = models.now();
  const leased = await models.BankReconciliationCase.findOneAndUpdate(
    {
      _id: caseDoc._id,
      currentRunId: caseDoc.currentRunId || null,
      revision: caseDoc.revision,
      committedSequence: caseDoc.committedSequence,
      $or: [{ leaseExpiresAt: null }, { leaseExpiresAt: { $lte: now } }],
    },
    {
      $set: { leaseOwner: owner, leaseExpiresAt: new Date(now.getTime() + LEASE_MS) },
      $inc: { leaseVersion: 1 },
    },
    { new: true },
  );
  if (!leased) {
    throw new BankReconciliationError(409, 'A reconciliation is being prepared or reviewed; statement correction must wait.');
  }
  if (leased.currentRunId) {
    const activeRun = await models.BankReconciliationRun.findById(leased.currentRunId).lean();
    if (!['Finalized', 'Finalized with Discrepancy', 'Rejected'].includes(activeRun?.status)) {
      await releaseCorrectionCaseLease(models, leased, owner);
      throw new BankReconciliationError(
        409,
        'A statement cannot be superseded while its reconciliation is editable, submitted, or under review.',
      );
    }
  }
  return { caseDoc: leased, owner, version: leased.leaseVersion };
}

async function releaseCorrectionCaseLease(models, caseLease, owner = caseLease.owner) {
  await models.BankReconciliationCase.updateOne(
    { _id: caseLease.caseDoc?._id || caseLease._id, leaseOwner: owner, leaseVersion: caseLease.version || caseLease.leaseVersion },
    { $set: { leaseOwner: '', leaseExpiresAt: null } },
  );
}

async function renewCorrectionCaseLease(models, caseLease) {
  if (!caseLease) return;
  const result = await models.BankReconciliationCase.updateOne(
    {
      _id: caseLease.caseDoc._id,
      leaseOwner: caseLease.owner,
      leaseVersion: caseLease.version,
      leaseExpiresAt: { $gt: models.now() },
    },
    { $set: { leaseExpiresAt: new Date(models.now().getTime() + LEASE_MS) } },
  );
  if (result.modifiedCount !== 1) {
    throw new BankReconciliationError(409, 'Statement correction lost its reconciliation lease.');
  }
}

async function validateStatementContinuity(models, bankAccountId, period, openingBalanceCents, correctedClosingCents = null) {
  const priorSlot = await models.BankStatementPeriod.findOne({
    bankAccountId,
    period: previousPeriod(period),
  }).populate('currentStatementId').lean();
  if (priorSlot?.currentStatementId) {
    if (!['Accepted', 'ReadyToCommit'].includes(priorSlot.currentStatementId.status)) {
      throw new BankReconciliationError(409, 'The preceding statement is not accepted.');
    }
    if (priorSlot.currentStatementId.closingBalanceCents !== openingBalanceCents) {
      throw new BankReconciliationError(409, 'Statement opening balance must equal the preceding accepted statement closing balance.');
    }
  } else {
    const earlier = await models.BankStatementPeriod.findOne({
      bankAccountId,
      period: { $lt: period },
      currentStatementId: { $ne: null },
    }).lean();
    if (earlier) {
      throw new BankReconciliationError(409, 'Statements must be imported in consecutive accounting-period order.');
    }
  }

  const nextSlot = await models.BankStatementPeriod.findOne({
    bankAccountId,
    period: nextPeriod(period),
    currentStatementId: { $ne: null },
  }).populate('currentStatementId').lean();
  if (!priorSlot?.currentStatementId && nextSlot?.currentStatementId && correctedClosingCents == null) {
    throw new BankReconciliationError(409, 'Statements must be imported in consecutive accounting-period order.');
  }
  if (nextSlot?.currentStatementId && correctedClosingCents != null &&
    nextSlot.currentStatementId.openingBalanceCents !== correctedClosingCents) {
    throw new BankReconciliationError(
      409,
      'The corrected closing balance would break the next accepted statement opening. Correct later statement periods in order.',
    );
  }
  if (!nextSlot) {
    const later = await models.BankStatementPeriod.findOne({
      bankAccountId,
      period: { $gt: period },
      currentStatementId: { $ne: null },
    }).lean();
    if (later) {
      throw new BankReconciliationError(409, 'Statement periods must be corrected consecutively; a later statement already exists.');
    }
  }
}

async function renewImportLease(models, slotId, statementId, owner, version, correctionCaseLease = null) {
  const renewed = await models.BankStatementPeriod.updateOne(
    {
      _id: slotId,
      pendingImportId: statementId,
      leaseOwner: owner,
      leaseVersion: version,
      leaseExpiresAt: { $gt: models.now() },
    },
    { $set: { leaseExpiresAt: new Date(models.now().getTime() + LEASE_MS) } },
  );
  if (renewed.modifiedCount !== 1) {
    throw new BankReconciliationError(409, 'Statement import lost its recovery lease.');
  }
  await renewCorrectionCaseLease(models, correctionCaseLease);
}

async function acquireImportSlot(models, slot, statementId, currentStatementId) {
  const owner = randomUUID();
  const now = models.now();
  const leased = await models.BankStatementPeriod.findOneAndUpdate(
    {
      _id: slot._id,
      currentStatementId: currentStatementId || null,
      pendingImportId: null,
      $or: [{ leaseExpiresAt: null }, { leaseExpiresAt: { $lte: now } }],
    },
    {
      $set: {
        pendingImportId: statementId,
        leaseOwner: owner,
        leaseExpiresAt: new Date(now.getTime() + LEASE_MS),
      },
      $inc: { leaseVersion: 1 },
    },
    { new: true },
  );
  if (!leased) throw new BankReconciliationError(409, 'Another import or recovery operation holds this statement period.');
  return { owner, version: leased.leaseVersion, slot: leased };
}

async function commitImport(models, { slotId, statementId, expectedCurrentId, owner, version }) {
  const now = models.now();
  const filter = {
    _id: slotId,
    pendingImportId: statementId,
    leaseOwner: owner,
    leaseVersion: version,
    leaseExpiresAt: { $gt: now },
    currentStatementId: expectedCurrentId || null,
  };
  await withOptionalTransaction(models, async (session) => {
    const updatedSlot = await models.BankStatementPeriod.findOneAndUpdate(
      filter,
      {
        $set: {
          currentStatementId: statementId,
          pendingImportId: null,
          leaseOwner: '',
          leaseExpiresAt: null,
        },
      },
      { new: true, ...(session ? { session } : {}) },
    );
    if (!updatedSlot) throw new BankReconciliationError(409, 'Statement import lost its commit reservation.');

    if (session) {
      const updatedStatement = await models.BankStatement.updateOne(
        { _id: statementId, status: 'ReadyToCommit' },
        { $set: { status: 'Accepted', committedAt: now } },
        { session },
      );
      if (updatedStatement.modifiedCount !== 1) {
        throw new BankReconciliationError(409, 'Statement is not ready to commit.');
      }
    }
  });

  if (!await requireStandaloneFallback(models)) {
    await models.BankStatement.updateOne(
      { _id: statementId, status: 'ReadyToCommit' },
      { $set: { status: 'Accepted', committedAt: now } },
    );
  }
}

async function requireStandaloneFallback(models) {
  const { transactionSupport } = require('./common');
  return transactionSupport(models);
}

async function importStatement(input, dependencies = {}) {
  const models = getModels(dependencies);
  requireBaseCurrency();
  const period = String(input.period || '').trim();
  requireRole(input.actor, ['bookkeepingOfficer', 'accountingOfficer']);
  const idempotencyKey = requireIdempotencyKey(input.idempotencyKey);
  requireObjectId(input.bankAccountId, 'Bank account ID');
  const parsed = parseStatementCsv(input.csvBuffer, {
    period,
    openingBalance: input.openingBalance,
    closingBalance: input.closingBalance,
  });
  const fileName = safeFileName(input.fileName);
  const account = await models.BankAccount.findOne({
    _id: input.bankAccountId,
    isActive: true,
    currency: 'PHP',
  }).lean();
  if (!account) throw new BankReconciliationError(404, 'Active PHP bank account was not found.');
  const accountingPeriod = await models.AccountingPeriod.findOne({ period: parsed.period }).lean();
  if (accountingPeriod?.status === 'Locked') {
    throw new BankReconciliationError(409, 'A Locked accounting period is read-only in M10.');
  }

  const slot = await ensureSlot(models, account._id, parsed.period);
  const currentStatement = slot.currentStatementId
    ? await models.BankStatement.findById(slot.currentStatementId)
    : null;
  const priorRequest = await models.BankStatement.findOne({
    bankAccountId: account._id,
    idempotencyKey,
  }).lean();
  if (priorRequest) {
    if (priorRequest.canonicalFingerprint !== parsed.canonicalFingerprint) {
      throw new BankReconciliationError(409, 'Idempotency key was already used for a different CSV payload.');
    }
    return { statement: priorRequest, duplicate: true };
  }
  if (currentStatement?.canonicalFingerprint === parsed.canonicalFingerprint) {
    return { statement: currentStatement.toObject(), duplicate: true };
  }
  if (!currentStatement && input.actor.role !== 'bookkeepingOfficer') {
    throw new BankReconciliationError(403, 'Only a Bookkeeping Officer may import an initial statement.');
  }

  let correctionReason = '';
  if (currentStatement) {
    if (String(currentStatement._id) !== String(input.supersedesStatementId || '')) {
      throw new BankReconciliationError(409, 'A statement already exists for this account and period; an explicit correction is required.');
    }
    if (input.actor.role !== 'accountingOfficer') {
      throw new BankReconciliationError(403, 'Only an Accounting Officer may supersede a statement.');
    }
    correctionReason = requireText(input.correctionReason, 'Correction reason');
    const activeCase = await models.BankReconciliationCase.findOne({
      bankAccountId: account._id,
      period: parsed.period,
    }).lean();
    const activeRun = activeCase?.currentRunId
      ? await models.BankReconciliationRun.findById(activeCase.currentRunId).lean()
      : null;
    const finalized = !activeRun ||
      ['Finalized', 'Finalized with Discrepancy', 'Rejected'].includes(activeRun.status);
    const caseIsLeased = activeCase?.leaseOwner &&
      activeCase.leaseExpiresAt &&
      activeCase.leaseExpiresAt > models.now();
    if (!finalized || caseIsLeased) {
      throw new BankReconciliationError(
        409,
        'A statement cannot be superseded while its reconciliation is editable, submitted, or under review.',
      );
    }
    const laterReconciliation = await models.BankReconciliationCase.findOne({
      bankAccountId: account._id,
      period: { $gt: parsed.period },
      currentRunId: { $ne: null },
    }).lean();
    if (laterReconciliation) {
      throw new BankReconciliationError(
        409,
        'Only the latest reconciled period can be corrected; later finalized runs cannot be silently invalidated.',
      );
    }
  } else if (input.supersedesStatementId) {
    throw new BankReconciliationError(409, 'The statement to supersede is not the current accepted statement.');
  }
  await validateStatementContinuity(
    models,
    account._id,
    parsed.period,
    parsed.openingBalanceCents,
    currentStatement ? parsed.closingBalanceCents : null,
  );

  let correctionCaseLease = null;
  if (currentStatement) {
    correctionCaseLease = await acquireCorrectionCaseLease(models, account._id, parsed.period);
  }
  const statementId = new mongoose.Types.ObjectId();
  let lease;
  try {
    lease = await acquireImportSlot(models, slot, statementId, currentStatement?._id || null);
  } catch (error) {
    if (correctionCaseLease) await releaseCorrectionCaseLease(models, correctionCaseLease);
    throw error;
  }
  const revision = currentStatement ? currentStatement.revision + 1 : 1;
  const auditEvent = makeAuditEvent(input.actor, 'Imported bank statement', `BANK-STMT-${statementId}`, correctionReason, {
    period: parsed.period,
    bankAccountId: String(account._id),
    fileSha256: parsed.fileSha256,
    canonicalFingerprint: parsed.canonicalFingerprint,
  });

  try {
    await models.BankStatement.create({
      _id: statementId,
      bankAccountId: account._id,
      period: parsed.period,
      revision,
      supersedesStatementId: currentStatement?._id || null,
      status: 'Staging',
      fileName,
      idempotencyKey,
      importLeaseVersion: lease.version,
      fileSha256: parsed.fileSha256,
      canonicalFingerprint: parsed.canonicalFingerprint,
      lineCount: parsed.lineCount,
      openingBalanceCents: parsed.openingBalanceCents,
      closingBalanceCents: parsed.closingBalanceCents,
      totalDebitsCents: parsed.totalDebitsCents,
      totalCreditsCents: parsed.totalCreditsCents,
      uploadedBy: input.actor.sub,
      correctionReason,
      auditHistory: [auditEvent],
      auditOutbox: [auditEvent],
    });

    const lines = parsed.lines.map((line) => ({
      ...line,
      bankAccountId: account._id,
      statementId,
      importLeaseVersion: lease.version,
    }));
    for (let offset = 0; offset < lines.length; offset += 500) {
      await renewImportLease(
        models,
        lease.slot._id,
        statementId,
        lease.owner,
        lease.version,
        correctionCaseLease,
      );
      await models.BankStatementLine.insertMany(lines.slice(offset, offset + 500), { ordered: true });
    }
    await renewImportLease(
      models,
      lease.slot._id,
      statementId,
      lease.owner,
      lease.version,
      correctionCaseLease,
    );
    await models.BankStatement.updateOne(
      { _id: statementId, status: 'Staging', importLeaseVersion: lease.version },
      { $set: { status: 'ReadyToCommit' } },
    );
    await commitImport(models, {
      slotId: lease.slot._id,
      statementId,
      expectedCurrentId: currentStatement?._id || null,
      owner: lease.owner,
      version: lease.version,
    });
    await writeAuditProjection(models, auditEvent);
    await models.BankStatement.updateOne(
      { _id: statementId },
      { $pull: { auditOutbox: { eventId: auditEvent.eventId } } },
    );
    return {
      statement: await models.BankStatement.findById(statementId).lean(),
      duplicate: false,
    };
  } catch (error) {
    const slotAfterFailure = await models.BankStatementPeriod.findById(lease.slot._id).lean();
    const committed = String(slotAfterFailure?.currentStatementId || '') === String(statementId);
    if (!committed) {
      await models.BankStatement.updateOne(
        { _id: statementId, status: { $in: ['Staging', 'ReadyToCommit'] } },
        { $set: { status: 'Failed', failureReason: String(error.message || 'Import failed').slice(0, 1000) } },
      );
      await models.BankStatementPeriod.updateOne(
        {
          _id: lease.slot._id,
          pendingImportId: statementId,
          leaseOwner: lease.owner,
          leaseVersion: lease.version,
        },
        { $set: { pendingImportId: null, leaseOwner: '', leaseExpiresAt: null } },
      );
      await models.BankStatementLine.deleteMany({ statementId });
    }
    throw error;
  } finally {
    if (correctionCaseLease) await releaseCorrectionCaseLease(models, correctionCaseLease);
  }
}

async function listStatements({ bankAccountId, period }, dependencies = {}) {
  const models = getModels(dependencies);
  requireBaseCurrency();
  const filter = {};
  if (bankAccountId) filter.bankAccountId = requireObjectId(bankAccountId, 'Bank account ID');
  if (period) filter.period = requirePeriod(period);
  const statements = await models.BankStatement.find(filter)
    .sort({ period: -1, revision: -1 })
    .select(
      '_id bankAccountId period revision supersedesStatementId supersededBy status fileName fileSha256 canonicalFingerprint lineCount openingBalanceCents closingBalanceCents totalDebitsCents totalCreditsCents uploadedBy correctionReason failureReason committedAt createdAt',
    )
    .lean();
  const slots = await models.BankStatementPeriod.find({
    bankAccountId: { $in: [...new Set(statements.map((statement) => String(statement.bankAccountId)))] },
    period: { $in: [...new Set(statements.map((statement) => statement.period))] },
  }).select('bankAccountId period currentStatementId').lean();
  const currentIds = new Set(slots.map((slot) => String(slot.currentStatementId || '')).filter(Boolean));
  return statements.map((statement) => ({
    ...statement,
    isCurrent: currentIds.has(String(statement._id)),
  }));
}

async function verifyStagedStatement(models, statement) {
  const lines = await models.BankStatementLine.find({
    statementId: statement._id,
    importLeaseVersion: statement.importLeaseVersion,
  }).sort({ lineIndex: 1 }).lean();
  if (lines.length !== statement.lineCount) return false;
  let debits = 0;
  let credits = 0;
  for (const line of lines) {
    if (line.direction === 'Debit') debits += line.amountCents;
    else credits += line.amountCents;
    if (!Number.isSafeInteger(debits) || !Number.isSafeInteger(credits)) return false;
  }
  const openingPlusCredits = statement.openingBalanceCents + credits;
  const calculatedClosingCents = openingPlusCredits - debits;
  if (
    debits !== statement.totalDebitsCents ||
    credits !== statement.totalCreditsCents ||
    !Number.isSafeInteger(openingPlusCredits) ||
    !Number.isSafeInteger(calculatedClosingCents) ||
    calculatedClosingCents !== statement.closingBalanceCents
  ) return false;

  const canonicalRows = lines.map((line) => ({
    date: line.transactionDate.toISOString().slice(0, 10),
    description: line.description,
    reference: line.reference,
    checkNumber: line.checkNumber,
    externalTransactionId: line.externalTransactionId,
    direction: line.direction,
    amountCents: line.amountCents,
  }));
  canonicalRows.sort((left, right) => {
    const a = JSON.stringify(left);
    const b = JSON.stringify(right);
    return a < b ? -1 : a > b ? 1 : 0;
  });
  const fingerprint = require('./common').hash(JSON.stringify({
    period: statement.period,
    openingBalanceCents: statement.openingBalanceCents,
    closingBalanceCents: statement.closingBalanceCents,
    rows: canonicalRows,
  }));
  return fingerprint === statement.canonicalFingerprint;
}

async function recoverExpiredImports(dependencies = {}) {
  const models = getModels(dependencies);
  const now = models.now();
  const staleSlots = await models.BankStatementPeriod.find({
    pendingImportId: { $ne: null },
    leaseExpiresAt: { $lte: now },
  }).select('_id pendingImportId leaseVersion currentStatementId').lean();
  const results = [];

  for (const stale of staleSlots) {
    const owner = randomUUID();
    const claimed = await models.BankStatementPeriod.findOneAndUpdate(
      {
        _id: stale._id,
        pendingImportId: stale.pendingImportId,
        leaseVersion: stale.leaseVersion,
        leaseExpiresAt: { $lte: now },
      },
      {
        $set: {
          leaseOwner: owner,
          leaseExpiresAt: new Date(now.getTime() + LEASE_MS),
        },
        $inc: { leaseVersion: 1 },
      },
      { new: true },
    );
    if (!claimed) continue;

    const statement = await models.BankStatement.findById(stale.pendingImportId);
    if (!statement) {
      await models.BankStatementPeriod.updateOne(
        { _id: claimed._id, pendingImportId: stale.pendingImportId, leaseOwner: owner, leaseVersion: claimed.leaseVersion },
        { $set: { pendingImportId: null, leaseOwner: '', leaseExpiresAt: null } },
      );
      results.push({ statementId: String(stale.pendingImportId), outcome: 'released-missing-header' });
      continue;
    }
    if (String(claimed.currentStatementId || '') === String(statement._id)) {
      await models.BankStatement.updateOne(
        { _id: statement._id, status: 'ReadyToCommit' },
        { $set: { status: 'Accepted', committedAt: statement.committedAt || now } },
      );
      await models.BankStatementPeriod.updateOne(
        { _id: claimed._id, leaseOwner: owner, leaseVersion: claimed.leaseVersion },
        { $set: { leaseOwner: '', leaseExpiresAt: null } },
      );
      results.push({ statementId: String(statement._id), outcome: 'completed-commit' });
      continue;
    }

    const valid = await verifyStagedStatement(models, statement);
    const accountingPeriod = await models.AccountingPeriod.findOne({ period: statement.period }).lean();
    if (
      valid &&
      accountingPeriod?.status !== 'Locked' &&
      ['Staging', 'ReadyToCommit'].includes(statement.status)
    ) {
      let correctionCaseLease = null;
      try {
        if (statement.supersedesStatementId) {
          correctionCaseLease = await acquireCorrectionCaseLease(
            models,
            statement.bankAccountId,
            statement.period,
          );
        }
        if (statement.status === 'Staging') {
          await models.BankStatement.updateOne(
            { _id: statement._id, status: 'Staging' },
            { $set: { status: 'ReadyToCommit' } },
          );
        }
        await commitImport(models, {
          slotId: claimed._id,
          statementId: statement._id,
          expectedCurrentId: claimed.currentStatementId || null,
          owner,
          version: claimed.leaseVersion,
        });
      } finally {
        if (correctionCaseLease) {
          await releaseCorrectionCaseLease(models, correctionCaseLease);
        }
      }
      results.push({ statementId: String(statement._id), outcome: 'completed-validated-import' });
    } else {
      await models.BankStatement.updateOne(
        { _id: statement._id, status: { $in: ['Staging', 'ReadyToCommit'] } },
        {
          $set: {
            status: 'Failed',
            failureReason: accountingPeriod?.status === 'Locked'
              ? 'Accounting period was Locked before the import commit marker.'
              : 'Recovery validation failed; incomplete import was not committed.',
          },
        },
      );
      await models.BankStatementPeriod.updateOne(
        {
          _id: claimed._id,
          pendingImportId: statement._id,
          leaseOwner: owner,
          leaseVersion: claimed.leaseVersion,
        },
        { $set: { pendingImportId: null, leaseOwner: '', leaseExpiresAt: null } },
      );
      results.push({ statementId: String(statement._id), outcome: 'failed-incomplete-import' });
    }
  }

  const interruptedCommits = await models.BankStatement.find({
    status: 'ReadyToCommit',
    updatedAt: { $lte: new Date(now.getTime() - LEASE_MS) },
  }).lean();
  for (const statement of interruptedCommits) {
    const slot = await models.BankStatementPeriod.findOne({
      bankAccountId: statement.bankAccountId,
      period: statement.period,
    }).lean();
    if (String(slot?.currentStatementId || '') === String(statement._id)) {
      await models.BankStatement.updateOne(
        { _id: statement._id, status: 'ReadyToCommit' },
        { $set: { status: 'Accepted', committedAt: statement.committedAt || now } },
      );
      results.push({ statementId: String(statement._id), outcome: 'completed-commit-marker-recovery' });
    } else if (
      slot &&
      String(slot.pendingImportId || '') !== String(statement._id) &&
      (!slot.leaseOwner || !slot.leaseExpiresAt || slot.leaseExpiresAt <= now)
    ) {
      await models.BankStatement.updateOne(
        { _id: statement._id, status: 'ReadyToCommit' },
        { $set: { status: 'Failed', failureReason: 'Import was not the committed statement for its period.' } },
      );
      await models.BankStatementLine.deleteMany({ statementId: statement._id });
      results.push({ statementId: String(statement._id), outcome: 'failed-uncommitted-import' });
    }
  }

  const failedImports = await models.BankStatement.find({
    status: 'Failed',
    cleanedAt: null,
    updatedAt: { $lte: new Date(now.getTime() - LEASE_MS) },
  }).select('_id').lean();
  for (const failed of failedImports) {
    await models.BankStatementLine.deleteMany({ statementId: failed._id });
    await models.BankStatement.updateOne(
      { _id: failed._id, status: 'Failed', cleanedAt: null },
      { $set: { cleanedAt: models.now() } },
    );
  }

  return results;
}

module.exports = {
  importStatement,
  listStatements,
  recoverExpiredImports,
};
