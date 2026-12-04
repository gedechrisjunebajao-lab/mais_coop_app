const { randomUUID } = require('node:crypto');
const {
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
  previousPeriod,
  makeAuditEvent,
  eventFor,
  transactionSupport,
  withOptionalTransaction,
  isDuplicateKey,
  writeAuditProjection,
} = require('./common');
const { formatCents } = require('./bankReconciliationValidation');

async function assertPeriodWritable(models, period) {
  const periodDoc = await models.AccountingPeriod.findOne({ period }).lean();
  if (periodDoc?.status === 'Locked') {
    throw new BankReconciliationError(409, 'A Locked accounting period is read-only in M10.');
  }
}

async function validateBankAccountInput(input, models, existing = null) {
  requireBaseCurrency();
  const displayName = requireText(input.displayName, 'Display name', 120);
  const institution = requireText(input.institution, 'Institution', 120);
  const maskedAccountNumber = String(input.maskedAccountNumber || '').trim();
  if (!/^\*{4}\d{4}$/.test(maskedAccountNumber)) {
    throw new BankReconciliationError(400, 'Account number must be masked as **** followed by its last four digits.');
  }
  const currency = String(input.currency || '').trim().toUpperCase();
  if (currency !== 'PHP') throw new BankReconciliationError(400, 'Only the configured PHP base currency is supported.');
  const accountCode = String(input.accountCode || existing?.accountCode || '').trim().toUpperCase();
  if (!accountCode) throw new BankReconciliationError(400, 'A GL account code is required.');
  const chartAccount = await models.ChartOfAccount.findOne({ accountCode }).lean();
  if (!chartAccount || !chartAccount.isActive) {
    throw new BankReconciliationError(400, 'The linked Chart of Accounts entry must exist and be active.');
  }
  if (chartAccount.accountType !== 'Asset' || chartAccount.normalBalance !== 'Debit') {
    throw new BankReconciliationError(400, 'The linked GL account must be an Asset with Debit normal balance.');
  }
  return { displayName, institution, maskedAccountNumber, currency, accountCode };
}

async function createBankAccount(input, actor, dependencies = {}) {
  const models = getModels(dependencies);
  requireRole(actor, ['accountingOfficer']);
  const values = await validateBankAccountInput(input || {}, models);
  const event = makeAuditEvent(actor, 'Created M10 bank account', values.accountCode, '', values);
  let account;
  try {
    account = await models.BankAccount.create({
      bankAccountId: `BNK-${randomUUID()}`,
      ...values,
      isActive: true,
      createdBy: actor.sub,
      updatedBy: actor.sub,
      auditHistory: [event],
      auditOutbox: [event],
    });
  } catch (error) {
    if (isDuplicateKey(error)) {
      throw new BankReconciliationError(409, 'This GL account is already assigned to a bank registry entry.');
    }
    throw error;
  }
  await writeAuditProjection(models, event);
  await models.BankAccount.updateOne({ _id: account._id }, { $pull: { auditOutbox: { eventId: event.eventId } } });
  return account.toObject();
}

async function updateBankAccount(id, input, actor, dependencies = {}) {
  const models = getModels(dependencies);
  input = input || {};
  requireRole(actor, ['accountingOfficer']);
  requireObjectId(id, 'Bank account ID');
  const account = await models.BankAccount.findById(id);
  if (!account) throw new BankReconciliationError(404, 'Bank account was not found.');
  const requestedCode = String(input.accountCode || account.accountCode).trim().toUpperCase();
  if (requestedCode !== account.accountCode) {
    const hasHistory = await Promise.all([
      models.BankStatement.countDocuments({ bankAccountId: account._id }),
      models.BankReconciliationCase.countDocuments({ bankAccountId: account._id }),
    ]);
    if (hasHistory.some(Boolean)) {
      throw new BankReconciliationError(409, 'A bank account GL mapping cannot change after history exists.');
    }
  }
  const values = await validateBankAccountInput({ ...account.toObject(), ...input }, models, account);
  const isActive = input.isActive == null ? account.isActive : input.isActive;
  if (typeof isActive !== 'boolean') throw new BankReconciliationError(400, 'isActive must be a boolean.');
  const event = makeAuditEvent(actor, 'Updated M10 bank account', account.bankAccountId, '', {
    ...values,
    isActive,
  });
  Object.assign(account, values, { isActive, updatedBy: actor.sub });
  account.auditHistory.push(event);
  account.auditOutbox.push(event);
  try {
    await account.save();
  } catch (error) {
    if (isDuplicateKey(error)) {
      throw new BankReconciliationError(409, 'This GL account is already assigned to a bank registry entry.');
    }
    throw error;
  }
  await writeAuditProjection(models, event);
  await models.BankAccount.updateOne({ _id: account._id }, { $pull: { auditOutbox: { eventId: event.eventId } } });
  return account.toObject();
}

async function listBankAccounts(dependencies = {}) {
  const models = getModels(dependencies);
  requireBaseCurrency();
  return models.BankAccount.find({}).sort({ displayName: 1 }).lean();
}

async function ensureCase(models, bankAccountId, period) {
  try {
    return await models.BankReconciliationCase.findOneAndUpdate(
      { bankAccountId, period },
      { $setOnInsert: { bankAccountId, period } },
      { new: true, upsert: true },
    );
  } catch (error) {
    if (!isDuplicateKey(error)) throw error;
    return models.BankReconciliationCase.findOne({ bankAccountId, period });
  }
}

async function acquireCaseLease(models, caseId) {
  const owner = randomUUID();
  const now = models.now();
  const caseDoc = await models.BankReconciliationCase.findOneAndUpdate(
    {
      _id: caseId,
      $or: [{ leaseExpiresAt: null }, { leaseExpiresAt: { $lte: now } }],
    },
    {
      $set: { leaseOwner: owner, leaseExpiresAt: new Date(now.getTime() + LEASE_MS) },
      $inc: { leaseVersion: 1 },
    },
    { new: true },
  );
  if (!caseDoc) throw new BankReconciliationError(409, 'Another reconciliation or recovery operation holds this case.');
  return { caseDoc, owner, version: caseDoc.leaseVersion };
}

async function releaseLease(models, lease) {
  await models.BankReconciliationCase.updateOne(
    { _id: lease.caseDoc._id, leaseOwner: lease.owner, leaseVersion: lease.version },
    { $set: { leaseOwner: '', leaseExpiresAt: null } },
  );
}

async function readOperations(
  models,
  caseDoc,
  runId,
  maxSequence = caseDoc.committedSequence,
  allowHistorical = false,
) {
  if (!allowHistorical && String(caseDoc.currentRunId || '') !== String(runId)) {
    throw new BankReconciliationError(409, 'The reconciliation run is not the current revision.');
  }
  return models.BankReconciliationOperation.find({
    runId,
    sequence: { $lte: maxSequence },
    status: { $ne: 'Aborted' },
  }).sort({ sequence: 1 }).lean();
}

function replayOperations(operations) {
  const matches = new Map();
  const classifications = new Map();
  const openingItems = [];
  const duplicateAcknowledgements = new Set();
  const resolvedLines = new Set();
  const byId = new Map();

  for (const operation of operations) {
    byId.set(operation.operationId, operation);
    if (operation.type === 'Match') {
      for (const [id, active] of matches) {
        if (
          String(active.statementLineId) === String(operation.statementLineId) ||
          String(active.generalLedgerId) === String(operation.generalLedgerId)
        ) matches.delete(id);
      }
      classifications.delete(`line:${operation.statementLineId}`);
      classifications.delete(`gl:${operation.generalLedgerId}`);
      matches.set(operation.operationId, operation);
    } else if (operation.type === 'Unmatch') {
      const target = byId.get(operation.targetOperationId);
      if (target) matches.delete(target.operationId);
    } else if (operation.type === 'Classify') {
      const key = operation.statementLineId
        ? `line:${operation.statementLineId}`
        : operation.generalLedgerId
          ? `gl:${operation.generalLedgerId}`
          : `origin:${operation.originOperationId}`;
      classifications.set(key, operation);
    } else if (operation.type === 'ResolveOpeningDifference') {
      classifications.delete(`origin:${operation.targetOperationId}`);
      resolvedLines.add(String(operation.statementLineId));
    } else if (operation.type === 'OpeningDifference') {
      openingItems.push(operation);
    } else if (operation.type === 'AcknowledgeDuplicate') {
      duplicateAcknowledgements.add(operation.duplicateReviewGroup);
    }
  }
  return { matches, classifications, openingItems, duplicateAcknowledgements, resolvedLines };
}

