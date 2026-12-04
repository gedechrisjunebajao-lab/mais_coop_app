const test = require('node:test');
const assert = require('node:assert/strict');
const http = require('node:http');
const jwt = require('jsonwebtoken');
const mongoose = require('mongoose');

const app = require('../src/app');
const Loan = require('../src/modules/loans/Loan');
const RepaymentSchedule = require('../src/modules/loans/RepaymentSchedule');
const AuditLog = require('../src/modules/audit/AuditLog');
const User = require('../src/modules/users/User');
const {
  LadcError,
  addCollectionFollowUp,
  classifyBucket,
  getLoanAgingReport,
} = require('../src/modules/loans/ladcService');

const TEST_SECRET = 'ladc-test-secret';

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

test('LADC classifyBucket uses exact non-overlapping boundaries (0, 1-30, 31-60, 61-90, 91+)', () => {
  assert.equal(classifyBucket(0), 'Current');
  assert.equal(classifyBucket(1), '1-30');
  assert.equal(classifyBucket(30), '1-30');
  assert.equal(classifyBucket(31), '31-60');
  assert.equal(classifyBucket(60), '31-60');
  assert.equal(classifyBucket(61), '61-90');
  assert.equal(classifyBucket(90), '61-90');
  assert.equal(classifyBucket(91), '90+');
});

test('LADC computes UTC DPD, grace period flag, partial payment delinquency, and excludes paid loans without mutating status', async () => {
  const asOf = new Date('2026-06-15T12:00:00Z');
  const loanCurrentId = new mongoose.Types.ObjectId();
  const loanGraceId = new mongoose.Types.ObjectId();
  const loan60Id = new mongoose.Types.ObjectId();
  const loan91Id = new mongoose.Types.ObjectId();
  const loanPaidId = new mongoose.Types.ObjectId();

  const loans = [
    {
      _id: loanCurrentId,
      loanId: 'LN-CUR',
      memberId: 'MEM-1',
      userId: { firstName: 'Ana', lastName: 'Cruz' },
      loanProductId: { name: 'Short Term' },
      status: 'Active',
      remainingBalance: d128('500.00'),
      nextDueDate: new Date('2026-06-20T00:00:00Z'),
    },
    {
      // 3 days past due (within 5-day grace period), partially paid
      _id: loanGraceId,
      loanId: 'LN-GRACE',
      memberId: 'MEM-2',
      userId: { firstName: 'Ben', lastName: 'Reyes' },
      loanProductId: { name: 'Short Term' },
      status: 'Active',
      remainingBalance: d128('800.00'),
      nextDueDate: new Date('2026-06-12T00:00:00Z'),
    },
    {
      // Exactly 60 days past due -> 31-60 bucket
      _id: loan60Id,
      loanId: 'LN-60',
      memberId: 'MEM-3',
      userId: { firstName: 'Cara', lastName: 'Lim' },
      loanProductId: { name: 'Long Term' },
      status: 'Overdue',
      remainingBalance: d128('1200.00'),
      nextDueDate: new Date('2026-04-16T00:00:00Z'),
    },
    {
      // Exactly 91 days past due -> 90+ bucket
      _id: loan91Id,
      loanId: 'LN-91',
      memberId: 'MEM-4',
      userId: { firstName: 'Dan', lastName: 'Tan' },
      loanProductId: { name: 'Long Term' },
      status: 'Overdue',
      remainingBalance: d128('2000.00'),
      nextDueDate: new Date('2026-03-16T00:00:00Z'),
    },
    {
      // 0 remainingBalance -> excluded even if status is Overdue
      _id: loanPaidId,
      loanId: 'LN-ZERO',
      memberId: 'MEM-5',
      userId: { firstName: 'Eli', lastName: 'Go' },
      loanProductId: { name: 'Short Term' },
      status: 'Overdue',
      remainingBalance: d128('0.00'),
    },
  ];

  const schedules = [
    { loanId: loanCurrentId, dueDate: new Date('2026-06-20T00:00:00Z'), remainingAmount: d128('500.00') },
    { loanId: loanGraceId, dueDate: new Date('2026-06-12T00:00:00Z'), paidAmount: d128('100.00'), remainingAmount: d128('200.00') },
    { loanId: loan60Id, dueDate: new Date('2026-04-16T00:00:00Z'), remainingAmount: d128('400.00') },
    { loanId: loan91Id, dueDate: new Date('2026-03-16T00:00:00Z'), remainingAmount: d128('600.00') },
    { loanId: loanPaidId, dueDate: new Date('2026-01-01T00:00:00Z'), remainingAmount: d128('100.00') },
  ];

  const wrap = (rows) => {
    const q = {
      populate() { return q; },
      lean() { return q; },
      then(resolve, reject) { return Promise.resolve(rows).then(resolve, reject); },
    };
    return q;
  };

  const report = await getLoanAgingReport(
    { asOf: asOf.toISOString() },
    {
      Loan: { find: () => wrap(loans) },
      RepaymentSchedule: { find: () => wrap(schedules) },
    },
  );

  assert.equal(report.policy.gracePeriodDays, 5);
  assert.equal(report.agingSummary.totalActiveExposureLoans, 4);
  assert.equal(report.agingSummary.delinquentLoansCount, 3);

  const bMap = new Map(report.agingSummary.buckets.map((b) => [b.bucket, b]));
  assert.equal(bMap.get('Current').count, 1);
  assert.equal(bMap.get('1-30').count, 1);
  assert.equal(bMap.get('31-60').count, 1);
  assert.equal(bMap.get('61-90').count, 0);
  assert.equal(bMap.get('90+').count, 1);

  const graceLoan = report.loans.find((l) => l.loanId === 'LN-GRACE');
  assert.equal(graceLoan.daysPastDue, 3);
  assert.equal(graceLoan.withinGracePeriod, true);
  assert.equal(graceLoan.overdueAmount, 200);
  // Reporting must not mutate Loan.status
  assert.equal(loans[1].status, 'Active');
});

