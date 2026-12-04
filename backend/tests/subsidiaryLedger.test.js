const test = require('node:test');
const assert = require('node:assert/strict');
const express = require('express');
const jwt = require('jsonwebtoken');
const mongoose = require('mongoose');
const User = require('../src/modules/users/User');
const cooperativeRoutes = require('../src/modules/cooperative/routes');
const stagingRoutes = require('../src/modules/staging/routes');
const subsidiaryLedgerService = require('../src/modules/reports/subsidiaryLedgerService');

const TEST_SECRET = 'subsidiary-ledger-test-secret';
const PERIOD_SCOPE = { period: '2026-03' };

function decimal(value) {
  return mongoose.Types.Decimal128.fromString(String(value));
}

function queryResult(value) {
  const query = {
    select() { return query; },
    sort() { return query; },
    skip() { return query; },
    limit() { return query; },
    lean() { return query; },
    then(resolve, reject) {
      return Promise.resolve(value).then(resolve, reject);
    },
  };
  return query;
}

function makeTrialBalance(scope = PERIOD_SCOPE) {
  return {
    accountingPeriod: scope.period || null,
    asOf: scope.asOf ? scope.asOf.toISOString() : null,
    startDate: scope.startDate ? scope.startDate.toISOString() : null,
    endDate: scope.endDate ? scope.endDate.toISOString() : null,
    rows: [],
    accountTypeTotalsCents: {
      Asset: 1200,
      Liability: 0,
      Equity: 0,
      Income: 0,
      Expense: 0,
    },
    grandTotalDebitCents: 1200,
    grandTotalCreditCents: 1200,
    isBalanced: true,
    sourceEntryCount: 2,
    hasPostedEntries: true,
  };
}

function transaction(overrides = {}) {
  const id = overrides._id || new mongoose.Types.ObjectId();
  return {
    _id: id,
    transactionId: `TXN-${String(id).slice(-6)}`,
    referenceNumber: `REF-${String(id).slice(-6)}`,
    memberId: 'MEM-1',
    userId: new mongoose.Types.ObjectId(),
    transactionType: 'Savings Deposit',
    amount: decimal('12.34'),
    paymentMethod: 'Cash',
    status: 'Posted',
    transactionDate: new Date('2026-03-01T10:00:00.000Z'),
    postedAt: new Date('2026-03-02T10:00:00.000Z'),
    repaymentPosting: null,
    repaymentReversal: { status: 'None' },
    ...overrides,
  };
}

function makeSummaryDependencies({ transactions = [], trialBalance, glLineCount = 0 } = {}) {
  const calls = { scopes: [], transactionFilters: [] };
  const statuses = ['Pending', 'For Verification', 'Posted', 'Returned', 'Cancelled', 'Reversed'];
  return {
    calls,
    deps: {
      now: () => new Date('2026-04-01T00:00:00.000Z'),
      computeTrialBalanceCents: async (scope) => {
        calls.scopes.push(scope);
        return trialBalance || makeTrialBalance(scope);
      },
      Transaction: {
        countDocuments: async (filter) => statuses.includes(filter.status)
          ? (filter.status === 'Pending' ? 3 : 0)
          : 0,
        find: (filter) => {
          calls.transactionFilters.push(filter);
          const query = {
            select() { return query; },
            lean() { return query; },
            cursor() {
              return {
                async *[Symbol.asyncIterator]() {
                  for (const item of transactions) yield item;
                },
              };
            },
          };
          return query;
        },
      },
      GeneralLedger: {
        countDocuments: async () => glLineCount,
      },
    },
  };
}

test('M13 scopes preserve source-specific period and UTC date bases', () => {
  const period = subsidiaryLedgerService.parseScope({ period: '2026-03' });
  assert.equal(period.type, 'periodActivity');
  assert.deepEqual(period.glScope, { period: '2026-03' });
  assert.deepEqual(period.glFilter, { accountingPeriod: '2026-03' });
  assert.equal(period.transactionDateBasis, 'postedAt UTC calendar month');
  assert.deepEqual(period.transactionWindow, {
    startDate: new Date('2026-03-01T00:00:00.000Z'),
    endDate: new Date('2026-03-31T23:59:59.999Z'),
  });

  const range = subsidiaryLedgerService.parseScope({
    startDate: '2026-03-01',
    endDate: '2026-03-31',
  });
  assert.deepEqual(range.glFilter, {
    postingDate: {
      $gte: new Date('2026-03-01T00:00:00.000Z'),
      $lte: new Date('2026-03-31T23:59:59.999Z'),
    },
  });
  assert.deepEqual(range.transactionWindow, {
    startDate: new Date('2026-03-01T00:00:00.000Z'),
    endDate: new Date('2026-03-31T23:59:59.999Z'),
  });

  const asOf = subsidiaryLedgerService.parseScope({ asOf: '2026-03-31T23:59:59Z' });
  assert.deepEqual(asOf.glScope, { asOf: new Date('2026-03-31T23:59:59.000Z') });
  assert.equal(asOf.transactionWindow, null);
});

