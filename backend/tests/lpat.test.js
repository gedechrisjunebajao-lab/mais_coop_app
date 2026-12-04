const test = require('node:test');
const assert = require('node:assert/strict');
const http = require('node:http');
const jwt = require('jsonwebtoken');
const mongoose = require('mongoose');

const app = require('../src/app');
const Loan = require('../src/modules/loans/Loan');
const RepaymentSchedule = require('../src/modules/loans/RepaymentSchedule');
const User = require('../src/modules/users/User');
const { LpatError, getLoanPortfolioAnalysis } = require('../src/modules/loans/lpatService');

const TEST_SECRET = 'lpat-test-secret';

function d128(val) {
  return mongoose.Types.Decimal128.fromString(String(val));
}

function makeDeps({ loans = [], schedules = [] } = {}) {
  const wrap = (rows) => {
    const q = {
      populate() { return q; },
      sort() { return q; },
      lean() { return q; },
      then(resolve, reject) {
        return Promise.resolve(rows).then(resolve, reject);
      },
    };
    return q;
  };
  return {
    Loan: { find: () => wrap(loans) },
    RepaymentSchedule: { find: () => wrap(schedules) },
  };
}

function makeToken({ sub, userId, role, staging = false }) {
  return jwt.sign(
    {
      sub,
      userId,
      role,
      ...(staging ? { staging: true, tokenPurpose: 'staging' } : { tokenPurpose: 'normal' }),
    },
    TEST_SECRET,
    {
      expiresIn: '1h',
      issuer: 'mais-coop',
      audience: staging ? 'mais-coop-staging' : 'mais-coop-app',
    },
  );
}

