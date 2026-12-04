const test = require('node:test');
const assert = require('node:assert/strict');
const express = require('express');
const jwt = require('jsonwebtoken');
const mongoose = require('mongoose');
const User = require('../src/modules/users/User');
const cooperativeRoutes = require('../src/modules/cooperative/routes');
const stagingRoutes = require('../src/modules/staging/routes');
const aggregatorGlService = require('../src/modules/reports/aggregatorGlService');

const TEST_SECRET = 'aggregator-gl-test-secret';

function sampleTrialBalance() {
  return {
    hasPostedEntries: true,
    sourceEntryCount: 2,
    rows: [
      {
        accountCode: '1010',
        accountName: 'Cash, "Petty"',
        accountType: 'Asset',
        normalBalance: 'Debit',
        debitBalanceCents: 12345,
        creditBalanceCents: 0,
      },
    ],
    accountTypeTotalsCents: {
      Asset: 12345,
      Liability: 0,
      Equity: 0,
      Income: 0,
      Expense: 0,
    },
    grandTotalDebitCents: 12345,
    grandTotalCreditCents: 12345,
    isBalanced: true,
  };
}

test('M12 accepts exactly one explicit scope with correct UTC boundaries and semantics', () => {
  assert.deepEqual(aggregatorGlService.parseScope({ period: '2026-03' }), {
    serviceScope: { period: '2026-03' },
    contextScope: {
      type: 'periodActivity',
      period: '2026-03',
      filterField: 'accountingPeriod',
    },
  });

  const asOf = aggregatorGlService.parseScope({ asOf: '2026-03-15T12:30:45Z' });
  assert.deepEqual(asOf.serviceScope, {
    asOf: new Date('2026-03-15T12:30:45.000Z'),
  });
  assert.equal(asOf.contextScope.type, 'cumulativeAsOfPosition');
  assert.equal(asOf.contextScope.filterField, 'postingDate');
  assert.equal(asOf.contextScope.asOf, '2026-03-15T12:30:45.000Z');

  const range = aggregatorGlService.parseScope({
    startDate: '2026-03-01',
    endDate: '2026-03-31',
  });
  assert.deepEqual(range.serviceScope, {
    startDate: new Date('2026-03-01T00:00:00.000Z'),
    endDate: new Date('2026-03-31T23:59:59.999Z'),
  });
  assert.equal(range.contextScope.type, 'postingDateActivity');
  assert.equal(range.contextScope.boundary, 'inclusive UTC calendar dates');
});

test('M12 rejects missing, ambiguous, and invalid scopes', () => {
  for (const query of [
    {},
    { period: '2026-03', asOf: '2026-03-31T00:00:00Z' },
    { startDate: '2026-03-01' },
    { period: '2026-13' },
    { asOf: '2026-02-30T00:00:00Z' },
    { asOf: '2026-03-01T00:00:00+08:00' },
    { startDate: '2026-02-30', endDate: '2026-03-01' },
    { startDate: '2026-03-02', endDate: '2026-03-01' },
  ]) {
    assert.throws(
      () => aggregatorGlService.parseScope(query),
      (error) => error instanceof aggregatorGlService.AggregatorGlError &&
        error.statusCode === 400,
    );
  }
});

test('M12 report and CSV preserve M05 integer cents, scope, escaping, and historical caveat', async () => {
  const calls = [];
  const trialBalance = sampleTrialBalance();
  const report = await aggregatorGlService.buildAggregatorGlReport(
    { period: '2026-03' },
    {
      currency: 'PHP',
      now: () => new Date('2026-04-01T00:00:00.000Z'),
      computeTrialBalanceCents: async (scope) => {
        calls.push(scope);
        return trialBalance;
      },
    },
  );

  assert.deepEqual(calls, [{ period: '2026-03' }]);
  assert.equal(report.reportingContext.source, 'M05 GeneralLedger');
  assert.equal(report.reportingContext.scope.type, 'periodActivity');
  assert.equal(report.reportingContext.currency, 'PHP');
  assert.equal(report.reportingContext.amountUnit, 'integer_cents');
  assert.equal(report.reportingContext.historicalSnapshotAvailable, false);
  assert.equal(report.hasPostedEntries, true);
  assert.equal(report.trialBalance.rows[0].debitBalanceCents, 12345);
  assert.equal(report.trialBalance.grandTotalDebitCents, 12345);
  assert.ok(report.reportingContext.sourceLimitations.length > 0);

  const csv = aggregatorGlService.toTrialBalanceCsv(report);
  assert.match(csv, /"currency","amount_unit"/);
  assert.match(csv, /"PHP","integer_cents"/);
  assert.match(csv, /"Cash, ""Petty"""/);
  assert.match(csv, /"12345"/);
  assert.match(csv, /"periodActivity","2026-03"/);
  assert.match(csv, /"account_type_total"/);
  assert.match(csv, /"historical_snapshot_available"/);
});

test('M12 fails closed when base currency is not explicitly configured', async () => {
  const originalCurrency = process.env.COOPERATIVE_BASE_CURRENCY;
  delete process.env.COOPERATIVE_BASE_CURRENCY;
  let sourceCalled = false;
  try {
    await assert.rejects(
      () => aggregatorGlService.buildAggregatorGlReport(
        { period: '2026-03' },
        { computeTrialBalanceCents: async () => { sourceCalled = true; } },
      ),
      (error) => error instanceof aggregatorGlService.AggregatorGlError &&
        error.statusCode === 503,
    );
    assert.equal(sourceCalled, false);
  } finally {
    if (originalCurrency === undefined) delete process.env.COOPERATIVE_BASE_CURRENCY;
    else process.env.COOPERATIVE_BASE_CURRENCY = originalCurrency;
  }
});