test('M13 rejects ambiguous or invalid scopes and transaction entries reject asOf', async () => {
  for (const query of [
    {},
    { period: '2026-03', asOf: '2026-03-31T00:00:00Z' },
    { startDate: '2026-03-01' },
    { period: '2026-13' },
    { asOf: '2026-02-30T00:00:00Z' },
    { asOf: '2026-03-31T00:00:00+08:00' },
    { startDate: '2026-03-02', endDate: '2026-03-01' },
  ]) {
    assert.throws(
      () => subsidiaryLedgerService.parseScope(query),
      (error) => error instanceof subsidiaryLedgerService.SubsidiaryLedgerError &&
        error.statusCode === 400,
    );
  }
  await assert.rejects(
    () => subsidiaryLedgerService.listSubsidiaryLedgerEntries(
      { asOf: '2026-03-31T23:59:59Z' },
      {},
    ),
    (error) => error instanceof subsidiaryLedgerService.SubsidiaryLedgerError &&
      error.statusCode === 400,
  );
});

test('M13 reports posted transaction amounts and approved reversals separately from M05 totals', async () => {
  const posted = transaction({
    transactionType: 'Share Capital Contribution',
    amount: decimal('12.34'),
  });
  const reversed = transaction({
    transactionType: 'Loan Repayment',
    amount: decimal('5.00'),
    status: 'Reversed',
    repaymentPosting: {
      postingId: 'POST-1',
      amountCents: 500,
      allocations: [{
        scheduleId: new mongoose.Types.ObjectId(),
        dueDate: new Date('2026-03-10T00:00:00.000Z'),
        amountCents: 500,
      }],
    },
    repaymentReversal: {
      status: 'Approved',
      reversalReference: 'REV-TXN-1',
      reviewedAt: new Date('2026-03-12T10:00:00.000Z'),
    },
    postedAt: new Date('2026-03-11T10:00:00.000Z'),
  });
  const { calls, deps } = makeSummaryDependencies({
    transactions: [posted, reversed],
    glLineCount: 1,
  });

  const originalCurrency = process.env.COOPERATIVE_BASE_CURRENCY;
  process.env.COOPERATIVE_BASE_CURRENCY = 'PHP';
  try {
    const report = await subsidiaryLedgerService.getSubsidiaryLedgerSummary(PERIOD_SCOPE, deps);
    assert.equal(calls.scopes.length, 1);
    assert.deepEqual(calls.scopes[0], { period: '2026-03' });
    assert.equal(report.transactionActivity.postedEventCount, 2);
    assert.equal(report.transactionActivity.postedAmountCents, 1734);
    assert.equal(report.transactionActivity.approvedReversalEventCount, 1);
    assert.equal(report.transactionActivity.approvedReversalAmountCents, 500);
    assert.equal(report.transactionActivity.byTransactionType['Loan Repayment'].postedAmountCents, 500);
    assert.equal(report.transactionActivity.byTransactionType['Loan Repayment'].approvedReversalAmountCents, 500);
    assert.equal(report.glControl.source, 'M05 computeTrialBalanceCents over GeneralLedger');
    assert.equal(report.glControl.grandTotalDebitCents, 1200);
    assert.equal(report.lineage.glLineCount, 2);
    assert.equal(report.lineage.linesWithTransactionReference, 1);
    assert.equal(report.lineage.linesWithoutTransactionReference, 1);
    assert.equal(report.workflowSnapshot.counts.Pending, 3);
    assert.match(report.workflowSnapshot.basis, /current Transaction\.status snapshot/);
    assert.equal(report.reportingContext.scope.transactionDateBasis, 'postedAt UTC calendar month');
    assert.equal(report.reportingContext.scope.glDateBasis, 'accountingPeriod');
    assert.ok(report.reportingContext.historicalLimitations.some((item) => item.includes('not a cross-collection snapshot')));
    assert.deepEqual(calls.transactionFilters[0].status, { $in: ['Posted', 'Reversed'] });
    assert.equal(
      calls.transactionFilters[0].$or[1]['repaymentReversal.status'],
      'Approved',
    );
  } finally {
    if (originalCurrency === undefined) delete process.env.COOPERATIVE_BASE_CURRENCY;
    else process.env.COOPERATIVE_BASE_CURRENCY = originalCurrency;
  }
});