async function previousFinalRun(models, bankAccountId, period) {
  const priorPeriod = previousPeriod(period);
  const priorSlot = await models.BankStatementPeriod.findOne({
    bankAccountId,
    period: priorPeriod,
  }).lean();
  if (!priorSlot?.currentStatementId) return null;
  const priorCase = await models.BankReconciliationCase.findOne({
    bankAccountId,
    period: priorPeriod,
  }).lean();
  if (!priorCase?.currentRunId) {
    throw new BankReconciliationError(409, 'The preceding statement must be reconciled before preparing this period.');
  }
  const priorRun = await models.BankReconciliationRun.findById(priorCase.currentRunId).lean();
  if (!priorRun || !['Finalized', 'Finalized with Discrepancy'].includes(priorRun.status)) {
    throw new BankReconciliationError(409, 'The preceding reconciliation must be finalized before preparing this period.');
  }
  return { priorCase, priorRun };
}

async function carryForward(models, previous) {
  if (!previous) return { operations: [], timingNetCents: 0 };
  const operations = await models.BankReconciliationOperation.find({
    runId: previous.priorRun._id,
    sequence: { $lte: previous.priorRun.finalSequence || 0 },
    status: { $ne: 'Aborted' },
  }).sort({ sequence: 1 }).lean();
  const state = replayOperations(operations);
  const carries = [];
  let timingNetCents = 0;
  const active = [...state.classifications.values(), ...state.openingItems];
  for (const item of active) {
    if (item.classification === 'DepositsInTransit' ||
      item.classification === 'OpeningDepositInTransit') {
      timingNetCents = safeSum(timingNetCents, item.amountCents, 'Carried-forward timing total');
      carries.push(item);
    } else if (item.classification === 'OutstandingCheck' ||
      item.classification === 'OpeningOutstandingCheck') {
      timingNetCents = safeSum(timingNetCents, -item.amountCents, 'Carried-forward timing total');
      carries.push(item);
    } else if (item.classification === 'UnmatchedBankItem' ||
      item.classification === 'UnmatchedBookItem') {
      carries.push(item);
    }
  }
  return { operations: carries, timingNetCents };
}

function operationForCarry(item, caseId, runId, sequence, actor, leaseVersion) {
  return {
    operationId: randomUUID(),
    caseId,
    runId,
    sequence,
    idempotencyKey: `carry-${item.operationId}`,
    type: 'Classify',
    statementLineId: item.statementLineId || null,
    generalLedgerId: item.generalLedgerId || null,
    sourceRunId: item.runId,
    originOperationId: item.operationId,
    classification: item.classification,
    amountCents: item.amountCents,
    evidenceReference: item.evidenceReference || '',
    reason: `Carried forward from finalized reconciliation ${item.runId}.`,
    actorId: actor.sub,
    actorRole: actor.role,
    actorName: actor.userId || actor.name || String(actor.sub),
    leaseVersion,
    status: 'Pending',
  };
}

async function createRun(models, {
  account,
  period,
  statement,
  previous,
  carried,
  actor,
  caseLease,
  supersedesRunId = null,
  preparerId = actor.sub,
  openingDifferenceEvidence = '',
  openingDifferenceReason = '',
  openingDifferenceClassification = '',
  revisionReason = '',
}) {
  const ledger = await models.getBankAccountLedgerSnapshot({
    accountCode: account.accountCode,
    period,
  });
  const openingDifferenceCents = safeSum(
    safeSum(
      ledger.openingBookBalanceCents,
      -statement.openingBalanceCents,
      'Opening reconciliation difference',
    ),
    -carried.timingNetCents,
    'Opening reconciliation difference',
  );
  if (!Number.isSafeInteger(openingDifferenceCents)) {
    throw new BankReconciliationError(500, 'Opening reconciliation difference exceeds the safe integer-cent range.');
  }
  if (openingDifferenceCents !== 0 &&
    (
      !String(openingDifferenceEvidence || '').trim() ||
      !String(openingDifferenceReason || '').trim() ||
      !['OpeningDepositInTransit', 'OpeningOutstandingCheck'].includes(openingDifferenceClassification)
    )) {
    throw new BankReconciliationError(
      400,
      'An opening difference requires a supported classification, reference, and explanation.',
    );
  }
  if (
    (openingDifferenceCents > 0 && openingDifferenceClassification !== 'OpeningDepositInTransit') ||
    (openingDifferenceCents < 0 && openingDifferenceClassification !== 'OpeningOutstandingCheck')
  ) {
    throw new BankReconciliationError(400, 'Opening difference classification does not agree with the bank-to-book sign.');
  }

  const revision = caseLease.caseDoc.revision + 1;
  const action = supersedesRunId ? 'Reopened M10 reconciliation' : 'Created M10 reconciliation run';
  const runEvent = makeAuditEvent(actor, action, `BANK-REC-${caseLease.caseDoc._id}-${revision}`, revisionReason, {
    period,
    statementId: String(statement._id),
    revision,
    supersedesRunId: supersedesRunId ? String(supersedesRunId) : null,
  });
  const run = await models.BankReconciliationRun.create({
    caseId: caseLease.caseDoc._id,
    bankAccountId: account._id,
    period,
    revision,
    supersedesRunId,
    priorPeriodRunId: previous?.priorRun._id || null,
    statementId: statement._id,
    statementFingerprint: statement.canonicalFingerprint,
    status: 'Initializing',
    openingBalanceCents: statement.openingBalanceCents,
    openingBookBalanceCents: ledger.openingBookBalanceCents,
    carriedForwardTimingCents: carried.timingNetCents,
    openingDifferenceCents,
    openingDifferenceEvidence: String(openingDifferenceEvidence || '').trim(),
    closingBalanceCents: statement.closingBalanceCents,
    statementDebitsCents: statement.totalDebitsCents,
    statementCreditsCents: statement.totalCreditsCents,
    preparerId,
    lifecycleEvents: [eventFor(actor, action.replace('M10 ', ''), revisionReason)],
    auditOutbox: [runEvent],
  });

  const seedOperations = carried.operations.map((item, index) =>
    operationForCarry(item, caseLease.caseDoc._id, run._id, index + 1, actor, caseLease.version));
  if (openingDifferenceCents !== 0) {
    seedOperations.push({
      operationId: randomUUID(),
      caseId: caseLease.caseDoc._id,
      runId: run._id,
      sequence: seedOperations.length + 1,
      idempotencyKey: `opening-${run._id.toString()}`,
      type: 'OpeningDifference',
        classification: openingDifferenceClassification,
      amountCents: Math.abs(openingDifferenceCents),
      evidenceReference: requireText(openingDifferenceEvidence, 'Opening difference supporting reference'),
      reason: requireText(openingDifferenceReason, 'Opening difference explanation'),
      actorId: actor.sub,
      actorRole: actor.role,
      actorName: actor.userId || actor.name || String(actor.sub),
      leaseVersion: caseLease.version,
      status: 'Pending',
    });
  }
  if (seedOperations.length) {
    await models.BankReconciliationOperation.insertMany(seedOperations, { ordered: true });
  }

  const transactionsSupported = await transactionSupport(models);
  await withOptionalTransaction(models, async (session) => {
    const pointer = await models.BankReconciliationCase.findOneAndUpdate(
      {
        _id: caseLease.caseDoc._id,
        currentRunId: caseLease.caseDoc.currentRunId || null,
        revision: caseLease.caseDoc.revision,
        committedSequence: caseLease.caseDoc.committedSequence,
        leaseOwner: caseLease.owner,
        leaseVersion: caseLease.version,
        leaseExpiresAt: { $gt: models.now() },
      },
      {
        $set: {
          currentRunId: run._id,
          revision,
          committedSequence: seedOperations.length,
          leaseOwner: '',
          leaseExpiresAt: null,
        },
      },
      { new: true, ...(session ? { session } : {}) },
    );
    if (!pointer) throw new BankReconciliationError(409, 'Reconciliation revision lost its commit reservation.');
    if (session) {
      await models.BankReconciliationOperation.updateMany(
        { runId: run._id, status: 'Pending', sequence: { $lte: seedOperations.length } },
        { $set: { status: 'Committed' } },
        { session },
      );
      const initialized = await models.BankReconciliationRun.updateOne(
        { _id: run._id, status: 'Initializing' },
        { $set: { status: 'Draft' } },
        { session },
      );
      if (initialized.modifiedCount !== 1) {
        throw new BankReconciliationError(503, 'Reconciliation revision could not be initialized.');
      }
    }
  });
  if (!transactionsSupported) {
    await models.BankReconciliationOperation.updateMany(
      { runId: run._id, status: 'Pending', sequence: { $lte: seedOperations.length } },
      { $set: { status: 'Committed' } },
    );
    const initialized = await models.BankReconciliationRun.updateOne(
      { _id: run._id, status: 'Initializing' },
      { $set: { status: 'Draft' } },
    );
    if (initialized.modifiedCount !== 1) {
      throw new BankReconciliationError(503, 'Reconciliation revision was committed but requires recovery before use.');
    }
  }
  await writeAuditProjection(models, runEvent);
  await models.BankReconciliationRun.updateOne(
    { _id: run._id },
    { $pull: { auditOutbox: { eventId: runEvent.eventId } } },
  );
  return models.BankReconciliationRun.findById(run._id).lean();
}