test('LPAT computes active exposure, approved vs released, PAR deduplication, and period-consistent collection rate', async () => {
  const prodA = { _id: new mongoose.Types.ObjectId(), name: 'Short Term Loan' };
  const prodB = { _id: new mongoose.Types.ObjectId(), name: 'Long Term Loan' };

  const activeLoanId = new mongoose.Types.ObjectId();
  const overdueLoanId = new mongoose.Types.ObjectId();
  const paidInconsistentId = new mongoose.Types.ObjectId();
  const pendingReleaseId = new mongoose.Types.ObjectId();
  const draftLoanId = new mongoose.Types.ObjectId();

  const asOf = new Date('2026-06-15T00:00:00Z');

  const deps = makeDeps({
    loans: [
      {
        _id: activeLoanId,
        loanId: 'LN-1',
        memberId: 'MEM-1',
        userId: { firstName: 'Ana', lastName: 'Cruz' },
        loanProductId: prodA,
        status: 'Active',
        requestedAmount: d128('1000.00'),
        approvedAmount: d128('1000.00'),
        releasedAmount: d128('1000.00'),
        remainingBalance: d128('600.00'),
        loanTerm: 6,
        applicationDate: new Date('2026-01-10T00:00:00Z'),
      },
      {
        _id: overdueLoanId,
        loanId: 'LN-2',
        memberId: 'MEM-2',
        userId: { firstName: 'Ben', lastName: 'Reyes' },
        loanProductId: prodB,
        status: 'Overdue',
        requestedAmount: d128('2000.00'),
        approvedAmount: d128('2000.00'),
        releasedAmount: d128('2000.00'),
        remainingBalance: d128('1500.00'),
        loanTerm: 12,
        applicationDate: new Date('2026-01-15T00:00:00Z'),
      },
      {
        // Inconsistent Overdue status with 0 remainingBalance must be excluded from active exposure and PAR
        _id: paidInconsistentId,
        loanId: 'LN-3',
        memberId: 'MEM-3',
        userId: { firstName: 'Cara', lastName: 'Lim' },
        loanProductId: prodA,
        status: 'Overdue',
        requestedAmount: d128('500.00'),
        approvedAmount: d128('500.00'),
        releasedAmount: d128('500.00'),
        remainingBalance: d128('0.00'),
        loanTerm: 3,
        applicationDate: new Date('2026-01-20T00:00:00Z'),
      },
      {
        _id: pendingReleaseId,
        loanId: 'LN-4',
        memberId: 'MEM-4',
        userId: { firstName: 'Dan', lastName: 'Tan' },
        loanProductId: prodB,
        status: 'Approved',
        requestedAmount: d128('3000.00'),
        approvedAmount: d128('2500.00'),
        releasedAmount: d128('0.00'),
        remainingBalance: d128('0.00'),
        loanTerm: 12,
        applicationDate: new Date('2026-05-01T00:00:00Z'),
      },
      {
        // Draft loan must be excluded from active exposure & approved totals
        _id: draftLoanId,
        loanId: 'LN-5',
        memberId: 'MEM-5',
        userId: { firstName: 'Eli', lastName: 'Go' },
        loanProductId: prodA,
        status: 'Draft',
        requestedAmount: d128('9999.00'),
        approvedAmount: d128('0.00'),
        releasedAmount: d128('0.00'),
        remainingBalance: d128('0.00'),
        loanTerm: 6,
        applicationDate: new Date('2026-06-01T00:00:00Z'),
      },
    ],
    schedules: [
      // LN-1: due before asOf, fully paid (400/400)
      {
        loanId: activeLoanId,
        dueDate: new Date('2026-05-10T00:00:00Z'),
        totalAmortization: d128('400.00'),
        paidAmount: d128('400.00'),
        remainingAmount: d128('0.00'),
        paymentStatus: 'Paid',
      },
      // LN-1: future due after asOf (must NOT enter collectionRate denominator)
      {
        loanId: activeLoanId,
        dueDate: new Date('2026-08-10T00:00:00Z'),
        totalAmortization: d128('600.00'),
        paidAmount: d128('0.00'),
        remainingAmount: d128('600.00'),
        paymentStatus: 'Pending',
      },
      // LN-2: two past-due installments (must NOT double-count LN-2 in PAR)
      {
        loanId: overdueLoanId,
        dueDate: new Date('2026-04-15T00:00:00Z'),
        totalAmortization: d128('300.00'),
        paidAmount: d128('100.00'),
        remainingAmount: d128('200.00'),
        paymentStatus: 'Partial',
      },
      {
        loanId: overdueLoanId,
        dueDate: new Date('2026-05-15T00:00:00Z'),
        totalAmortization: d128('300.00'),
        paidAmount: d128('0.00'),
        remainingAmount: d128('300.00'),
        paymentStatus: 'Overdue',
      },
    ],
  });

  // Filter loan list to prodA only: portfolioSummary must remain portfolio-wide!
  const result = await getLoanPortfolioAnalysis(
    { asOf: asOf.toISOString(), productId: prodA._id.toString(), page: 1, limit: 1 },
    deps,
  );
  const strictResult = await getLoanPortfolioAnalysis(
    { asOf: asOf.toISOString(), productId: prodA._id.toString(), page: 1, limit: 1 },
    { ...deps, strictMoney: true },
  );

  assert.deepEqual(strictResult.portfolioSummary, result.portfolioSummary);
  assert.deepEqual(strictResult.filteredSummary, result.filteredSummary);
  assert.equal(result.portfolioSummary.scope, 'portfolio-wide');
  assert.equal(result.portfolioSummary.activeLoanCount, 2);
  assert.equal(result.portfolioSummary.totalReleasedPrincipal, 3000);
  assert.equal(result.portfolioSummary.totalOutstandingBalance, 2100);

  assert.equal(result.portfolioSummary.approvedVsReleased.approvedCount, 4);
  assert.equal(result.portfolioSummary.approvedVsReleased.totalApprovedAmount, 6000);
  assert.equal(result.portfolioSummary.approvedVsReleased.releasedCount, 3);
  assert.equal(result.portfolioSummary.approvedVsReleased.totalReleasedAmount, 3500);
  assert.equal(result.portfolioSummary.approvedVsReleased.pendingReleaseCount, 1);
  assert.equal(result.portfolioSummary.approvedVsReleased.pendingReleaseAmount, 2500);

  // PAR: only LN-2 (1500) counted once; overdue installments = 200 + 300 = 500
  assert.equal(result.portfolioSummary.par.overdueLoanCount, 1);
  assert.equal(result.portfolioSummary.par.parBalance, 1500);
  assert.equal(result.portfolioSummary.par.overdueInstallmentAmount, 500);
  assert.equal(result.portfolioSummary.par.parRatioPercent, 71.43);

  // Collection rate over dueDate <= asOf: paid 500 / scheduled 1000 = 50%
  assert.equal(result.portfolioSummary.collectionPerformance.totalScheduledAmount, 1000);
  assert.equal(result.portfolioSummary.collectionPerformance.totalPaidAmount, 500);
  assert.equal(result.portfolioSummary.collectionPerformance.collectionRatePercent, 50);

  // Filtered summary & pagination reflect prodA only (LN-1, LN-3, LN-5 = 3 loans)
  assert.equal(result.filteredSummary.scope, 'filtered');
  assert.equal(result.filteredSummary.loanCount, 3);
  assert.equal(result.loans.length, 1);
  assert.equal(result.pagination.total, 3);
  assert.equal(result.pagination.hasMore, true);
});