test('M13 asOf scope returns M05 position but no reconstructed transaction history', async () => {
  let transactionFindCalled = false;
  const asOf = new Date('2026-03-31T23:59:59.000Z');
  const { deps, calls } = makeSummaryDependencies();
  deps.Transaction.find = () => {
    transactionFindCalled = true;
    throw new Error('transaction lifecycle must not be reconstructed');
  };
  const originalCurrency = process.env.COOPERATIVE_BASE_CURRENCY;
  process.env.COOPERATIVE_BASE_CURRENCY = 'PHP';
  try {
    const report = await subsidiaryLedgerService.getSubsidiaryLedgerSummary(
      { asOf: '2026-03-31T23:59:59Z' },
      deps,
    );
    assert.deepEqual(calls.scopes[0], { asOf });
    assert.equal(transactionFindCalled, false);
    assert.equal(report.transactionActivity.available, false);
    assert.equal(report.transactionActivity.postedAmountCents, null);
    assert.equal(report.glControl.grandTotalDebitCents, 1200);
    assert.equal(report.workflowSnapshot.counts.Pending, 3);
  } finally {
    if (originalCurrency === undefined) delete process.env.COOPERATIVE_BASE_CURRENCY;
    else process.env.COOPERATIVE_BASE_CURRENCY = originalCurrency;
  }
});

test('M13 rejects missing currency and unsafe transaction aggregates', async () => {
  const originalCurrency = process.env.COOPERATIVE_BASE_CURRENCY;
  delete process.env.COOPERATIVE_BASE_CURRENCY;
  try {
    await assert.rejects(
      () => subsidiaryLedgerService.getSubsidiaryLedgerSummary(PERIOD_SCOPE, {}),
      (error) => error instanceof subsidiaryLedgerService.SubsidiaryLedgerError &&
        error.statusCode === 503,
    );
  } finally {
    if (originalCurrency !== undefined) process.env.COOPERATIVE_BASE_CURRENCY = originalCurrency;
  }

  process.env.COOPERATIVE_BASE_CURRENCY = 'PHP';
  try {
    const first = transaction({ amount: decimal('50000000000000.00') });
    const second = transaction({ amount: decimal('50000000000000.00') });
    const { deps } = makeSummaryDependencies({ transactions: [first, second] });
    await assert.rejects(
      () => subsidiaryLedgerService.getSubsidiaryLedgerSummary(PERIOD_SCOPE, deps),
      (error) => error instanceof subsidiaryLedgerService.SubsidiaryLedgerError &&
        error.statusCode === 500 &&
        error.message.includes('safe integer-cent range'),
    );
  } finally {
    if (originalCurrency === undefined) delete process.env.COOPERATIVE_BASE_CURRENCY;
    else process.env.COOPERATIVE_BASE_CURRENCY = originalCurrency;
  }
});