async function createReconciliation(input, dependencies = {}) {
  const models = getModels(dependencies);
  requireBaseCurrency();
  requireRole(input.actor, ['bookkeepingOfficer']);
  const period = requirePeriod(input.period);
  requireObjectId(input.bankAccountId, 'Bank account ID');
  const account = await models.BankAccount.findOne({
    _id: input.bankAccountId,
    isActive: true,
    currency: 'PHP',
  }).lean();
  if (!account) throw new BankReconciliationError(404, 'Active PHP bank account was not found.');
  const slot = await models.BankStatementPeriod.findOne({
    bankAccountId: account._id,
    period,
  }).lean();
  if (!slot?.currentStatementId) throw new BankReconciliationError(409, 'An accepted statement is required before reconciliation.');
  if (slot.pendingImportId) {
    throw new BankReconciliationError(409, 'A statement import or correction is in progress for this period.');
  }
  const statement = await models.BankStatement.findById(slot.currentStatementId).lean();
  if (!statement || !['Accepted', 'ReadyToCommit'].includes(statement.status)) {
    throw new BankReconciliationError(409, 'The current statement is not accepted.');
  }
  const periodDoc = await models.AccountingPeriod.findOne({ period }).lean();
  if (periodDoc?.status === 'Locked') throw new BankReconciliationError(409, 'A Locked accounting period is read-only in M10.');
  const previous = await previousFinalRun(models, account._id, period);
  const carried = await carryForward(models, previous);
  const caseDoc = await ensureCase(models, account._id, period);
  const caseLease = await acquireCaseLease(models, caseDoc._id);
  try {
    const currentSlot = await models.BankStatementPeriod.findById(slot._id).lean();
    if (
      !currentSlot ||
      String(currentSlot.currentStatementId || '') !== String(statement._id) ||
      currentSlot.pendingImportId
    ) {
      throw new BankReconciliationError(409, 'The accepted statement changed before reconciliation could be prepared.');
    }
    if (caseLease.caseDoc.currentRunId) {
      throw new BankReconciliationError(409, 'A reconciliation run already exists; use its workflow or the controlled reopen action.');
    }
    return await createRun(models, {
      account,
      period,
      statement,
      previous,
      carried,
      actor: input.actor,
      caseLease,
      openingDifferenceEvidence: input.openingDifferenceEvidence,
      openingDifferenceReason: input.openingDifferenceReason,
      openingDifferenceClassification: input.openingDifferenceClassification,
    });
  } catch (error) {
    await releaseLease(models, caseLease);
    throw error;
  }
}

async function reopenReconciliation({
  runId,
  reason,
  openingDifferenceEvidence,
  openingDifferenceReason,
  openingDifferenceClassification,
  actor,
}, dependencies = {}) {
  const models = getModels(dependencies);
  requireBaseCurrency();
  requireRole(actor, ['accountingOfficer']);
  requireObjectId(runId, 'Reconciliation run ID');
  const oldRun = await models.BankReconciliationRun.findById(runId).lean();
  if (!oldRun) throw new BankReconciliationError(404, 'Reconciliation run was not found.');
  if (!['Finalized', 'Finalized with Discrepancy', 'Rejected'].includes(oldRun.status)) {
    throw new BankReconciliationError(409, 'Only a finalized or rejected reconciliation can be reopened.');
  }
  const explanation = requireText(reason, 'Reopen reason');
  await assertPeriodWritable(models, oldRun.period);
  const account = await models.BankAccount.findById(oldRun.bankAccountId).lean();
  if (!account || account.currency !== 'PHP') {
    throw new BankReconciliationError(409, 'Bank account is unavailable for a new reconciliation revision.');
  }
  const slot = await models.BankStatementPeriod.findOne({
    bankAccountId: oldRun.bankAccountId,
    period: oldRun.period,
  }).lean();
  const statement = slot?.currentStatementId
    ? await models.BankStatement.findById(slot.currentStatementId).lean()
    : null;
  if (!statement || !['Accepted', 'ReadyToCommit'].includes(statement.status)) {
    throw new BankReconciliationError(409, 'A current accepted statement is required to reopen this period.');
  }
  const previous = await previousFinalRun(models, oldRun.bankAccountId, oldRun.period);
  const carried = await carryForward(models, previous);
  const caseLease = await acquireCaseLease(models, oldRun.caseId);
  try {
    const currentSlot = await models.BankStatementPeriod.findOne({
      bankAccountId: oldRun.bankAccountId,
      period: oldRun.period,
    }).lean();
    if (
      !currentSlot ||
      String(currentSlot.currentStatementId || '') !== String(statement._id) ||
      currentSlot.pendingImportId
    ) {
      throw new BankReconciliationError(409, 'The accepted statement changed before the new revision could be prepared.');
    }
    if (String(caseLease.caseDoc.currentRunId) !== String(oldRun._id)) {
      throw new BankReconciliationError(409, 'Only the current finalized revision can be reopened.');
    }
    const run = await createRun(models, {
      account,
      period: oldRun.period,
      statement,
      previous,
      carried,
      actor,
      caseLease,
      supersedesRunId: oldRun._id,
      preparerId: oldRun.preparerId,
      openingDifferenceEvidence,
      openingDifferenceReason,
      openingDifferenceClassification,
      revisionReason: explanation,
    });
    return models.BankReconciliationRun.findById(run._id).lean();
  } catch (error) {
    await releaseLease(models, caseLease);
    throw error;
  }
}