test('normal and staging M12 routes preserve separate authentication and role permissions', async () => {
  const environmentKeys = [
    'JWT_SECRET',
    'NODE_ENV',
    'STAGING_ACCESS_ENABLED',
    'STAGING_ACCOUNT_EMAILS',
  ];
  const originalEnvironment = new Map(
    environmentKeys.map((key) => [key, process.env[key]]),
  );
  const originalFindById = User.findById;
  const originalSummary = aggregatorGlService.getAggregatorGlSummary;
  const originalReport = aggregatorGlService.buildAggregatorGlReport;
  const originalCsv = aggregatorGlService.toTrialBalanceCsv;
  const userId = new mongoose.Types.ObjectId().toString();
  const accountEmail = 'm12.accounting@example.test';
  const report = {
    reportingContext: { currency: 'PHP', amountUnit: 'integer_cents' },
    hasPostedEntries: true,
    sourceEntryCount: 2,
    trialBalance: sampleTrialBalance(),
  };
  const calls = [];
  let stagingRole = 'headAdmin';

  Object.assign(process.env, {
    JWT_SECRET: TEST_SECRET,
    NODE_ENV: 'development',
    STAGING_ACCESS_ENABLED: 'true',
    STAGING_ACCOUNT_EMAILS: accountEmail,
  });
  User.findById = async () => ({
    _id: userId,
    userId: 'USR-M12',
    email: accountEmail,
    role: stagingRole,
    accountStatus: 'Active',
  });
  aggregatorGlService.getAggregatorGlSummary = async (query) => {
    calls.push({ kind: 'summary', query });
    return { requestedScope: query.period };
  };
  aggregatorGlService.buildAggregatorGlReport = async (query) => {
    calls.push({ kind: 'report', query });
    return report;
  };
  aggregatorGlService.toTrialBalanceCsv = (receivedReport) => {
    assert.equal(receivedReport, report);
    calls.push({ kind: 'csv' });
    return '"amount_unit"\r\n"integer_cents"\r\n';
  };

  const app = express();
  app.use('/api/staging', stagingRoutes);
  app.use('/api/cooperative', cooperativeRoutes);
  const server = app.listen(0, '127.0.0.1');

  function token(role, staging = false) {
    return jwt.sign(
      {
        sub: userId,
        userId: 'USR-M12',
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

  async function request(path, accessToken) {
    return fetch(`http://127.0.0.1:${server.address().port}${path}`, {
      headers: { Authorization: `Bearer ${accessToken}` },
    });
  }

  try {
    await new Promise((resolve) => server.once('listening', resolve));

    const normalSummary = await request(
      '/api/cooperative/m12/summary?period=2026-03',
      token('headAdmin'),
    );
    assert.equal(normalSummary.status, 200);
    assert.deepEqual(await normalSummary.json(), { requestedScope: '2026-03' });

    const stagingSummary = await request(
      '/api/staging/m12/summary?period=2026-03',
      token('headAdmin', true),
    );
    assert.equal(stagingSummary.status, 200);

    assert.equal(
      (await request('/api/cooperative/m12/trial-balance?period=2026-03', token('headAdmin'))).status,
      403,
    );
    assert.equal(
      (await request('/api/staging/m12/trial-balance?period=2026-03', token('headAdmin', true))).status,
      403,
    );
    assert.equal(
      (await request('/api/cooperative/m12/trial-balance/export?period=2026-03', token('headAdmin'))).status,
      403,
    );
    assert.equal(
      (await request('/api/staging/m12/trial-balance/export?period=2026-03', token('headAdmin', true))).status,
      403,
    );

    stagingRole = 'accountingOfficer';
    const normalGenerate = await request(
      '/api/cooperative/m12/trial-balance?period=2026-03',
      token('accountingOfficer'),
    );
    assert.equal(normalGenerate.status, 200);
    assert.equal((await normalGenerate.json()).reportingContext.currency, 'PHP');

    const stagingExport = await request(
      '/api/staging/m12/trial-balance/export?period=2026-03',
      token('accountingOfficer', true),
    );
    assert.equal(stagingExport.status, 200);
    assert.match(stagingExport.headers.get('content-type'), /text\/csv/);
    assert.match(await stagingExport.text(), /integer_cents/);

    stagingRole = 'cashier';
    assert.equal(
      (await request('/api/cooperative/m12/summary?period=2026-03', token('cashier'))).status,
      403,
    );
    assert.equal(
      (await request('/api/staging/m12/summary?period=2026-03', token('cashier', true))).status,
      403,
    );
    assert.equal(
      (await request('/api/cooperative/m12/summary?period=2026-03', token('headAdmin', true))).status,
      401,
    );
    assert.equal(
      (await request('/api/staging/m12/summary?period=2026-03', token('headAdmin'))).status,
      401,
    );
    assert.deepEqual(calls.map((call) => call.kind), [
      'summary',
      'summary',
      'report',
      'report',
      'csv',
    ]);
  } finally {
    await new Promise((resolve, reject) =>
      server.close((error) => (error ? reject(error) : resolve())),
    );
    User.findById = originalFindById;
    aggregatorGlService.getAggregatorGlSummary = originalSummary;
    aggregatorGlService.buildAggregatorGlReport = originalReport;
    aggregatorGlService.toTrialBalanceCsv = originalCsv;
    for (const [key, value] of originalEnvironment) {
      if (value === undefined) delete process.env[key];
      else process.env[key] = value;
    }
  }
});
