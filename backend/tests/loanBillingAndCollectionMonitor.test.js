const test = require('node:test');
const assert = require('node:assert/strict');
const http = require('node:http');
const jwt = require('jsonwebtoken');
const mongoose = require('mongoose');

const app = require('../src/app');
const Loan = require('../src/modules/loans/Loan');
const RepaymentSchedule = require('../src/modules/loans/RepaymentSchedule');
const Transaction = require('../src/modules/payments/Transaction');
const AuditLog = require('../src/modules/audit/AuditLog');
const User = require('../src/modules/users/User');
const {
  LbcmError,
  generateLoanBillingStatement,
  getBillingAndCollectionMonitor,
  getLoanBillingDetail,
} = require('../src/modules/loans/loanBillingAndCollectionMonitorService');

const TEST_SECRET = 'lbcm-test-secret';

function d128(val) {
  return mongoose.Types.Decimal128.fromString(String(val));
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

function wrap(rows) {
  const q = {
    populate() { return q; },
    sort() { return q; },
    lean() { return q; },
    then(resolve, reject) { return Promise.resolve(rows).then(resolve, reject); },
  };
  return q;
}

test('LBCM classifies UTC due windows, separates expected vs posted collections, and detects missing schedules', async () => {
  const asOf = new Date('2026-06-15T10:00:00Z');
  const loan1Id = new mongoose.Types.ObjectId();
  const loanMissingId = new mongoose.Types.ObjectId();

  const loans = [
    {
      _id: loan1Id,
      loanId: 'LN-1',
      memberId: 'MEM-1',
      userId: { firstName: 'Ana', lastName: 'Cruz' },
      loanProductId: { name: 'Short Term' },
      status: 'Active',
      remainingBalance: d128('900.00'),
    },
    {
      _id: loanMissingId,
      loanId: 'LN-MISS',
      memberId: 'MEM-2',
      userId: { firstName: 'Ben', lastName: 'Reyes' },
      loanProductId: { name: 'Long Term' },
      status: 'Active',
      remainingBalance: d128('500.00'),
    },
  ];

  const schedules = [
    // Overdue unpaid
    {
      _id: new mongoose.Types.ObjectId(),
      loanId: loan1Id,
      dueDate: new Date('2026-06-10T00:00:00Z'),
      principalAmount: d128('200.00'),
      interestAmount: d128('20.00'),
      totalAmortization: d128('220.00'),
      paidAmount: d128('100.00'),
      remainingAmount: d128('120.00'),
      paymentStatus: 'Partial',
    },
    // Due Today
    {
      _id: new mongoose.Types.ObjectId(),
      loanId: loan1Id,
      dueDate: new Date('2026-06-15T00:00:00Z'),
      principalAmount: d128('200.00'),
      interestAmount: d128('20.00'),
      totalAmortization: d128('220.00'),
      paidAmount: d128('0.00'),
      remainingAmount: d128('220.00'),
      paymentStatus: 'Pending',
    },
    // Upcoming within 30 days
    {
      _id: new mongoose.Types.ObjectId(),
      loanId: loan1Id,
      dueDate: new Date('2026-06-30T00:00:00Z'),
      principalAmount: d128('200.00'),
      interestAmount: d128('20.00'),
      totalAmortization: d128('220.00'),
      paidAmount: d128('0.00'),
      remainingAmount: d128('220.00'),
      paymentStatus: 'Pending',
    },
    // Paid installment (excluded from unpaid 'All' queue unless requested)
    {
      _id: new mongoose.Types.ObjectId(),
      loanId: loan1Id,
      dueDate: new Date('2026-05-15T00:00:00Z'),
      principalAmount: d128('200.00'),
      interestAmount: d128('20.00'),
      totalAmortization: d128('220.00'),
      paidAmount: d128('220.00'),
      remainingAmount: d128('0.00'),
      paymentStatus: 'Paid',
    },
  ];

  const transactions = [
    // Posted repayment in period -> counted in totalCollectedAmount
    {
      transactionId: 'TXN-1',
      relatedLoanId: loan1Id,
      memberId: 'MEM-1',
      transactionType: 'Loan Repayment',
      status: 'Posted',
      amount: d128('320.00'),
      postedAt: new Date('2026-06-12T08:00:00Z'),
    },
    // Pending repayment -> excluded from totalCollectedAmount, tracked separately
    {
      transactionId: 'TXN-2',
      relatedLoanId: loan1Id,
      memberId: 'MEM-1',
      transactionType: 'Loan Repayment',
      status: 'Pending',
      amount: d128('150.00'),
      transactionDate: new Date('2026-06-14T08:00:00Z'),
    },
    // Reversed repayment -> excluded completely
    {
      transactionId: 'TXN-3',
      relatedLoanId: loan1Id,
      memberId: 'MEM-1',
      transactionType: 'Loan Repayment',
      status: 'Reversed',
      amount: d128('999.00'),
      postedAt: new Date('2026-06-11T08:00:00Z'),
    },
  ];

  const deps = {
    Loan: { find: () => wrap(loans) },
    RepaymentSchedule: { find: () => wrap(schedules) },
    Transaction: { find: () => wrap(transactions) },
  };

  const res = await getBillingAndCollectionMonitor({ asOf: asOf.toISOString() }, deps);
  assert.equal(res.summary.overdueCount, 1);
  assert.equal(res.summary.overdueAmount, 120);
  assert.equal(res.summary.dueTodayCount, 1);
  assert.equal(res.summary.dueTodayAmount, 220);
  assert.equal(res.summary.upcomingCount, 1);
  assert.equal(res.summary.upcomingAmount, 220);
  assert.equal(res.summary.totalCollectedAmount, 320);
  assert.equal(res.summary.pendingRepaymentCount, 1);
  assert.equal(res.summary.pendingRepaymentAmount, 150);
  assert.equal(res.summary.loansMissingScheduleCount, 1);
  assert.deepEqual(res.summary.loansMissingSchedule, ['LN-MISS']);
  // Default 'All' excludes Paid installment (3 unpaid returned)
  assert.equal(res.installments.length, 3);
  assert.equal(res.installments[0].loanPrincipalRemaining, 900);

  // Invalid query combinations rejected with 400
  await assert.rejects(
    () => getBillingAndCollectionMonitor({ dueWindow: 'Due Today', paymentStatus: 'Paid' }, deps),
    (err) => err instanceof LbcmError && err.statusCode === 400,
  );
  await assert.rejects(
    () => getBillingAndCollectionMonitor({ upcomingDays: '0' }, deps),
    (err) => err instanceof LbcmError && err.statusCode === 400,
  );
  await assert.rejects(
    () => getBillingAndCollectionMonitor({ startDate: '2026-07-01', endDate: '2026-06-01' }, deps),
    (err) => err instanceof LbcmError && err.statusCode === 400,
  );
});

test('LBCM billing statement generation reports pending separately, flags missing schedule, and fails if AuditLog fails', async () => {
  const loanId = new mongoose.Types.ObjectId();
  const loan = {
    _id: loanId,
    loanId: 'LN-STMT',
    memberId: 'MEM-1',
    userId: { firstName: 'Ana', lastName: 'Cruz' },
    loanProductId: { name: 'Short Term' },
    status: 'Active',
    remainingBalance: d128('500.00'),
  };

  let failAudit = true;
  const audits = [];
  const deps = {
    Loan: { findOne: () => wrap(loan) },
    RepaymentSchedule: { find: () => wrap([]) },
    Transaction: { find: () => wrap([{ transactionId: 'TX-P', amount: d128('100.00'), status: 'Pending' }]) },
    AuditLog: {
      create: async (doc) => {
        if (failAudit) throw new Error('Audit write failed');
        audits.push(doc);
        return doc;
      },
    },
  };

  await assert.rejects(
    () => generateLoanBillingStatement({
      loanId: 'LN-STMT',
      actor: { sub: '507f1f77bcf86cd799439011', userId: 'LO-1', role: 'loanOfficer' },
    }, deps),
  );

  failAudit = false;
  const stmt = await generateLoanBillingStatement({
    loanId: 'LN-STMT',
    asOf: '2026-06-15T00:00:00Z',
    actor: { sub: '507f1f77bcf86cd799439011', userId: 'LO-1', role: 'loanOfficer' },
  }, deps);

  assert.equal(stmt.missingScheduleWarning, true);
  assert.equal(stmt.loanPrincipalRemaining, 500);
  assert.equal(stmt.pendingPayments.length, 1);
  assert.equal(stmt.postedPayments.length, 0);
  assert.equal(audits.length, 1);
  assert.equal(audits[0].module, 'LBCM');

  await assert.rejects(
    () => getLoanBillingDetail('UNKNOWN', { Loan: { findOne: () => wrap(null) } }),
    (err) => err instanceof LbcmError && err.statusCode === 404,
  );
});

test('LBCM HTTP authorization and normal/staging isolation', async () => {
  const prevSecret = process.env.JWT_SECRET;
  const prevEnv = process.env.NODE_ENV;
  const prevStg = process.env.STAGING_ACCESS_ENABLED;
  const prevEmails = process.env.STAGING_ACCOUNT_EMAILS;

  process.env.JWT_SECRET = TEST_SECRET;
  process.env.NODE_ENV = 'test';
  process.env.STAGING_ACCESS_ENABLED = 'true';
  process.env.STAGING_ACCOUNT_EMAILS = 'stg.loan@example.test';

  const origLoanFind = Loan.find;
  const origLoanFindOne = Loan.findOne;
  const origSchedFind = RepaymentSchedule.find;
  const origTxFind = Transaction.find;
  const origAuditCreate = AuditLog.create;
  const origUserFindById = User.findById;

  Loan.find = () => wrap([]);
  Loan.findOne = () => wrap({
    _id: new mongoose.Types.ObjectId(),
    loanId: 'LN-1',
    memberId: 'MEM-1',
    status: 'Active',
    remainingBalance: d128('100.00'),
  });
  RepaymentSchedule.find = () => wrap([]);
  Transaction.find = () => wrap([]);
  AuditLog.create = async (d) => d;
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
    const stgLoanToken = makeToken({ sub: '507f1f77bcf86cd799439011', userId: 'USR-STG', role: 'loanOfficer', staging: true });

    assert.equal((await fetch(`${baseUrl}/api/cooperative/lbcm/monitor`, { headers: { Authorization: `Bearer ${loanToken}` } })).status, 200);
    assert.equal((await fetch(`${baseUrl}/api/cooperative/lbcm/loans/LN-1`, { headers: { Authorization: `Bearer ${loanToken}` } })).status, 200);
    assert.equal((await fetch(`${baseUrl}/api/cooperative/lbcm/loans/LN-1/billing-statement`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${loanToken}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({}),
    })).status, 201);

    // Other roles denied (08 belongs to loanOfficer only)
    assert.equal((await fetch(`${baseUrl}/api/cooperative/lbcm/monitor`, { headers: { Authorization: `Bearer ${headToken}` } })).status, 403);
    assert.equal((await fetch(`${baseUrl}/api/cooperative/lbcm/monitor`, { headers: { Authorization: `Bearer ${itToken}` } })).status, 403);
    assert.equal((await fetch(`${baseUrl}/api/cooperative/lbcm/monitor`, { headers: { Authorization: `Bearer ${cashierToken}` } })).status, 403);

    // Normal/staging isolation
    const stgOnNorm = await fetch(`${baseUrl}/api/cooperative/lbcm/monitor`, { headers: { Authorization: `Bearer ${stgLoanToken}` } });
    assert.ok([401, 403].includes(stgOnNorm.status));
    const stgOnStg = await fetch(`${baseUrl}/api/staging/lbcm/monitor`, { headers: { Authorization: `Bearer ${stgLoanToken}` } });
    assert.equal(stgOnStg.status, 200);
  } finally {
    Loan.find = origLoanFind;
    Loan.findOne = origLoanFindOne;
    RepaymentSchedule.find = origSchedFind;
    Transaction.find = origTxFind;
    AuditLog.create = origAuditCreate;
    User.findById = origUserFindById;
    process.env.JWT_SECRET = prevSecret;
    process.env.NODE_ENV = prevEnv;
    process.env.STAGING_ACCESS_ENABLED = prevStg;
    process.env.STAGING_ACCOUNT_EMAILS = prevEmails;
    await new Promise((resolve) => server.close(resolve));
  }
});