async function getContext(models, runId) {
  requireObjectId(runId, 'Reconciliation run ID');
  const run = await models.BankReconciliationRun.findById(runId).lean();
  if (!run) throw new BankReconciliationError(404, 'Reconciliation run was not found.');
  const caseDoc = await models.BankReconciliationCase.findById(run.caseId).lean();
  const isHistoricalFinal = String(caseDoc.currentRunId || '') !== String(run._id) &&
    ['Finalized', 'Finalized with Discrepancy', 'Rejected'].includes(run.status);
  const operations = await readOperations(
    models,
    caseDoc,
    run._id,
    run.finalSequence ?? caseDoc.committedSequence,
    isHistoricalFinal,
  );
  const [account, statement, currentLines] = await Promise.all([
    models.BankAccount.findById(run.bankAccountId).lean(),
    models.BankStatement.findById(run.statementId).lean(),
    models.BankStatementLine.find({ statementId: run.statementId }).sort({ lineIndex: 1 }).lean(),
  ]);
  if (!account) throw new BankReconciliationError(404, 'Bank account was not found.');
  const ledger = await models.getBankAccountLedgerSnapshot({
    accountCode: account.accountCode,
    period: run.period,
  });
  if (!statement || statement.canonicalFingerprint !== run.statementFingerprint) {
    throw new BankReconciliationError(409, 'The statement evidence does not match the run snapshot.');
  }
  const carriedGlIds = new Set(
    operations.map((operation) => operation.generalLedgerId && String(operation.generalLedgerId)).filter(Boolean),
  );
  const ledgerRows = new Map(
    [
      ...ledger.priorEntries.filter((entry) => carriedGlIds.has(entry.id)),
      ...ledger.periodEntries,
    ].map((entry) => [entry.id, entry]),
  );
  const carryLineIds = operations
    .map((operation) => operation.statementLineId)
    .filter(Boolean)
    .map(String)
    .filter((id) => !currentLines.some((line) => String(line._id) === id));
  const carryLines = carryLineIds.length
    ? await models.BankStatementLine.find({ _id: { $in: carryLineIds } }).lean()
    : [];
  const lines = [...currentLines, ...carryLines];
  const state = replayOperations(operations);
  const linkedTransactionIds = [...ledgerRows.values()]
    .map((entry) => entry.transactionId)
    .filter(Boolean);
  const transactions = linkedTransactionIds.length
    ? await models.Transaction.find({ _id: { $in: linkedTransactionIds } })
      .select('_id transactionId referenceNumber checkNumber')
      .lean()
    : [];
  const transactionMap = new Map(transactions.map((transaction) => [String(transaction._id), transaction]));
  return {
    run,
    caseDoc,
    account,
    statement,
    lines,
    currentLines,
    ledger,
    ledgerRows,
    transactionMap,
    operations,
    state,
  };
}

function lineById(context, id) {
  return context.lines.find((line) => String(line._id) === String(id));
}

function activeMatchFor(state, targetType, targetId) {
  for (const operation of state.matches.values()) {
    if (String(targetType === 'line' ? operation.statementLineId : operation.generalLedgerId) === String(targetId)) {
      return operation;
    }
  }
  return null;
}

function utcDayDifference(left, right) {
  const leftDate = new Date(left);
  const rightDate = new Date(right);
  const leftDay = Date.UTC(leftDate.getUTCFullYear(), leftDate.getUTCMonth(), leftDate.getUTCDate());
  const rightDay = Date.UTC(rightDate.getUTCFullYear(), rightDate.getUTCMonth(), rightDate.getUTCDate());
  return Math.abs(leftDay - rightDay) / 86400000;
}

function hasReferenceIdentity(line, entry, transaction) {
  return Boolean(
    (line.reference && (
      line.reference === entry.journalId ||
      line.reference === transaction?.referenceNumber ||
      line.reference === transaction?.transactionId
    )) ||
    (line.externalTransactionId && line.externalTransactionId === transaction?.transactionId) ||
    (line.checkNumber && line.checkNumber === transaction?.checkNumber),
  );
}

function buildMatchSuggestions(context) {
  return context.currentLines.map((line) => ({
    statementLineId: String(line._id),
    candidates: (activeMatchFor(context.state, 'line', line._id)
      ? []
      : [...context.ledgerRows.values()])
      .filter((entry) =>
        !activeMatchFor(context.state, 'gl', entry.id) &&
        line.signedAmountCents === entry.signedImpactCents &&
        utcDayDifference(line.transactionDate, entry.postingDate) <= 3,
      )
      .map((entry) => {
        const transaction = entry.transactionId
          ? context.transactionMap.get(entry.transactionId)
          : null;
        return {
          generalLedgerId: entry.id,
          journalId: entry.journalId,
          postingDate: entry.postingDate,
          referenceIdentityMatch: hasReferenceIdentity(line, entry, transaction),
        };
      }),
  }));
}

function assertMatch(context, state, input) {
  const line = lineById(context, input.statementLineId);
  const entry = context.ledgerRows.get(String(input.generalLedgerId));
  if (!line || !entry) throw new BankReconciliationError(404, 'Statement line or posted GL entry was not found.');
  if (line.bankAccountId.toString() !== context.account._id.toString() ||
    entry.accountCode !== context.account.accountCode) {
    throw new BankReconciliationError(409, 'Match must use the selected bank account.');
  }
  if (activeMatchFor(state, 'line', line._id) || activeMatchFor(state, 'gl', entry.id)) {
    throw new BankReconciliationError(409, 'Statement lines and GL entries can only be matched once per run.');
  }
  if (line.signedAmountCents !== entry.signedImpactCents) {
    throw new BankReconciliationError(409, 'Statement and posted GL amounts must match exactly in signed cents.');
  }
  const withinTolerance = utcDayDifference(line.transactionDate, entry.postingDate) <= 3;
  if (!withinTolerance) {
    throw new BankReconciliationError(409, 'Statement and posted GL dates must be within three UTC calendar days.');
  }
  return { line, entry };
}

async function acquireOperationLease(models, runId) {
  const run = await models.BankReconciliationRun.findById(runId).lean();
  if (!run) throw new BankReconciliationError(404, 'Reconciliation run was not found.');
  const lease = await acquireCaseLease(models, run.caseId);
  if (String(lease.caseDoc.currentRunId) !== String(run._id)) {
    await releaseLease(models, lease);
    throw new BankReconciliationError(409, 'The reconciliation run is not the current revision.');
  }
  if (!['Draft', 'In Progress', 'Returned'].includes(run.status)) {
    await releaseLease(models, lease);
    throw new BankReconciliationError(409, 'Only a draft or returned run can be changed.');
  }
  try {
    await assertPeriodWritable(models, run.period);
  } catch (error) {
    await releaseLease(models, lease);
    throw error;
  }
  return { run, ...lease };
}