test('M13 entry lineage keeps multiple GL lines distinct and reports incomplete references', async () => {
  const tx = transaction();
  const journalId = new mongoose.Types.ObjectId();
  const journal = {
    _id: journalId,
    journalNumber: 'JRN-1',
    sourceTransactionId: tx._id,
    status: 'Posted',
    accountingPeriod: '2026-03',
  };
  const lines = [
    {
      _id: new mongoose.Types.ObjectId(),
      journalEntryId: journalId,
      transactionId: tx._id,
      accountingPeriod: '2026-03',
      accountCode: '1010',
      accountType: 'Asset',
      normalBalance: 'Debit',
      debitAmount: decimal('12.34'),
      creditAmount: decimal('0.00'),
      postingDate: new Date('2026-03-02T10:00:00.000Z'),
    },
    {
      _id: new mongoose.Types.ObjectId(),
      journalEntryId: journalId,
      transactionId: tx._id,
      accountingPeriod: '2026-03',
      accountCode: '3010',
      accountType: 'Equity',
      normalBalance: 'Credit',
      debitAmount: decimal('0.00'),
      creditAmount: decimal('12.34'),
      postingDate: new Date('2026-03-02T10:00:00.000Z'),
    },
  ];
  const deps = {
    Transaction: {
      countDocuments: async () => 1,
      find: () => queryResult([tx]),
    },
    JournalEntry: {
      find: (filter) => queryResult(
        filter.sourceTransactionId ? [journal] : [],
      ),
    },
    GeneralLedger: {
      find: (filter) => queryResult(
        filter.$or ? lines : [],
      ),
    },
  };

  const originalCurrency = process.env.COOPERATIVE_BASE_CURRENCY;
  process.env.COOPERATIVE_BASE_CURRENCY = 'PHP';
  try {
    const result = await subsidiaryLedgerService.listSubsidiaryLedgerEntries(
      { period: '2026-03' },
      deps,
    );
    assert.equal(result.total, 1);
    assert.equal(result.entries.length, 1);
    assert.equal(result.entries[0].amountCents, 1234);
    assert.equal(result.entries[0].lineage.status, 'verified');
    assert.equal(result.entries[0].lineage.glLines.length, 2);
    assert.deepEqual(
      result.entries[0].lineage.glLines.map((line) => [line.debitAmountCents, line.creditAmountCents]),
      [[1234, 0], [0, 1234]],
    );
    assert.equal(result.entries[0].lineage.glLines[0].journalEntryId, String(journalId));

    journal.status = 'Reversed';
    const reversedJournalState = await subsidiaryLedgerService.listSubsidiaryLedgerEntries(
      { period: '2026-03' },
      deps,
    );
    assert.equal(reversedJournalState.entries[0].lineage.glLines.length, 2);
    assert.equal(reversedJournalState.entries[0].lineage.glLines[0].journalStatus, 'Reversed');

    journal.status = 'Posted';
    const incompleteDeps = {
      ...deps,
      GeneralLedger: {
        find: () => queryResult([{
          ...lines[0],
          transactionId: null,
        }]),
      },
    };
    const incomplete = await subsidiaryLedgerService.listSubsidiaryLedgerEntries(
      { period: '2026-03' },
      incompleteDeps,
    );
    assert.equal(incomplete.entries[0].lineage.status, 'inconsistent');
    assert.equal(incomplete.entries[0].lineage.glLines.length, 0);
    assert.equal(incomplete.entries[0].lineage.exceptions[0].code, 'lineage_reference_incomplete');
  } finally {
    if (originalCurrency === undefined) delete process.env.COOPERATIVE_BASE_CURRENCY;
    else process.env.COOPERATIVE_BASE_CURRENCY = originalCurrency;
  }
});

test('M13 reports absent lineage as unavailable instead of treating it as corruption', async () => {
  const tx = transaction();
  const deps = {
    Transaction: {
      countDocuments: async () => 1,
      find: () => queryResult([tx]),
    },
    JournalEntry: {
      find: () => queryResult([]),
    },
    GeneralLedger: {
      find: () => queryResult([]),
    },
  };
  const originalCurrency = process.env.COOPERATIVE_BASE_CURRENCY;
  process.env.COOPERATIVE_BASE_CURRENCY = 'PHP';
  try {
    const result = await subsidiaryLedgerService.listSubsidiaryLedgerEntries(
      { period: '2026-03' },
      deps,
    );
    assert.equal(result.entries[0].lineage.status, 'unavailable');
    assert.deepEqual(result.entries[0].lineage.exceptions, []);
    assert.deepEqual(result.lineageExceptions, []);
  } finally {
    if (originalCurrency === undefined) delete process.env.COOPERATIVE_BASE_CURRENCY;
    else process.env.COOPERATIVE_BASE_CURRENCY = originalCurrency;
  }
});

