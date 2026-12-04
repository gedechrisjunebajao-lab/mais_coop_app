const test = require('node:test');
const assert = require('node:assert/strict');
const mongoose = require('mongoose');

const sourceModels = [
  require('../src/modules/bankReconciliation/BankAccount'),
  require('../src/modules/bankReconciliation/BankStatementPeriod'),
  require('../src/modules/bankReconciliation/BankStatement'),
  require('../src/modules/bankReconciliation/BankStatementLine'),
  require('../src/modules/bankReconciliation/BankReconciliationCase'),
  require('../src/modules/bankReconciliation/BankReconciliationRun'),
  require('../src/modules/bankReconciliation/BankReconciliationOperation'),
  require('../src/modules/accounting/ChartOfAccount'),
  require('../src/modules/accounting/AccountingPeriod'),
  require('../src/modules/accounting/GeneralLedger'),
  require('../src/modules/payments/Transaction'),
  require('../src/modules/audit/AuditLog'),
];
const { transactionSupport } = require('../src/modules/bankReconciliation/common');
const { importStatement, recoverExpiredImports } = require('../src/modules/bankReconciliation/bankStatementService');
const {
  applyOperation,
  createBankAccount,
  createReconciliation,
  recoverExpiredReconciliations,
  submitReconciliation,
  reviewReconciliation,
} = require('../src/modules/bankReconciliation/bankReconciliationService');
const { parseStatementCsv } = require('../src/modules/bankReconciliation/bankReconciliationValidation');
const { getBankAccountLedgerSnapshot } = require('../src/modules/accounting/accountingService');
const { toCentsStrict } = require('../src/modules/cooperative/loanComputationService');

const TEST_MONGO_URI = process.env.M10_TEST_MONGO_URI;

function isolatedMongoUri(baseUri, databaseName) {
  const parsed = new URL(baseUri);
  parsed.pathname = `/${databaseName}`;
  return parsed.toString();
}

function makeStandaloneDependencies(connection) {
  const dependencies = { mongoose: connection };
  for (const source of sourceModels) {
    dependencies[source.modelName] = connection.model(
      source.modelName,
      source.schema,
      source.collection.name,
    );
  }
  dependencies.getBankAccountLedgerSnapshot = (options) => getBankAccountLedgerSnapshot(options, {
    mongoose: connection,
    ChartOfAccount: dependencies.ChartOfAccount,
    GeneralLedger: dependencies.GeneralLedger,
  });
  return dependencies;
}