async function validateOperation(models, context, input) {
  const state = context.state;
  const type = String(input.type || '');
  if (!['Match', 'Unmatch', 'Classify', 'AcknowledgeDuplicate', 'ResolveOpeningDifference'].includes(type)) {
    throw new BankReconciliationError(400, 'Unsupported reconciliation operation.');
  }
  const details = {
    type,
    statementLineId: null,
    generalLedgerId: null,
    targetOperationId: '',
    classification: '',
    amountCents: null,
    evidenceReference: '',
    reason: '',
    duplicateReviewGroup: '',
  };

  if (type === 'Match') {
    const match = assertMatch(context, state, input);
    details.statementLineId = match.line._id;
    details.generalLedgerId = match.entry.id;
    details.reason = String(input.reason || '').trim();
  } else if (type === 'Unmatch') {
    const targetOperationId = requireText(input.targetOperationId, 'Target match operation ID', 128);
    const target = state.matches.get(targetOperationId);
    if (!target) throw new BankReconciliationError(404, 'Active match operation was not found.');
    details.targetOperationId = targetOperationId;
  } else if (type === 'AcknowledgeDuplicate') {
    const group = requireText(input.duplicateReviewGroup, 'Duplicate review group', 64);
    if (!context.lines.some((line) => line.duplicateReviewGroup === group)) {
      throw new BankReconciliationError(404, 'Duplicate review group was not found in this statement.');
    }
    details.duplicateReviewGroup = group;
    details.reason = requireText(input.reason, 'Duplicate acknowledgement reason');
  } else if (type === 'ResolveOpeningDifference') {
    const targetOperationId = requireText(input.targetOperationId, 'Opening difference operation ID', 128);
    const target = state.classifications.get(`origin:${targetOperationId}`);
    if (
      !target ||
      target.type !== 'Classify' ||
      !['OpeningDepositInTransit', 'OpeningOutstandingCheck'].includes(target.classification)
    ) {
      throw new BankReconciliationError(404, 'Active carried opening difference was not found.');
    }
    const lineId = requireText(input.statementLineId, 'Statement line ID', 128);
    const line = lineById(context, lineId);
    if (!line || String(line.bankAccountId) !== String(context.account._id)) {
      throw new BankReconciliationError(404, 'Statement line was not found for this bank account.');
    }
    if (activeMatchFor(state, 'line', lineId) || state.classifications.has(`line:${lineId}`)) {
      throw new BankReconciliationError(409, 'Statement line is already accounted for.');
    }
    const expectedAmount = target.classification === 'OpeningDepositInTransit'
      ? target.amountCents
      : -target.amountCents;
    if (line.signedAmountCents !== expectedAmount) {
      throw new BankReconciliationError(409, 'Statement line amount does not exactly resolve the opening difference.');
    }
    details.statementLineId = line._id;
    details.targetOperationId = targetOperationId;
    details.amountCents = target.amountCents;
    details.reason = requireText(input.reason, 'Opening difference resolution explanation');
    details.evidenceReference = requireText(input.evidenceReference, 'Resolution supporting reference', 240);
  } else {
    const classification = String(input.classification || '');
    const allowed = [
      'DepositsInTransit',
      'OutstandingCheck',
      'UnmatchedBankItem',
      'UnmatchedBookItem',
    ];
    if (!allowed.includes(classification)) throw new BankReconciliationError(400, 'Invalid unmatched-item classification.');
    const hasLine = Boolean(input.statementLineId);
    const hasEntry = Boolean(input.generalLedgerId);
    if (hasLine === hasEntry) throw new BankReconciliationError(400, 'Classify exactly one statement line or posted GL entry.');
    const targetId = String(hasLine ? input.statementLineId : input.generalLedgerId);
    const targetType = hasLine ? 'line' : 'gl';
    const line = hasLine ? lineById(context, targetId) : null;
    const entry = hasEntry ? context.ledgerRows.get(targetId) : null;
    if ((hasLine && !line) || (hasEntry && !entry)) throw new BankReconciliationError(404, 'Unmatched item was not found.');
    if (line && String(line.bankAccountId) !== String(context.account._id)) {
      throw new BankReconciliationError(409, 'Statement line belongs to a different bank account.');
    }
    if (
      (classification === 'UnmatchedBankItem' && !hasLine) ||
      (classification === 'UnmatchedBookItem' && !hasEntry) ||
      ((classification === 'DepositsInTransit' || classification === 'OutstandingCheck') && !hasEntry)
    ) {
      throw new BankReconciliationError(400, 'Classification does not apply to the selected item type.');
    }
    if (activeMatchFor(state, targetType, targetId)) {
      throw new BankReconciliationError(409, 'A matched item cannot also be classified.');
    }
    const reason = requireText(input.reason, 'Classification reason');
    const evidenceReference = requireText(input.evidenceReference, 'Supporting reference', 240);
    let amountCents = null;
    if (entry && classification === 'DepositsInTransit') {
      if (entry.signedImpactCents <= 0) throw new BankReconciliationError(409, 'Deposits in transit must have positive bank-account GL impact.');
      amountCents = entry.signedImpactCents;
    } else if (entry && classification === 'OutstandingCheck') {
      if (entry.signedImpactCents >= 0) throw new BankReconciliationError(409, 'Outstanding checks must have negative bank-account GL impact.');
      amountCents = Math.abs(entry.signedImpactCents);
    } else if (entry) {
      amountCents = entry.signedImpactCents;
    } else if (line) {
      amountCents = line.signedAmountCents;
    }
    details.statementLineId = line?._id || null;
    details.generalLedgerId = entry?.id || null;
    details.classification = classification;
    details.amountCents = amountCents;
    details.reason = reason;
    details.evidenceReference = evidenceReference;
  }
  return details;
}

async function commitOperation(models, { lease, operation, runId }) {
  const sequence = operation.sequence;
  const caseFilter = {
    _id: lease.caseDoc._id,
    currentRunId: runId,
    committedSequence: sequence - 1,
    leaseOwner: lease.owner,
    leaseVersion: lease.version,
    leaseExpiresAt: { $gt: models.now() },
  };
  const commitTime = models.now();
  const transactionsSupported = await transactionSupport(models);
  await withOptionalTransaction(models, async (session) => {
    const updatedCase = await models.BankReconciliationCase.findOneAndUpdate(
      caseFilter,
      {
        $set: {
          committedSequence: sequence,
          leaseOwner: '',
          leaseExpiresAt: null,
        },
      },
      { new: true, ...(session ? { session } : {}) },
    );
    if (!updatedCase) throw new BankReconciliationError(409, 'Operation lost its lease before commit.');
    if (session) {
      await models.BankReconciliationOperation.updateOne(
        { _id: operation._id, status: 'Pending' },
        { $set: { status: 'Committed', committedAt: commitTime } },
        { session },
      );
    }
  });
  if (transactionsSupported) {
    return models.BankReconciliationOperation.findById(operation._id).lean();
  }
  await models.BankReconciliationOperation.updateOne(
    { _id: operation._id, status: 'Pending' },
    { $set: { status: 'Committed', committedAt: commitTime } },
  );
  return models.BankReconciliationOperation.findById(operation._id).lean();
}

async function applyOperation(input, dependencies = {}) {
  const models = getModels(dependencies);
  requireBaseCurrency();
  requireRole(input.actor, ['bookkeepingOfficer']);
  requireObjectId(input.runId, 'Reconciliation run ID');
  const key = requireIdempotencyKey(input.idempotencyKey);
  const lease = await acquireOperationLease(models, input.runId);
  try {
    const prior = await models.BankReconciliationOperation.findOne({
      runId: lease.run._id,
      idempotencyKey: key,
    }).lean();
    if (prior) {
      if (prior.sequence <= lease.caseDoc.committedSequence && prior.status !== 'Aborted') {
        await releaseLease(models, lease);
        return prior;
      }
      throw new BankReconciliationError(409, 'An operation with this idempotency key is still pending recovery.');
    }
    const context = await getContext(models, lease.run._id);
    const details = await validateOperation(models, context, input);
    const sequence = lease.caseDoc.committedSequence + 1;
    const operationId = randomUUID();
    const operation = await models.BankReconciliationOperation.create({
      operationId,
      caseId: lease.caseDoc._id,
      runId: lease.run._id,
      sequence,
      idempotencyKey: key,
      ...details,
      actorId: input.actor.sub,
      actorRole: input.actor.role,
      actorName: input.actor.userId || input.actor.name || String(input.actor.sub),
      leaseVersion: lease.version,
      status: 'Pending',
    });
    let committed;
    try {
      committed = await commitOperation(models, { lease, operation, runId: lease.run._id });
    } catch (error) {
      const currentCase = await models.BankReconciliationCase.findById(lease.caseDoc._id).lean();
      if ((currentCase?.committedSequence || 0) < sequence) {
        await models.BankReconciliationOperation.updateOne(
          { _id: operation._id, status: 'Pending' },
          { $set: { status: 'Aborted' } },
        );
        await releaseLease(models, lease);
        throw error;
      }
      committed = await models.BankReconciliationOperation.findById(operation._id).lean();
    }
    await writeAuditProjection(models, {
      eventId: committed.operationId,
      actorId: committed.actorId,
      actorName: committed.actorName,
      actorRole: committed.actorRole,
      action: `M10 ${committed.type} operation`,
      relatedRecordId: committed.runId.toString(),
      reason: committed.reason,
      newValue: {
        sequence: committed.sequence,
        statementLineId: committed.statementLineId ? String(committed.statementLineId) : null,
        generalLedgerId: committed.generalLedgerId ? String(committed.generalLedgerId) : null,
        classification: committed.classification,
      },
    });
    await models.BankReconciliationOperation.updateOne(
      { _id: committed._id, status: 'Committed', auditProjectedAt: null },
      { $set: { auditProjectedAt: models.now() } },
    );
    return models.BankReconciliationOperation.findById(committed._id).lean();
  } catch (error) {
    await releaseLease(models, lease);
    throw error;
  }
}

