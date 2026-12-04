const test = require('node:test');
const assert = require('node:assert/strict');
const express = require('express');
const jwt = require('jsonwebtoken');
const mongoose = require('mongoose');
const User = require('../src/modules/users/User');
const cooperativeRoutes = require('../src/modules/cooperative/routes');
const stagingRoutes = require('../src/modules/staging/routes');
const mdexService = require('../src/modules/reports/mdexService');

const TEST_SECRET = 'mdex-test-secret';

function decimal(value) {
  return mongoose.Types.Decimal128.fromString(String(value));
}

function makeDependencies() {
  const calls = {};
  const accounts = [
    { shareCapital: decimal('0.10'), savingsBalance: decimal('10.01') },
    { shareCapital: decimal('0.20'), savingsBalance: decimal('0.02') },
  ];
  return {
    calls,
    deps: {
      now: new Date('2026-06-15T12:00:00.000Z'),
      User: {
        countDocuments: async (filter) => {
          calls.userFilters = calls.userFilters || [];
          calls.userFilters.push(filter);
          return filter.membershipStatus === 'Active' ? 4 : 6;
        },
      },
      Account: {
        find: () => ({
          select() { return this; },
          lean: async () => accounts,
        }),
      },
      Loan: {
        countDocuments: async (filter) => {
          calls.loanFilter = filter;
          return 2;
        },
      },
      JournalEntry: {
        countDocuments: async (filter) => {
          calls.journalFilter = filter;
          return 3;
        },
      },
      Transaction: {
        countDocuments: async (filter) => {
          calls.voucherFilter = filter;
          return 1;
        },
      },
      getLoanPortfolioAnalysis: async (query) => {
        calls.lpatQuery = query;
        return {
          asOf: query.asOf,
          portfolioSummary: {
            activeLoanCount: 7,
            totalOutstandingBalance: 1200.34,
            par: { parBalance: 300.12, parRatioPercent: 25 },
          },
        };
      },
      getLoanAgingReport: async (query) => {
        calls.ladcQuery = query;
        return { agingSummary: { delinquentLoansCount: 2, buckets: [] } };
      },
      getBillingAndCollectionMonitor: async (query) => {
        calls.lbcmQuery = query;
        return {
          billingPeriod: { startDate: '2026-03-01T00:00:00.000Z', endDate: '2026-03-31T23:59:59.999Z' },
          summary: { totalExpectedAmount: 500.25, totalCollectedAmount: 450.12 },
        };
      },
      summarizeTrialBalanceByType: async (scope) => {
        calls.glScopes = calls.glScopes || [];
        calls.glScopes.push(scope);
        if (scope.asOf) {
          return {
            accountTypeTotalsCents: {
              Asset: 120034,
              Liability: 45000,
              Equity: 30000,
              Income: 5000,
              Expense: 2000,
            },
            isBalanced: true,
          };
        }
        return {
          accountTypeTotalsCents: {
            Asset: 5000,
            Liability: 1000,
            Equity: 0,
            Income: 25025,
            Expense: 5000,
          },
          isBalanced: true,
        };
      },
    },
  };
}

test('MDEX composes authoritative sources with separate as-of and reporting-period GL scopes', async () => {
  const { calls, deps } = makeDependencies();
  const result = await mdexService.getMdexSummary({
    period: '2026-03',
    asOf: '2026-06-15T12:00:00.000Z',
  }, deps);

  assert.deepEqual(result.membership, { totalMembers: 6, activeMembers: 4 });
  assert.deepEqual(result.memberAccounts, {
    shareCapital: 0.3,
    totalSavings: 10.03,
    snapshotAsOf: '2026-06-15T12:00:00.000Z',
  });
  assert.equal(result.portfolio.outstandingLoanBalance, 1200.34);
  assert.deepEqual(result.portfolio.delinquencyAging, { delinquentLoansCount: 2, buckets: [] });
  assert.equal(result.billingAndCollections.expectedBilling, 500.25);
  assert.equal(result.billingAndCollections.actualCollections, 450.12);
  assert.deepEqual(result.postedFinancials.positionAsOf, {
    assets: 1200.34,
    liabilities: 450,
    equity: 300,
    trialBalanceIsBalanced: true,
  });
  assert.deepEqual(result.postedFinancials.performancePeriod, {
    income: 250.25,
    expenses: 50,
    netSurplusOrDeficit: 200.25,
    trialBalanceIsBalanced: true,
  });
  assert.deepEqual(result.workloadCounts, {
    pendingApplications: 2,
    unpostedJournals: 3,
    pendingVouchers: 1,
  });
  assert.equal(result.reportingContext.historicalSnapshotAvailable, false);
  assert.equal(result.reportingContext.sourceLimitations.length, 2);
  assert.equal(result.reportingContext.workloadCountsAsOf, result.reportingContext.generatedAt);

  assert.deepEqual(calls.glScopes, [
    { asOf: new Date('2026-06-15T12:00:00.000Z') },
    { period: '2026-03' },
  ]);
  assert.equal(calls.lpatQuery.startDate, '2026-03-01T00:00:00.000Z');
  assert.equal(calls.lpatQuery.endDate, '2026-03-31T23:59:59.999Z');
  assert.deepEqual(calls.lbcmQuery, {
    asOf: '2026-06-15T12:00:00.000Z',
    startDate: '2026-03-01',
    endDate: '2026-03-31',
  });
  assert.deepEqual(calls.loanFilter.status.$in, [
    'Submitted',
    'Pending Review',
    'Under Evaluation',
    'For Verification',
    'For Pre-Audit',
    'For Final Approval',
  ]);
  assert.deepEqual(calls.journalFilter.status.$in, [
    'Draft',
    'For Verification',
    'Verified',
    'For Approval',
    'Approved',
  ]);
  assert.deepEqual(calls.voucherFilter, {
    voucherType: { $type: 'string', $regex: /\S/ },
    status: { $in: ['Pending', 'For Verification'] },
  });
});