test('LPAT handles empty portfolio and rejects invalid date filters', async () => {
  const empty = await getLoanPortfolioAnalysis({}, makeDeps());
  assert.equal(empty.portfolioSummary.activeLoanCount, 0);
  assert.equal(empty.portfolioSummary.par.parRatioPercent, 0);
  assert.equal(empty.portfolioSummary.collectionPerformance.collectionRatePercent, null);
  assert.deepEqual(empty.loans, []);

  await assert.rejects(
    () => getLoanPortfolioAnalysis({ startDate: 'not-a-date' }, makeDeps()),
    (err) => err instanceof LpatError && err.statusCode === 400,
  );
  await assert.rejects(
    () => getLoanPortfolioAnalysis({ startDate: '2026-05-01', endDate: '2026-04-01' }, makeDeps()),
    (err) => err instanceof LpatError && err.statusCode === 400,
  );
});

test('LPAT strict money mode is opt-in and rejects invalid money and unsafe totals', async () => {
  const invalidDeps = makeDeps({
    loans: [{
      _id: new mongoose.Types.ObjectId(),
      loanId: 'LN-INVALID',
      memberId: 'MEM-INVALID',
      status: 'Active',
      requestedAmount: d128('100.00'),
      approvedAmount: d128('0.00'),
      releasedAmount: d128('100.00'),
      remainingBalance: d128('1.001'),
    }],
  });

  const legacyResult = await getLoanPortfolioAnalysis({}, invalidDeps);
  assert.equal(legacyResult.portfolioSummary.totalOutstandingBalance, 0);
  await assert.rejects(
    () => getLoanPortfolioAnalysis({}, { ...invalidDeps, strictMoney: true }),
    (error) => error instanceof LpatError && error.statusCode === 500,
  );

  const largeLoan = (loanId) => ({
    _id: new mongoose.Types.ObjectId(),
    loanId,
    memberId: loanId,
    status: 'Active',
    requestedAmount: d128('50000000000000.00'),
    approvedAmount: d128('50000000000000.00'),
    releasedAmount: d128('50000000000000.00'),
    remainingBalance: d128('50000000000000.00'),
  });
  const overflowDeps = makeDeps({
    loans: [largeLoan('LN-LARGE-1'), largeLoan('LN-LARGE-2')],
  });
  await assert.rejects(
    () => getLoanPortfolioAnalysis({}, { ...overflowDeps, strictMoney: true }),
    (error) => error instanceof LpatError && /safe integer-cent/.test(error.message),
  );
});