test('LADC addCollectionFollowUp appends note with server actor/timestamp and writes AuditLog', async () => {
  const audits = [];
  const storedLoan = { loanId: 'LN-1', memberId: 'MEM-1', status: 'Overdue', collectionFollowUps: [] };
  const deps = {
    Loan: {
      findOneAndUpdate: async (filter, update) => {
        if (filter.loanId !== storedLoan.loanId) return null;
        storedLoan.collectionFollowUps.push(update.$push.collectionFollowUps);
        return storedLoan;
      },
    },
    AuditLog: {
      create: async (doc) => {
        audits.push(doc);
        return doc;
      },
    },
  };

  await assert.rejects(
    () => addCollectionFollowUp({ loanId: 'LN-1', note: ' ', outcome: 'Contacted', actor: { sub: 'u1', userId: 'LO-1', role: 'loanOfficer' } }, deps),
    (err) => err instanceof LadcError && err.statusCode === 400,
  );

  const res = await addCollectionFollowUp({
    loanId: 'LN-1',
    note: 'Called member; promised payment Friday.',
    outcome: 'Promise to Pay',
    actor: { sub: '507f1f77bcf86cd799439011', userId: 'LO-1', role: 'loanOfficer' },
  }, deps);

  assert.equal(res.followUpCount, 1);
  assert.equal(storedLoan.status, 'Overdue');
  assert.equal(audits.length, 1);
  assert.equal(audits[0].module, 'LADC');
});

test('LADC HTTP authorization and normal/staging isolation', async () => {
  const prevSecret = process.env.JWT_SECRET;
  const prevEnv = process.env.NODE_ENV;
  const prevStg = process.env.STAGING_ACCESS_ENABLED;
  const prevEmails = process.env.STAGING_ACCOUNT_EMAILS;

  process.env.JWT_SECRET = TEST_SECRET;
  process.env.NODE_ENV = 'test';
  process.env.STAGING_ACCESS_ENABLED = 'true';
  process.env.STAGING_ACCOUNT_EMAILS = 'stg.loan@example.test';

  const origLoanFind = Loan.find;
  const origLoanUpdate = Loan.findOneAndUpdate;
  const origSchedFind = RepaymentSchedule.find;
  const origAuditCreate = AuditLog.create;
  const origUserFindById = User.findById;

  const wrap = (rows) => {
    const q = {
      populate() { return q; },
      lean() { return q; },
      then(resolve, reject) { return Promise.resolve(rows).then(resolve, reject); },
    };
    return q;
  };
  Loan.find = () => wrap([]);
  Loan.findOneAndUpdate = async () => ({ loanId: 'LN-1', memberId: 'MEM-1', collectionFollowUps: [{}] });
  RepaymentSchedule.find = () => wrap([]);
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
    const accToken = makeToken({ sub: '507f1f77bcf86cd799439013', userId: 'ACC-1', role: 'accountingOfficer' });
    const itToken = makeToken({ sub: '507f1f77bcf86cd799439014', userId: 'IT-1', role: 'itAdmin' });
    const stgLoanToken = makeToken({ sub: '507f1f77bcf86cd799439011', userId: 'USR-STG', role: 'loanOfficer', staging: true });

    // View permissions
    assert.equal((await fetch(`${baseUrl}/api/cooperative/ladc/aging`, { headers: { Authorization: `Bearer ${loanToken}` } })).status, 200);
    assert.equal((await fetch(`${baseUrl}/api/cooperative/ladc/aging`, { headers: { Authorization: `Bearer ${headToken}` } })).status, 200);
    assert.equal((await fetch(`${baseUrl}/api/cooperative/ladc/aging`, { headers: { Authorization: `Bearer ${accToken}` } })).status, 403);
    assert.equal((await fetch(`${baseUrl}/api/cooperative/ladc/aging`, { headers: { Authorization: `Bearer ${itToken}` } })).status, 403);

    // Follow-up note permissions (loanOfficer only)
    assert.equal((await fetch(`${baseUrl}/api/cooperative/ladc/loans/LN-1/follow-ups`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${loanToken}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ note: 'Follow up call made', outcome: 'Contacted' }),
    })).status, 201);
    assert.equal((await fetch(`${baseUrl}/api/cooperative/ladc/loans/LN-1/follow-ups`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${headToken}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ note: 'Head admin attempt', outcome: 'Contacted' }),
    })).status, 403);

    // Normal/staging isolation
    const stgOnNorm = await fetch(`${baseUrl}/api/cooperative/ladc/aging`, { headers: { Authorization: `Bearer ${stgLoanToken}` } });
    assert.ok([401, 403].includes(stgOnNorm.status));
    const stgOnStg = await fetch(`${baseUrl}/api/staging/ladc/aging`, { headers: { Authorization: `Bearer ${stgLoanToken}` } });
    assert.equal(stgOnStg.status, 200);
  } finally {
    Loan.find = origLoanFind;
    Loan.findOneAndUpdate = origLoanUpdate;
    RepaymentSchedule.find = origSchedFind;
    AuditLog.create = origAuditCreate;
    User.findById = origUserFindById;
    process.env.JWT_SECRET = prevSecret;
    process.env.NODE_ENV = prevEnv;
    process.env.STAGING_ACCESS_ENABLED = prevStg;
    process.env.STAGING_ACCOUNT_EMAILS = prevEmails;
    await new Promise((resolve) => server.close(resolve));
  }
});