test('M10 import and operation commit markers recover on standalone MongoDB', {
  skip: !TEST_MONGO_URI,
}, async () => {
  const previousCurrency = process.env.COOPERATIVE_BASE_CURRENCY;
  process.env.COOPERATIVE_BASE_CURRENCY = 'PHP';
  const databaseName = `m10_it_${process.pid}_${Date.now()}`;
  const connection = mongoose.createConnection(
    isolatedMongoUri(TEST_MONGO_URI, databaseName),
    { serverSelectionTimeoutMS: 5000 },
  );
  try {
    await connection.asPromise();
    const dependencies = makeStandaloneDependencies(connection);
    await Promise.all(Object.values(dependencies)
      .filter((model) => model && typeof model.init === 'function')
      .map((model) => model.init()));
    assert.equal(await transactionSupport(dependencies), false, 'test database must be standalone');

    const actorId = new mongoose.Types.ObjectId();
    const accountingActorId = new mongoose.Types.ObjectId();
    const accountingActor = {
      sub: accountingActorId.toString(),
      userId: 'AO-M10-TEST',
      role: 'accountingOfficer',
    };
    const bookkeepingActor = {
      sub: actorId.toString(),
      userId: 'BK-M10-TEST',
      role: 'bookkeepingOfficer',
    };
    await dependencies.ChartOfAccount.create({
      accountCode: '1010',
      accountName: 'Operating Bank',
      accountType: 'Asset',
      normalBalance: 'Debit',
      isActive: true,
    });
    const bankAccount = await createBankAccount({
      displayName: 'Operating Bank',
      institution: 'Test Bank',
      maskedAccountNumber: '****1234',
      currency: 'PHP',
      accountCode: '1010',
    }, accountingActor, dependencies);
    assert.ok(bankAccount._id);

    const csvBuffer = Buffer.from(
      'transaction_date,description,debit,credit,reference,check_number,external_transaction_id\n' +
      '2025-01-15,Deposit,,10.00,REF-10,,EXT-10\n',
      'utf8',
    );
    const imported = await importStatement({
      bankAccountId: String(bankAccount._id),
      period: '2025-01',
      openingBalance: '0.00',
      closingBalance: '10.00',
      fileName: 'jan.csv',
      idempotencyKey: 'import-test-0001',
      csvBuffer,
      actor: bookkeepingActor,
    }, dependencies);
    assert.equal(imported.statement.status, 'Accepted');

    const run = await createReconciliation({
      bankAccountId: String(bankAccount._id),
      period: '2025-01',
      actor: bookkeepingActor,
    }, dependencies);
    assert.equal(run.status, 'Draft');
    const line = await dependencies.BankStatementLine.findOne({
      statementId: imported.statement._id,
    }).lean();
    const operation = await applyOperation({
      runId: String(run._id),
      idempotencyKey: 'classify-test-0001',
      type: 'Classify',
      statementLineId: String(line._id),
      classification: 'UnmatchedBankItem',
      evidenceReference: 'BANK-REF-10',
      reason: 'Unmatched statement item for standalone commit test.',
      actor: bookkeepingActor,
    }, dependencies);
    const reconciliationCase = await dependencies.BankReconciliationCase.findById(run.caseId).lean();
    assert.equal(reconciliationCase.committedSequence, 1);
    assert.equal(operation.status, 'Committed');
    assert.ok(operation.auditProjectedAt);

    await dependencies.ChartOfAccount.create({
      accountCode: '1020',
      accountName: 'Secondary Bank',
      accountType: 'Asset',
      normalBalance: 'Debit',
      isActive: true,
    });
    const secondaryAccount = await createBankAccount({
      displayName: 'Secondary Bank',
      institution: 'Test Bank',
      maskedAccountNumber: '****5678',
      currency: 'PHP',
      accountCode: '1020',
    }, accountingActor, dependencies);
    await dependencies.GeneralLedger.create({
      journalEntryId: new mongoose.Types.ObjectId(),
      journalId: 'JE-M10-OPENING-TEST',
      lineIndex: 1,
      lineKey: 'M10-OPENING-TEST-1',
      accountingPeriod: '2024-12',
      accountCode: '1020',
      accountName: 'Secondary Bank',
      accountType: 'Asset',
      normalBalance: 'Debit',
      debitAmount: mongoose.Types.Decimal128.fromString('10.00'),
      creditAmount: mongoose.Types.Decimal128.fromString('0.00'),
      journalDate: new Date('2024-12-30T00:00:00.000Z'),
      postingDate: new Date('2024-12-30T00:00:00.000Z'),
      preparedBy: actorId,
      postedBy: actorId,
    });
    await dependencies.GeneralLedger.create([
      {
        journalEntryId: new mongoose.Types.ObjectId(),
        journalId: 'JE-M10-OPENING-TEST',
        lineIndex: 2,
        lineKey: 'M10-OPENING-TEST-2',
        accountingPeriod: '2025-01',
        accountCode: '1020',
        accountName: 'Secondary Bank',
        accountType: 'Asset',
        normalBalance: 'Debit',
        debitAmount: mongoose.Types.Decimal128.fromString('1.00'),
        creditAmount: mongoose.Types.Decimal128.fromString('0.00'),
        journalDate: new Date('2025-01-15T00:00:00.000Z'),
        postingDate: new Date('2025-01-15T00:00:00.000Z'),
        preparedBy: actorId,
        postedBy: actorId,
      },
      {
        journalEntryId: new mongoose.Types.ObjectId(),
        journalId: 'JE-M10-OPENING-TEST',
        lineIndex: 3,
        lineKey: 'M10-OPENING-TEST-3',
        accountingPeriod: '2025-01',
        accountCode: '1020',
        accountName: 'Secondary Bank',
        accountType: 'Asset',
        normalBalance: 'Debit',
        debitAmount: mongoose.Types.Decimal128.fromString('0.00'),
        creditAmount: mongoose.Types.Decimal128.fromString('1.00'),
        journalDate: new Date('2025-01-15T00:00:00.000Z'),
        postingDate: new Date('2025-01-15T00:00:00.000Z'),
        preparedBy: actorId,
        postedBy: actorId,
      },
    ]);
    const openingCsv = Buffer.from(
      'transaction_date,description,debit,credit,reference,check_number,external_transaction_id\n' +
      '2025-01-15,Debit offset,1.00,,,,\n' +
      '2025-01-15,Credit offset,,1.00,,,\n',
      'utf8',
    );
    const openingStatement = await importStatement({
      bankAccountId: String(secondaryAccount._id),
      period: '2025-01',
      openingBalance: '9.00',
      closingBalance: '9.00',
      fileName: 'opening-difference.csv',
      idempotencyKey: 'opening-import-0001',
      csvBuffer: openingCsv,
      actor: bookkeepingActor,
    }, dependencies);
    await assert.rejects(
      createReconciliation({
        bankAccountId: String(secondaryAccount._id),
        period: '2025-01',
        actor: bookkeepingActor,
      }, dependencies),
      /supported classification, reference, and explanation/,
    );
    const openingRun = await createReconciliation({
      bankAccountId: String(secondaryAccount._id),
      period: '2025-01',
      openingDifferenceClassification: 'OpeningDepositInTransit',
      openingDifferenceEvidence: 'BANK-OPENING-ITEM-1',
      openingDifferenceReason: 'Documented pre-history deposit in transit.',
      actor: bookkeepingActor,
    }, dependencies);
    assert.equal(openingRun.openingDifferenceCents, 100);
    assert.equal(openingRun.statementId.toString(), openingStatement.statement._id.toString());
    const januaryLines = await dependencies.BankStatementLine.find({
      statementId: openingStatement.statement._id,
    }).lean();
    const januaryEntries = await dependencies.GeneralLedger.find({
      accountCode: '1020',
      accountingPeriod: '2025-01',
    }).lean();
    for (const statementLine of januaryLines) {
      const signedAmountCents = statementLine.direction === 'Credit'
        ? statementLine.amountCents
        : -statementLine.amountCents;
      const entry = januaryEntries.find((row) =>
        toCentsStrict(row.debitAmount.toString()) -
          toCentsStrict(row.creditAmount.toString()) === signedAmountCents);
      assert.ok(entry, 'each opening-period statement line should have an exact posted GL match');
      await applyOperation({
        runId: String(openingRun._id),
        idempotencyKey: `opening-match-${String(statementLine._id)}`,
        type: 'Match',
        statementLineId: String(statementLine._id),
        generalLedgerId: String(entry._id),
        actor: bookkeepingActor,
      }, dependencies);
    }
    await submitReconciliation({ runId: String(openingRun._id), actor: bookkeepingActor }, dependencies);
    const finalizedOpeningRun = await reviewReconciliation({
      runId: String(openingRun._id),
      action: 'approve',
      reason: '',
      actor: accountingActor,
    }, dependencies);
    assert.equal(finalizedOpeningRun.run.status, 'Finalized');

    const februaryStatement = await importStatement({
      bankAccountId: String(secondaryAccount._id),
      period: '2025-02',
      openingBalance: '9.00',
      closingBalance: '10.00',
      fileName: 'february-clearing.csv',
      idempotencyKey: 'opening-clear-import-0001',
      csvBuffer: Buffer.from(
        'transaction_date,description,debit,credit,reference,check_number,external_transaction_id\n' +
        '2025-02-04,Opening deposit cleared,,1.00,BANK-OPENING-ITEM-1,,EXT-OPENING-1\n',
        'utf8',
      ),
      actor: bookkeepingActor,
    }, dependencies);
    const februaryRun = await createReconciliation({
      bankAccountId: String(secondaryAccount._id),
      period: '2025-02',
      actor: bookkeepingActor,
    }, dependencies);
    const carriedOpening = await dependencies.BankReconciliationOperation.findOne({
      runId: februaryRun._id,
      classification: 'OpeningDepositInTransit',
    }).lean();
    const februaryLine = await dependencies.BankStatementLine.findOne({
      statementId: februaryStatement.statement._id,
    }).lean();
    const resolution = await applyOperation({
      runId: String(februaryRun._id),
      idempotencyKey: 'resolve-opening-difference-0001',
      type: 'ResolveOpeningDifference',
      targetOperationId: carriedOpening.originOperationId,
      statementLineId: String(februaryLine._id),
      evidenceReference: 'BANK-OPENING-ITEM-1',
      reason: 'The previously documented deposit cleared on this statement.',
      actor: bookkeepingActor,
    }, dependencies);
    assert.equal(resolution.type, 'ResolveOpeningDifference');
    const resolvedRun = await require('../src/modules/bankReconciliation/bankReconciliationService')
      .getReconciliation(String(februaryRun._id), dependencies);
    assert.equal(resolvedRun.totals.depositsInTransitCents, 0);
    assert.deepEqual(resolvedRun.totals.unaccountedStatementLines, []);
    await submitReconciliation({ runId: String(februaryRun._id), actor: bookkeepingActor }, dependencies);
    const finalizedFebruaryRun = await reviewReconciliation({
      runId: String(februaryRun._id),
      action: 'approve',
      reason: '',
      actor: accountingActor,
    }, dependencies);
    assert.equal(finalizedFebruaryRun.run.status, 'Finalized');
    assert.ok(finalizedFebruaryRun.run.finalDigest);
    assert.ok(finalizedFebruaryRun.operations.some((item) =>
      item.type === 'ResolveOpeningDifference' &&
      item.targetOperationId === carriedOpening.originOperationId));

    const expiredAt = new Date(Date.now() - 60000);
    const stagedCsv = Buffer.from(
      'transaction_date,description,debit,credit,reference,check_number,external_transaction_id\n' +
      '2025-02-02,First,,3.00,REF-A,,EXT-A\n' +
      '2025-02-02,Second,,2.00,REF-B,,EXT-B\n',
      'utf8',
    );
    const parsed = parseStatementCsv(stagedCsv, {
      period: '2025-02',
      openingBalance: '0.00',
      closingBalance: '5.00',
    });
    const failedStatementId = new mongoose.Types.ObjectId();
    const failedSlot = await dependencies.BankStatementPeriod.create({
      bankAccountId: bankAccount._id,
      period: '2025-02',
      pendingImportId: failedStatementId,
      leaseOwner: 'expired-import-worker',
      leaseExpiresAt: expiredAt,
      leaseVersion: 1,
    });
    await dependencies.BankStatement.create({
      _id: failedStatementId,
      bankAccountId: bankAccount._id,
      period: '2025-02',
      revision: 1,
      status: 'Staging',
      fileName: 'incomplete.csv',
      idempotencyKey: 'incomplete-test-01',
      importLeaseVersion: 1,
      fileSha256: parsed.fileSha256,
      canonicalFingerprint: parsed.canonicalFingerprint,
      lineCount: parsed.lineCount,
      openingBalanceCents: parsed.openingBalanceCents,
      closingBalanceCents: parsed.closingBalanceCents,
      totalDebitsCents: parsed.totalDebitsCents,
      totalCreditsCents: parsed.totalCreditsCents,
      uploadedBy: actorId,
      createdAt: expiredAt,
      updatedAt: expiredAt,
    });
    await dependencies.BankStatementLine.create({
      ...parsed.lines[0],
      bankAccountId: bankAccount._id,
      statementId: failedStatementId,
      importLeaseVersion: 1,
      createdAt: expiredAt,
      updatedAt: expiredAt,
    });

    const recoveryTime = new Date(Date.now() + 60000);
    const recoveryDependencies = { ...dependencies, now: () => recoveryTime };
    const importRecovery = await recoverExpiredImports(recoveryDependencies);
    assert.equal(importRecovery.some((entry) => entry.outcome === 'failed-incomplete-import'), true);
    const failedStatement = await dependencies.BankStatement.findById(failedStatementId).lean();
    const failedPeriod = await dependencies.BankStatementPeriod.findById(failedSlot._id).lean();
    assert.equal(failedStatement.status, 'Failed');
    assert.equal(failedPeriod.currentStatementId, null);
    assert.equal(await dependencies.BankStatementLine.countDocuments({ statementId: failedStatementId }), 0);

    const committedOperationId = 'M10-RECOVERED-OPERATION-0001';
    await dependencies.BankReconciliationOperation.create({
      operationId: committedOperationId,
      caseId: reconciliationCase._id,
      runId: run._id,
      sequence: 2,
      idempotencyKey: 'recovery-test-0001',
      type: 'AcknowledgeDuplicate',
      duplicateReviewGroup: 'a'.repeat(64),
      reason: 'Simulated crash after durable sequence marker.',
      actorId,
      actorRole: 'bookkeepingOfficer',
      actorName: 'BK-M10-TEST',
      leaseVersion: reconciliationCase.leaseVersion,
      status: 'Pending',
      createdAt: expiredAt,
      updatedAt: expiredAt,
    });
    await dependencies.BankReconciliationCase.updateOne(
      { _id: reconciliationCase._id },
      { $set: { committedSequence: 2 } },
    );
    await dependencies.BankReconciliationCase.updateOne(
      { _id: reconciliationCase._id },
      { $set: { leaseOwner: 'expired-reconcile-worker', leaseExpiresAt: expiredAt } },
    );
    const reconciliationRecovery = await recoverExpiredReconciliations(recoveryDependencies);
    assert.equal(reconciliationRecovery.some((entry) => entry.outcome === 'recovered-expired-operation'), true);
    const recoveredOperation = await dependencies.BankReconciliationOperation.findOne({
      operationId: committedOperationId,
    }).lean();
    assert.equal(recoveredOperation.status, 'Committed');
  } finally {
    try {
      if (connection.readyState === 1) await connection.dropDatabase();
    } finally {
      await connection.close();
      if (previousCurrency == null) delete process.env.COOPERATIVE_BASE_CURRENCY;
      else process.env.COOPERATIVE_BASE_CURRENCY = previousCurrency;
    }
  }
});