test('LPAT HTTP authorization and normal/staging isolation', async () => {
  const prevSecret = process.env.JWT_SECRET;
  const prevEnv = process.env.NODE_ENV;
  const prevStg = process.env.STAGING_ACCESS_ENABLED;
  const prevEmails = process.env.STAGING_ACCOUNT_EMAILS;

  process.env.JWT_SECRET = TEST_SECRET;
  process.env.NODE_ENV = 'test';
  process.env.STAGING_ACCESS_ENABLED = 'true';
  process.env.STAGING_ACCOUNT_EMAILS = 'stg.loan@example.test';

  const origLoanFind = Loan.find;
  const origSchedFind = RepaymentSchedule.find;
  const origUserFindById = User.findById;

  const wrap = (rows) => {
    const q = {
      populate() { return q; },
      sort() { return q; },
      lean() { return q; },
      then(resolve, reject) { return Promise.resolve(rows).then(resolve, reject); },
    };
    return q;
  };
  Loan.find = () => wrap([]);
  RepaymentSchedule.find = () => wrap([]);
  User.findById = async () => ({
    _id: '507f1f77bcf86cd799439011',
    userId: 'USR-STG',
    email: 'stg.loan@example.test',
    role: 'loanOfficer',
    accountStatus: 'Active',
  });

  const server = http.createServer(app);
  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  const { port } = server.address();
  const baseUrl = `http://127.0.0.1:${port}`;

  try {
    const loanToken = makeToken({ sub: '507f1f77bcf86cd799439011', userId: 'LO-1', role: 'loanOfficer' });
    const headToken = makeToken({ sub: '507f1f77bcf86cd799439012', userId: 'HA-1', role: 'headAdmin' });
    const itToken = makeToken({ sub: '507f1f77bcf86cd799439013', userId: 'IT-1', role: 'itAdmin' });
    const cashierToken = makeToken({ sub: '507f1f77bcf86cd799439014', userId: 'CS-1', role: 'cashier' });
    const bkToken = makeToken({ sub: '507f1f77bcf86cd799439015', userId: 'BK-1', role: 'bookkeepingOfficer' });
    const stgLoanToken = makeToken({ sub: '507f1f77bcf86cd799439011', userId: 'USR-STG', role: 'loanOfficer', staging: true });

    assert.equal((await fetch(`${baseUrl}/api/cooperative/lpat/portfolio`, { headers: { Authorization: `Bearer ${loanToken}` } })).status, 200);
    assert.equal((await fetch(`${baseUrl}/api/cooperative/lpat/portfolio`, { headers: { Authorization: `Bearer ${headToken}` } })).status, 200);
    assert.equal((await fetch(`${baseUrl}/api/cooperative/lpat/portfolio`, { headers: { Authorization: `Bearer ${itToken}` } })).status, 403);
    assert.equal((await fetch(`${baseUrl}/api/cooperative/lpat/portfolio`, { headers: { Authorization: `Bearer ${cashierToken}` } })).status, 403);
    assert.equal((await fetch(`${baseUrl}/api/cooperative/lpat/portfolio`, { headers: { Authorization: `Bearer ${bkToken}` } })).status, 403);

    // Staging token blocked on normal endpoint
    const stgOnNormal = await fetch(`${baseUrl}/api/cooperative/lpat/portfolio`, { headers: { Authorization: `Bearer ${stgLoanToken}` } });
    assert.ok([401, 403].includes(stgOnNormal.status));

    // Normal token blocked on staging endpoint
    const normOnStg = await fetch(`${baseUrl}/api/staging/lpat/portfolio`, { headers: { Authorization: `Bearer ${loanToken}` } });
    assert.ok([401, 403].includes(normOnStg.status));

    // Permitted staging user allowed on staging endpoint
    const stgOnStg = await fetch(`${baseUrl}/api/staging/lpat/portfolio`, { headers: { Authorization: `Bearer ${stgLoanToken}` } });
    assert.equal(stgOnStg.status, 200);
  } finally {
    Loan.find = origLoanFind;
    RepaymentSchedule.find = origSchedFind;
    User.findById = origUserFindById;
    process.env.JWT_SECRET = prevSecret;
    process.env.NODE_ENV = prevEnv;
    process.env.STAGING_ACCESS_ENABLED = prevStg;
    process.env.STAGING_ACCOUNT_EMAILS = prevEmails;
    await new Promise((resolve) => server.close(resolve));
  }
});