test('normal and staging M13 routes preserve existing 13:view grants and separate audiences', async () => {
  const envKeys = [
    'JWT_SECRET',
    'NODE_ENV',
    'STAGING_ACCESS_ENABLED',
    'STAGING_ACCOUNT_EMAILS',
  ];
  const originalEnvironment = new Map(envKeys.map((key) => [key, process.env[key]]));
  const originalFindById = User.findById;
  const originalSummary = subsidiaryLedgerService.getSubsidiaryLedgerSummary;
  const originalEntries = subsidiaryLedgerService.listSubsidiaryLedgerEntries;
  const userId = new mongoose.Types.ObjectId().toString();
  const email = 'm13.accounting@example.test';
  let stagingRole = 'headAdmin';
  let summaryCalls = 0;
  let entryCalls = 0;

  Object.assign(process.env, {
    JWT_SECRET: TEST_SECRET,
    NODE_ENV: 'development',
    STAGING_ACCESS_ENABLED: 'true',
    STAGING_ACCOUNT_EMAILS: email,
  });
  User.findById = async () => ({
    _id: userId,
    userId: 'USR-M13',
    email,
    role: stagingRole,
    accountStatus: 'Active',
  });
  subsidiaryLedgerService.getSubsidiaryLedgerSummary = async (query) => {
    summaryCalls += 1;
    return { requestedPeriod: query.period };
  };
  subsidiaryLedgerService.listSubsidiaryLedgerEntries = async (query) => {
    entryCalls += 1;
    return { requestedPeriod: query.period, entries: [] };
  };

  const app = express();
  app.use('/api/staging', stagingRoutes);
  app.use('/api/cooperative', cooperativeRoutes);
  const server = app.listen(0, '127.0.0.1');

  function token(role, staging = false) {
    return jwt.sign(
      {
        sub: userId,
        userId: 'USR-M13',
        role,
        ...(staging
          ? { staging: true, tokenPurpose: 'staging' }
          : { tokenPurpose: 'normal' }),
      },
      TEST_SECRET,
      {
        issuer: 'mais-coop',
        audience: staging ? 'mais-coop-staging' : 'mais-coop-app',
        expiresIn: '5m',
      },
    );
  }

  async function request(path, accessToken, method = 'GET') {
    return fetch(`http://127.0.0.1:${server.address().port}${path}`, {
      method,
      headers: { Authorization: `Bearer ${accessToken}` },
    });
  }

  try {
    await new Promise((resolve) => server.once('listening', resolve));
    const normalSummary = await request(
      '/api/cooperative/m13/subsidiary-ledger/summary?period=2026-03',
      token('headAdmin'),
    );
    assert.equal(normalSummary.status, 200);

    const stagingEntries = await request(
      '/api/staging/m13/subsidiary-ledger/entries?period=2026-03',
      token('headAdmin', true),
    );
    assert.equal(stagingEntries.status, 200);

    for (const role of ['cashier', 'loanOfficer', 'member', 'itAdmin']) {
      assert.equal(
        (await request('/api/cooperative/m13/subsidiary-ledger/summary?period=2026-03', token(role))).status,
        403,
      );
    }

    stagingRole = 'bookkeepingOfficer';
    assert.equal(
      (await request('/api/staging/m13/subsidiary-ledger/summary?period=2026-03', token('bookkeepingOfficer', true))).status,
      200,
    );
    stagingRole = 'accountingOfficer';
    assert.equal(
      (await request('/api/staging/m13/subsidiary-ledger/entries?period=2026-03', token('accountingOfficer', true))).status,
      200,
    );

    assert.equal(
      (await request('/api/cooperative/m13/subsidiary-ledger/summary?period=2026-03', token('headAdmin', true))).status,
      401,
    );
    assert.equal(
      (await request('/api/staging/m13/subsidiary-ledger/summary?period=2026-03', token('headAdmin'))).status,
      401,
    );
    assert.equal(
      (await request('/api/cooperative/m13/subsidiary-ledger/summary?period=2026-03', token('headAdmin'), 'POST')).status,
      404,
    );
    assert.equal(summaryCalls, 2);
    assert.equal(entryCalls, 2);
  } finally {
    await new Promise((resolve, reject) =>
      server.close((error) => (error ? reject(error) : resolve())),
    );
    User.findById = originalFindById;
    subsidiaryLedgerService.getSubsidiaryLedgerSummary = originalSummary;
    subsidiaryLedgerService.listSubsidiaryLedgerEntries = originalEntries;
    for (const [key, value] of originalEnvironment) {
      if (value === undefined) delete process.env[key];
      else process.env[key] = value;
    }
  }
});