function calculateReconciliation(context) {
  const { currentLines, ledger, state } = context;
  const matchedLines = new Set();
  const matchedLedger = new Set();
  for (const match of state.matches.values()) {
    matchedLines.add(String(match.statementLineId));
    matchedLedger.add(String(match.generalLedgerId));
  }

  const classifiedLines = new Set();
  const classifiedLedger = new Set();
  for (const [key] of state.classifications) {
    if (key.startsWith('line:')) classifiedLines.add(key.slice(5));
    else if (key.startsWith('gl:')) classifiedLedger.add(key.slice(3));
  }
  for (const lineId of state.resolvedLines) classifiedLines.add(lineId);
  const unaccountedStatementLines = currentLines
    .filter((line) => !matchedLines.has(String(line._id)) && !classifiedLines.has(String(line._id)))
    .map((line) => String(line._id));
  const unaccountedBookEntries = ledger.periodEntries
    .filter((entry) => !matchedLedger.has(entry.id) && !classifiedLedger.has(entry.id))
    .map((entry) => entry.id);

  const duplicateGroups = [...new Set(currentLines.map((line) => line.duplicateReviewGroup).filter(Boolean))];
  const unacknowledgedDuplicateGroups = duplicateGroups
    .filter((group) => !state.duplicateAcknowledgements.has(group));

  let depositsInTransitCents = 0;
  let outstandingChecksCents = 0;
  const unresolvedItems = [];
  const addClassification = (item) => {
    if (
      item.classification === 'DepositsInTransit' ||
      item.classification === 'OpeningDepositInTransit'
    ) {
      depositsInTransitCents = safeSum(
        depositsInTransitCents,
        item.amountCents,
        'Deposits in transit total',
      );
    } else if (
      item.classification === 'OutstandingCheck' ||
      item.classification === 'OpeningOutstandingCheck'
    ) {
      outstandingChecksCents = safeSum(
        outstandingChecksCents,
        item.amountCents,
        'Outstanding checks total',
      );
    } else if (
      item.classification === 'UnmatchedBankItem' ||
      item.classification === 'UnmatchedBookItem'
    ) {
      unresolvedItems.push({
        operationId: item.operationId,
        classification: item.classification,
        amountCents: item.amountCents,
        evidenceReference: item.evidenceReference,
        reason: item.reason,
      });
    }
  };
  for (const item of state.classifications.values()) addClassification(item);
  for (const item of state.openingItems) addClassification(item);

  const adjustedBankBalanceCents = safeSum(
    context.statement.closingBalanceCents,
    depositsInTransitCents - outstandingChecksCents,
    'Adjusted bank balance',
  );
  const differenceCents = adjustedBankBalanceCents - ledger.bookBalanceCents;
  if (!Number.isSafeInteger(differenceCents)) {
    throw new BankReconciliationError(500, 'Reconciliation difference exceeds the safe integer-cent range.');
  }
  return {
    statementClosingBalanceCents: context.statement.closingBalanceCents,
    statementClosingBalance: formatCents(context.statement.closingBalanceCents),
    bookBalanceCents: ledger.bookBalanceCents,
    bookBalance: formatCents(ledger.bookBalanceCents),
    depositsInTransitCents,
    depositsInTransit: formatCents(depositsInTransitCents),
    outstandingChecksCents,
    outstandingChecks: formatCents(outstandingChecksCents),
    adjustedBankBalanceCents,
    adjustedBankBalance: formatCents(adjustedBankBalanceCents),
    differenceCents,
    difference: formatCents(differenceCents),
    unaccountedStatementLines,
    unaccountedBookEntries,
    unacknowledgedDuplicateGroups,
    unresolvedItems,
    isComplete: unaccountedStatementLines.length === 0 &&
      unaccountedBookEntries.length === 0 &&
      unacknowledgedDuplicateGroups.length === 0,
    isBalanced: differenceCents === 0 && unresolvedItems.length === 0,
  };
}

function finalDigest(context, totals) {
  const matches = [...context.state.matches.values()]
    .map((item) => ({
      line: String(item.statementLineId),
      gl: String(item.generalLedgerId),
      sequence: item.sequence,
    }))
    .sort((left, right) => left.sequence - right.sequence);
  const classifications = [
    ...context.state.classifications.values(),
    ...context.state.openingItems,
  ].map((item) => ({
    operationId: item.operationId,
    type: item.type,
    classification: item.classification,
    line: item.statementLineId ? String(item.statementLineId) : '',
    gl: item.generalLedgerId ? String(item.generalLedgerId) : '',
    amountCents: item.amountCents,
    evidenceReference: item.evidenceReference,
  }));
  const resolutions = context.operations
    .filter((item) => item.type === 'ResolveOpeningDifference')
    .map((item) => ({
      operationId: item.operationId,
      targetOperationId: item.targetOperationId,
      line: String(item.statementLineId),
      amountCents: item.amountCents,
      evidenceReference: item.evidenceReference,
      reason: item.reason,
      sequence: item.sequence,
    }))
    .sort((left, right) => left.sequence - right.sequence);
  const glSnapshot = [...context.ledgerRows.values()]
    .filter((entry) => entry.postingDate < context.ledger.periodEndExclusive)
    .map((entry) => ({
      id: entry.id,
      debitCents: entry.debitCents,
      creditCents: entry.creditCents,
      postingDate: new Date(entry.postingDate).toISOString(),
    }))
    .sort((left, right) => left.id.localeCompare(right.id));
  return hash(JSON.stringify({
    runId: String(context.run._id),
    revision: context.run.revision,
    statementFingerprint: context.statement.canonicalFingerprint,
    openingBookBalanceCents: context.ledger.openingBookBalanceCents,
    glSnapshot,
    finalSequence: context.caseDoc.committedSequence,
    matches,
    classifications,
    resolutions,
    totals: {
      bookBalanceCents: totals.bookBalanceCents,
      adjustedBankBalanceCents: totals.adjustedBankBalanceCents,
      differenceCents: totals.differenceCents,
    },
  }));
}

async function getReconciliation(runId, dependencies = {}) {
  const models = getModels(dependencies);
  requireBaseCurrency();
  const context = await getContext(models, runId);
  const calculatedTotals = calculateReconciliation(context);
  const isFrozen = ['Finalized', 'Finalized with Discrepancy', 'Rejected'].includes(context.run.status);
  const totals = isFrozen
    ? {
      ...calculatedTotals,
      bookBalanceCents: context.run.bookBalanceCents,
      bookBalance: formatCents(context.run.bookBalanceCents),
      depositsInTransitCents: context.run.depositsInTransitCents,
      depositsInTransit: formatCents(context.run.depositsInTransitCents),
      outstandingChecksCents: context.run.outstandingChecksCents,
      outstandingChecks: formatCents(context.run.outstandingChecksCents),
      adjustedBankBalanceCents: context.run.adjustedBankBalanceCents,
      adjustedBankBalance: formatCents(context.run.adjustedBankBalanceCents),
      differenceCents: context.run.differenceCents,
      difference: formatCents(context.run.differenceCents),
      isComplete: true,
      isBalanced: context.run.differenceCents === 0 &&
        calculatedTotals.unresolvedItems.length === 0,
    }
    : calculatedTotals;
  const usedGlIds = new Set(
    context.operations.map((operation) => operation.generalLedgerId && String(operation.generalLedgerId)).filter(Boolean),
  );
  return {
    run: context.run,
    account: context.account,
    statement: {
      _id: context.statement._id,
      period: context.statement.period,
      revision: context.statement.revision,
      openingBalanceCents: context.statement.openingBalanceCents,
      closingBalanceCents: context.statement.closingBalanceCents,
      lineCount: context.statement.lineCount,
      fileName: context.statement.fileName,
      canonicalFingerprint: context.statement.canonicalFingerprint,
    },
    operations: context.operations,
    totals,
    statementLines: context.currentLines,
    postedBookEntries: isFrozen
      ? context.ledger.periodEntries.filter((entry) => usedGlIds.has(entry.id))
      : context.ledger.periodEntries,
    matchSuggestions: buildMatchSuggestions(context),
  };
}