test('MDEX rejects ambiguous or invalid reporting windows', async () => {
  const { deps } = makeDependencies();
  await assert.rejects(
    () => mdexService.getMdexSummary({ period: '2026-13' }, deps),
    (error) => error instanceof mdexService.MdexError && error.statusCode === 400,
  );
  await assert.rejects(
    () => mdexService.getMdexSummary({ period: '2026-03', startDate: '2026-03-01', endDate: '2026-03-31' }, deps),
    (error) => error instanceof mdexService.MdexError && error.statusCode === 400,
  );
  await assert.rejects(
    () => mdexService.getMdexSummary({ startDate: '2026-03-02', endDate: '2026-03-01' }, deps),
    (error) => error instanceof mdexService.MdexError && error.statusCode === 400,
  );
});

test('MDEX uses inclusive UTC date ranges and rejects invalid persisted account money', async () => {
  const { calls, deps } = makeDependencies();
  const result = await mdexService.getMdexSummary({
    startDate: '2026-03-01',
    endDate: '2026-03-31',
    asOf: '2026-06-15T12:00:00.000Z',
  }, deps);

  assert.equal(result.reportingContext.period.period, null);
  assert.equal(result.reportingContext.period.glActivityBasis, 'postingDate');
  assert.deepEqual(calls.glScopes[1], {
    startDate: new Date('2026-03-01T00:00:00.000Z'),
    endDate: new Date('2026-03-31T23:59:59.999Z'),
  });
  assert.equal(calls.lpatQuery.endDate, '2026-03-31T23:59:59.999Z');
  assert.equal(calls.lbcmQuery.endDate, '2026-03-31');

  const invalidDependencies = makeDependencies().deps;
  invalidDependencies.Account.find = () => ({
    select() { return this; },
    lean: async () => [{ shareCapital: decimal('1.001'), savingsBalance: decimal('0.00') }],
  });
  await assert.rejects(
    () => mdexService.getMdexSummary({ period: '2026-03' }, invalidDependencies),
    (error) => error instanceof mdexService.MdexError && error.statusCode === 500,
  );
});

test('normal and staging MDEX routes share the service and enforce 09:view only', async () => {
  const originalEnvironment = new Map(
    ['JWT_SECRET', 'NODE_ENV', 'STAGING_ACCESS_ENABLED', 'STAGING_ACCOUNT_EMAILS']
      .map((key) => [key, process.env[key]]),
  );
  const originalFindById = User.findById;
  const originalGetMdexSummary = mdexService.getMdexSummary;
  const userId = new mongoose.Types.ObjectId().toString();
  const accountEmail = 'mdex.admin@example.test';
  let summaryCalls = 0;
  let stagingRole = 'headAdmin';
  Object.assign(process.env, {
    JWT_SECRET: TEST_SECRET,
    NODE_ENV: 'development',
    STAGING_ACCESS_ENABLED: 'true',
    STAGING_ACCOUNT_EMAILS: accountEmail,
  });
  User.findById = async () => ({
    _id: userId,
    userId: 'USR-MDEX',
    email: accountEmail,
    role: stagingRole,
    accountStatus: 'Active',
  });
  mdexService.getMdexSummary = async (query) => {
    summaryCalls += 1;
    return { requestedPeriod: query.period || null };
  };

  const app = express();
  app.use('/api/staging', stagingRoutes);
  app.use('/api/cooperative', cooperativeRoutes);
  const server = app.listen(0, '127.0.0.1');

  function token(role, staging = false) {
    return jwt.sign(
      {
        sub: userId,
        userId: 'USR-MDEX',
        role,
        ...(staging ? { staging: true, tokenPurpose: 'staging' } : { tokenPurpose: 'normal' }),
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
    const normalPath = '/api/cooperative/mdex/summary?period=2026-03';
    const stagingPath = '/api/staging/mdex/summary?period=2026-03';

    const accountingResponse = await request(normalPath, token('accountingOfficer'));
    assert.equal(accountingResponse.status, 200);
    assert.deepEqual(await accountingResponse.json(), { requestedPeriod: '2026-03' });

    const headAdminResponse = await request(stagingPath, token('headAdmin', true));
    assert.equal(headAdminResponse.status, 200);
    assert.deepEqual(await headAdminResponse.json(), { requestedPeriod: '2026-03' });

    assert.equal((await request(normalPath, token('cashier'))).status, 403);
    stagingRole = 'cashier';
    assert.equal((await request(stagingPath, token('cashier', true))).status, 403);
    assert.equal((await request(normalPath, token('headAdmin', true))).status, 401);
    assert.equal((await request(stagingPath, token('headAdmin'))).status, 401);
    assert.equal((await request('/api/cooperative/mdex/summary', token('headAdmin'), 'POST')).status, 404);
    assert.equal(summaryCalls, 2);
  } finally {
    await new Promise((resolve, reject) =>
      server.close((error) => (error ? reject(error) : resolve())),
    );
    User.findById = originalFindById;
    mdexService.getMdexSummary = originalGetMdexSummary;
    for (const [key, value] of originalEnvironment) {
      if (value === undefined) delete process.env[key];
      else process.env[key] = value;
    }
  }
});