async function submitReconciliation({ runId, actor }, dependencies = {}) {
  const models = getModels(dependencies);
  requireBaseCurrency();
  requireRole(actor, ['bookkeepingOfficer']);
  requireObjectId(runId, 'Reconciliation run ID');
  const run = await models.BankReconciliationRun.findById(runId).lean();
  if (!run) throw new BankReconciliationError(404, 'Reconciliation run was not found.');
  await assertPeriodWritable(models, run.period);
  if (String(run.preparerId) !== String(actor.sub)) {
    throw new BankReconciliationError(403, 'Only the assigned Bookkeeping Officer may submit this reconciliation.');
  }
  const lease = await acquireCaseLease(models, run.caseId);
  try {
    if (String(lease.caseDoc.currentRunId) !== String(run._id)) {
      throw new BankReconciliationError(409, 'Only the current revision can be submitted.');
    }
    const currentRun = await models.BankReconciliationRun.findById(run._id).lean();
    if (!['Draft', 'In Progress', 'Returned'].includes(currentRun.status)) {
      throw new BankReconciliationError(409, 'Only a draft or returned reconciliation can be submitted.');
    }
    const context = await getContext(models, run._id);
    const totals = calculateReconciliation(context);
    if (!totals.isComplete) {
      throw new BankReconciliationError(
        409,
        'Every statement line and posted book entry must be matched or classified, and duplicate rows acknowledged.',
        {
          unaccountedStatementLines: totals.unaccountedStatementLines,
          unaccountedBookEntries: totals.unaccountedBookEntries,
          unacknowledgedDuplicateGroups: totals.unacknowledgedDuplicateGroups,
        },
      );
    }
    const finalSequence = lease.caseDoc.committedSequence;
    const started = await models.BankReconciliationRun.updateOne(
      { _id: run._id, status: currentRun.status },
      { $set: { status: 'Submitting' } },
    );
    if (started.modifiedCount !== 1) {
      throw new BankReconciliationError(409, 'Reconciliation state changed before submission.');
    }
    const event = makeAuditEvent(actor, 'Submitted M10 reconciliation', run._id, '', {
      finalSequence,
      differenceCents: totals.differenceCents,
    });
    const submitted = await models.BankReconciliationRun.updateOne(
      { _id: run._id, status: 'Submitting' },
      {
        $set: {
          status: 'Submitted',
          submittedBy: actor.sub,
          submittedAt: models.now(),
          finalSequence,
          bookBalanceCents: totals.bookBalanceCents,
          depositsInTransitCents: totals.depositsInTransitCents,
          outstandingChecksCents: totals.outstandingChecksCents,
          adjustedBankBalanceCents: totals.adjustedBankBalanceCents,
          differenceCents: totals.differenceCents,
          duplicateAcknowledgements: Object.fromEntries(
            [...context.state.duplicateAcknowledgements].map((group) => [group, true]),
          ),
          lifecycleEvents: [
            ...currentRun.lifecycleEvents,
            eventFor(actor, 'Submitted reconciliation'),
          ],
          auditOutbox: [...currentRun.auditOutbox, event],
        },
      },
    );
    if (submitted.modifiedCount !== 1) {
      await models.BankReconciliationRun.updateOne(
        { _id: run._id, status: 'Submitting' },
        { $set: { status: 'Draft' } },
      );
      throw new BankReconciliationError(409, 'Submission did not commit; the run remains editable.');
    }
    await writeAuditProjection(models, event);
    await models.BankReconciliationRun.updateOne(
      { _id: run._id },
      { $pull: { auditOutbox: { eventId: event.eventId } } },
    );
    return getReconciliation(run._id, dependencies);
  } catch (error) {
    await models.BankReconciliationRun.updateOne(
      { _id: run._id, status: 'Submitting' },
      { $set: { status: 'Draft', submittedBy: null, submittedAt: null, finalSequence: null } },
    );
    throw error;
  } finally {
    await releaseLease(models, lease);
  }
}

async function reviewReconciliation({ runId, action, reason, actor }, dependencies = {}) {
  const models = getModels(dependencies);
  requireBaseCurrency();
  requireRole(actor, ['accountingOfficer']);
  requireObjectId(runId, 'Reconciliation run ID');
  if (!['approve', 'return', 'reject'].includes(action)) {
    throw new BankReconciliationError(400, 'Review action must be approve, return, or reject.');
  }
  const run = await models.BankReconciliationRun.findById(runId).lean();
  if (!run) throw new BankReconciliationError(404, 'Reconciliation run was not found.');
  await assertPeriodWritable(models, run.period);
  if (String(run.preparerId) === String(actor.sub)) {
    throw new BankReconciliationError(403, 'The preparer cannot review or approve their own reconciliation.');
  }
  const explanation = action === 'approve' && !String(reason || '').trim()
    ? ''
    : requireText(reason, `${action} reason`);
  const lease = await acquireCaseLease(models, run.caseId);
  try {
    if (String(lease.caseDoc.currentRunId) !== String(run._id)) {
      throw new BankReconciliationError(409, 'Only the current revision can be reviewed.');
    }
    const currentRun = await models.BankReconciliationRun.findById(run._id).lean();
    if (currentRun.status !== 'Submitted') {
      throw new BankReconciliationError(409, 'Only a submitted reconciliation can be reviewed.');
    }
    if (action !== 'approve') {
      const targetStatus = action === 'return' ? 'Returned' : 'Rejected';
      const actionLabel = action === 'return' ? 'Returned' : 'Rejected';
      const event = makeAuditEvent(actor, `${actionLabel} M10 reconciliation`, run._id, explanation);
      const result = await models.BankReconciliationRun.updateOne(
        { _id: run._id, status: 'Submitted' },
        {
          $set: { status: targetStatus },
          $push: {
            lifecycleEvents: eventFor(actor, `${actionLabel} reconciliation`, explanation),
            auditOutbox: event,
          },
        },
      );
      if (result.modifiedCount !== 1) {
        throw new BankReconciliationError(409, 'Reconciliation state changed during review.');
      }
      await writeAuditProjection(models, event);
      await models.BankReconciliationRun.updateOne(
        { _id: run._id },
        { $pull: { auditOutbox: { eventId: event.eventId } } },
      );
      return getReconciliation(run._id, dependencies);
    }

    const started = await models.BankReconciliationRun.updateOne(
      { _id: run._id, status: 'Submitted' },
      { $set: { status: 'Finalizing' } },
    );
    if (started.modifiedCount !== 1) {
      throw new BankReconciliationError(409, 'Reconciliation state changed before approval.');
    }
    const context = await getContext(models, run._id);
    const totals = calculateReconciliation(context);
    if (!totals.isComplete) {
      await models.BankReconciliationRun.updateOne(
        { _id: run._id, status: 'Finalizing' },
        { $set: { status: 'Submitted' } },
      );
      throw new BankReconciliationError(409, 'Submitted reconciliation no longer passes completeness validation.');
    }
    const discrepancy = !totals.isBalanced;
    if (discrepancy && !explanation) {
      await models.BankReconciliationRun.updateOne(
        { _id: run._id, status: 'Finalizing' },
        { $set: { status: 'Submitted' } },
      );
      throw new BankReconciliationError(
        400,
        'An explicit discrepancy reason is required to approve a non-zero or unresolved reconciliation.',
      );
    }
    const event = makeAuditEvent(actor, 'Approved M10 reconciliation', run._id, explanation, {
      outcome: discrepancy ? 'Finalized with Discrepancy' : 'Finalized',
      differenceCents: totals.differenceCents,
    });
    const result = await models.BankReconciliationRun.updateOne(
      { _id: run._id, status: 'Finalizing', finalSequence: context.caseDoc.committedSequence },
      {
        $set: {
          status: discrepancy ? 'Finalized with Discrepancy' : 'Finalized',
          approvedBy: actor.sub,
          approvedAt: models.now(),
          discrepancyReason: discrepancy ? explanation : '',
          finalDigest: finalDigest(context, totals),
          bookBalanceCents: totals.bookBalanceCents,
          depositsInTransitCents: totals.depositsInTransitCents,
          outstandingChecksCents: totals.outstandingChecksCents,
          adjustedBankBalanceCents: totals.adjustedBankBalanceCents,
          differenceCents: totals.differenceCents,
          lifecycleEvents: [
            ...currentRun.lifecycleEvents,
            eventFor(actor, 'Approved reconciliation', explanation),
          ],
          auditOutbox: [...currentRun.auditOutbox, event],
        },
      },
    );
    if (result.modifiedCount !== 1) {
      await models.BankReconciliationRun.updateOne(
        { _id: run._id, status: 'Finalizing' },
        { $set: { status: 'Submitted' } },
      );
      throw new BankReconciliationError(409, 'Approval lost its finalization reservation.');
    }
    await writeAuditProjection(models, event);
    await models.BankReconciliationRun.updateOne(
      { _id: run._id },
      { $pull: { auditOutbox: { eventId: event.eventId } } },
    );
    return getReconciliation(run._id, dependencies);
  } catch (error) {
    await models.BankReconciliationRun.updateOne(
      { _id: run._id, status: 'Finalizing' },
      { $set: { status: 'Submitted' } },
    );
    throw error;
  } finally {
    await releaseLease(models, lease);
  }
}

async function listReconciliations({ bankAccountId, period }, dependencies = {}) {
  const models = getModels(dependencies);
  requireBaseCurrency();
  const filter = {};
  if (bankAccountId) {
    filter.bankAccountId = requireObjectId(bankAccountId, 'Bank account ID');
  }
  if (period) filter.period = requirePeriod(period);
  return models.BankReconciliationRun.find(filter)
    .sort({ bankAccountId: 1, period: -1, revision: -1 })
    .lean();
}

async function recoverExpiredReconciliations(dependencies = {}) {
  const models = getModels(dependencies);
  const now = models.now();
  const staleCases = await models.BankReconciliationCase.find({
    leaseOwner: { $ne: '' },
    leaseExpiresAt: { $lte: now },
  }).select('_id currentRunId committedSequence leaseVersion').lean();
  const results = [];

  for (const staleCase of staleCases) {
    const owner = randomUUID();
    const claimed = await models.BankReconciliationCase.findOneAndUpdate(
      {
        _id: staleCase._id,
        leaseVersion: staleCase.leaseVersion,
        leaseExpiresAt: { $lte: now },
      },
      {
        $set: { leaseOwner: owner, leaseExpiresAt: new Date(now.getTime() + LEASE_MS) },
        $inc: { leaseVersion: 1 },
      },
      { new: true },
    );
    if (!claimed) continue;

    const operations = await models.BankReconciliationOperation.find({
      caseId: claimed._id,
      status: 'Pending',
    }).lean();
    for (const operation of operations) {
      if (operation.sequence <= claimed.committedSequence) {
        await models.BankReconciliationOperation.updateOne(
          { _id: operation._id, status: 'Pending' },
          { $set: { status: 'Committed' } },
        );
      } else {
        await models.BankReconciliationOperation.updateOne(
          { _id: operation._id, status: 'Pending', sequence: { $gt: claimed.committedSequence } },
          { $set: { status: 'Aborted' } },
        );
      }
    }
    if (claimed.currentRunId) {
      await models.BankReconciliationRun.updateOne(
        { _id: claimed.currentRunId, status: 'Submitting' },
        { $set: { status: 'Draft', submittedBy: null, submittedAt: null, finalSequence: null } },
      );
      await models.BankReconciliationRun.updateOne(
        { _id: claimed.currentRunId, status: 'Finalizing' },
        { $set: { status: 'Submitted' } },
      );
    }
    await models.BankReconciliationCase.updateOne(
      { _id: claimed._id, leaseOwner: owner, leaseVersion: claimed.leaseVersion },
      { $set: { leaseOwner: '', leaseExpiresAt: null } },
    );
    results.push({ caseId: String(claimed._id), outcome: 'recovered-expired-operation' });
  }

  const pendingOperations = await models.BankReconciliationOperation.find({ status: 'Pending' }).lean();
  for (const operation of pendingOperations) {
    const parentCase = await models.BankReconciliationCase.findById(operation.caseId).lean();
    if (!parentCase) continue;
    if (operation.sequence <= parentCase.committedSequence) {
      await models.BankReconciliationOperation.updateOne(
        { _id: operation._id, status: 'Pending' },
        { $set: { status: 'Committed' } },
      );
    } else if (
      !parentCase.leaseOwner ||
      !parentCase.leaseExpiresAt ||
      parentCase.leaseExpiresAt <= now
    ) {
      await models.BankReconciliationOperation.updateOne(
        { _id: operation._id, status: 'Pending', sequence: { $gt: parentCase.committedSequence } },
        { $set: { status: 'Aborted' } },
      );
    }
  }

  const initializingRuns = await models.BankReconciliationRun.find({ status: 'Initializing' }).lean();
  for (const run of initializingRuns) {
    const parentCase = await models.BankReconciliationCase.findById(run.caseId).lean();
    const leaseExpired = !parentCase?.leaseOwner ||
      !parentCase.leaseExpiresAt ||
      parentCase.leaseExpiresAt <= now;
    if (!leaseExpired) continue;
    const isCurrent = String(parentCase?.currentRunId || '') === String(run._id);
    if (isCurrent) {
      await models.BankReconciliationOperation.updateMany(
        { runId: run._id, status: 'Pending', sequence: { $lte: parentCase.committedSequence } },
        { $set: { status: 'Committed' } },
      );
      await models.BankReconciliationOperation.updateMany(
        { runId: run._id, status: 'Pending', sequence: { $gt: parentCase.committedSequence } },
        { $set: { status: 'Aborted' } },
      );
      await models.BankReconciliationRun.updateOne(
        { _id: run._id, status: 'Initializing' },
        { $set: { status: 'Draft' } },
      );
      results.push({ runId: String(run._id), outcome: 'completed-visible-initialization' });
    } else {
      await models.BankReconciliationOperation.updateMany(
        { runId: run._id, status: 'Pending' },
        { $set: { status: 'Aborted' } },
      );
      await models.BankReconciliationRun.updateOne(
        { _id: run._id, status: 'Initializing' },
        { $set: { status: 'Finalization Failed' } },
      );
      results.push({ runId: String(run._id), outcome: 'marked-uncommitted-initialization-failed' });
    }
  }

  const interruptedRuns = await models.BankReconciliationRun.find({
    status: { $in: ['Submitting', 'Finalizing'] },
  }).lean();
  for (const run of interruptedRuns) {
    const parentCase = await models.BankReconciliationCase.findById(run.caseId).lean();
    const leaseExpired = !parentCase?.leaseOwner ||
      !parentCase.leaseExpiresAt ||
      parentCase.leaseExpiresAt <= now;
    if (!leaseExpired) continue;
    const recoveredStatus = run.status === 'Submitting' ? 'Draft' : 'Submitted';
    await models.BankReconciliationRun.updateOne(
      { _id: run._id, status: run.status },
      {
        $set: {
          status: recoveredStatus,
          ...(run.status === 'Submitting'
            ? { submittedBy: null, submittedAt: null, finalSequence: null }
            : {}),
        },
      },
    );
    results.push({ runId: String(run._id), outcome: `restored-${recoveredStatus.toLowerCase()}` });
  }

  const outboxCollections = [
    { model: models.BankReconciliationRun, filter: { 'auditOutbox.0': { $exists: true } } },
    { model: models.BankStatement, filter: { status: 'Accepted', 'auditOutbox.0': { $exists: true } } },
    { model: models.BankAccount, filter: { 'auditOutbox.0': { $exists: true } } },
  ];
  for (const { model, filter } of outboxCollections) {
    const documents = await model.find(filter).lean();
    for (const document of documents) {
      for (const event of document.auditOutbox || []) {
        await writeAuditProjection(models, event);
        await model.updateOne(
          { _id: document._id },
          { $pull: { auditOutbox: { eventId: event.eventId } } },
        );
      }
    }
  }
  const pendingAudits = await models.BankReconciliationOperation.find({
    status: 'Committed',
    auditProjectedAt: null,
  }).lean();
  for (const operation of pendingAudits) {
    await writeAuditProjection(models, {
      eventId: operation.operationId,
      actorId: operation.actorId,
      actorName: operation.actorName,
      actorRole: operation.actorRole,
      action: `M10 ${operation.type} operation`,
      relatedRecordId: String(operation.runId),
      reason: operation.reason,
      newValue: {
        sequence: operation.sequence,
        statementLineId: operation.statementLineId ? String(operation.statementLineId) : null,
        generalLedgerId: operation.generalLedgerId ? String(operation.generalLedgerId) : null,
        classification: operation.classification,
      },
    });
    await models.BankReconciliationOperation.updateOne(
      { _id: operation._id, status: 'Committed', auditProjectedAt: null },
      { $set: { auditProjectedAt: models.now() } },
    );
  }
  return results;
}

module.exports = {
  createBankAccount,
  updateBankAccount,
  listBankAccounts,
  createReconciliation,
  reopenReconciliation,
  applyOperation,
  getReconciliation,
  listReconciliations,
  submitReconciliation,
  reviewReconciliation,
  recoverExpiredReconciliations,
};

