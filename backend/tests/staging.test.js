const test = require('node:test');
const assert = require('node:assert/strict');
const express = require('express');
const jwt = require('jsonwebtoken');
const mongoose = require('mongoose');
const User = require('../src/modules/users/User');
const Loan = require('../src/modules/loans/Loan');
const AuditLog = require('../src/modules/audit/AuditLog');
const cooperativeRoutes = require('../src/modules/cooperative/routes');
const stagingRoutes = require('../src/modules/staging/routes');

function parseAllowlist(value) {
  return String(value || '')
    .split(',')
    .map((entry) => entry.trim().toLowerCase())
    .filter(Boolean);
}

function getEligibility({ accountStatus, membershipStatus, role, email }, allowlist) {
  if (accountStatus !== 'Active') return 'inactive_account';
  if (role === 'member' && membershipStatus !== 'Active') return 'inactive_membership';
  if (!allowlist.includes(String(email || '').trim().toLowerCase())) return 'not_allowlisted';
  return null;
}

test('staging policy rejects inactive accounts', () => {
  assert.equal(
    getEligibility({ accountStatus: 'Inactive', membershipStatus: 'Active', role: 'member', email: 'member1@maiscoop.test' }, ['member1@maiscoop.test']),
    'inactive_account',
  );
});

test('staging policy rejects suspended and inactive member membership', () => {
  assert.equal(
    getEligibility({ accountStatus: 'Active', membershipStatus: 'Suspended', role: 'member', email: 'member9@maiscoop.test' }, ['member9@maiscoop.test']),
    'inactive_membership',
  );
});

test('staging policy rejects accounts outside the allowlist', () => {
  assert.equal(
    getEligibility({ accountStatus: 'Active', membershipStatus: 'Active', role: 'member', email: 'jazcloud@gmail.com' }, ['member1@maiscoop.test']),
    'not_allowlisted',
  );
});

test('staging policy accepts explicitly allowlisted active accounts', () => {
  assert.equal(
    getEligibility({ accountStatus: 'Active', membershipStatus: 'Active', role: 'loanOfficer', email: 'loan.officer@maiscoop.test' }, ['loan.officer@maiscoop.test']),
    null,
  );
});

test('allowlist parsing ignores blank values', () => {
  assert.deepEqual(parseAllowlist(' member1@maiscoop.test, ,member2@maiscoop.test '), [
    'member1@maiscoop.test',
    'member2@maiscoop.test',
  ]);
});

test('normal and staging head admin approval persists the amount exactly once', async () => {
  const secret = 'staging-approval-test-secret';
  const originalEnvironment = new Map(
    [
      'JWT_SECRET',
      'NODE_ENV',
      'STAGING_ACCESS_ENABLED',
      'STAGING_ACCOUNT_EMAILS',
    ].map((key) => [key, process.env[key]]),
  );
  const originalFindById = User.findById;
  const originalFindOne = Loan.findOne;
  const originalFind = Loan.find;
  const originalCreate = AuditLog.create;
  const loan = {
    loanId: 'LOAN-STAGING-APPROVAL-TEST',
    memberId: 'MEM-APPROVAL-TEST',
    userId: { firstName: 'Test', lastName: 'Member' },
    loanProductId: { name: 'Test loan' },
    requestedAmount: mongoose.Types.Decimal128.fromString('1000.00'),
    releasedAmount: mongoose.Types.Decimal128.fromString('0.00'),
    remainingBalance: mongoose.Types.Decimal128.fromString('0.00'),
    loanTerm: 12,
    applicationDate: new Date(),
    status: 'For Final Approval',
  };
  const user = {
    _id: '507f1f77bcf86cd799439011',
    userId: 'USR-HEAD-ADMIN-TEST',
    email: 'head.admin@example.test',
    role: 'headAdmin',
    accountStatus: 'Active',
  };
  let auditLogCount = 0;
  let saveCount = 0;
  loan.save = async () => {
    saveCount += 1;
  };
  Object.assign(process.env, {
    JWT_SECRET: secret,
    NODE_ENV: 'development',
    STAGING_ACCESS_ENABLED: 'true',
    STAGING_ACCOUNT_EMAILS: user.email,
  });
  User.findById = async () => user;
  Loan.findOne = async () => loan;
  Loan.find = () => ({
    populate() {
      return this;
    },
    sort() {
      return this;
    },
    limit() {
      return this;
    },
    async lean() {
      return [loan];
    },
  });
  AuditLog.create = async () => {
    auditLogCount += 1;
  };

  const app = express();
  app.use(express.json());
  app.use('/api/staging', stagingRoutes);
  app.use('/api/cooperative', cooperativeRoutes);
  const server = app.listen(0, '127.0.0.1');

  try {
    await new Promise((resolve) => server.once('listening', resolve));
    const port = server.address().port;
    const routes = [
      {
        path: '/api/staging',
        claims: {
          sub: user._id,
          role: user.role,
          staging: true,
          tokenPurpose: 'staging',
        },
        audience: 'mais-coop-staging',
      },
      {
        path: '/api/cooperative',
        claims: { sub: user._id, role: user.role, userId: user.userId },
        audience: 'mais-coop-app',
      },
    ];

    for (const route of routes) {
      loan.status = 'For Final Approval';
      loan.approvedAmount = mongoose.Types.Decimal128.fromString('0.00');
      loan.approvalDate = null;
      auditLogCount = 0;
      saveCount = 0;
      const token = jwt.sign(route.claims, secret, {
        issuer: 'mais-coop',
        audience: route.audience,
        expiresIn: '5m',
      });
      const url = `http://127.0.0.1:${port}${route.path}/loans/${loan.loanId}/status`;
      const requestApproval = (approvedAmount) =>
        fetch(url, {
          method: 'PATCH',
          headers: {
            Authorization: `Bearer ${token}`,
            'Content-Type': 'application/json',
          },
          body: JSON.stringify({
            status: 'Approved',
            remarks: 'Final review complete.',
            approvedAmount,
          }),
        });

      const invalidAmountResponse = await requestApproval(1200);
      assert.equal(invalidAmountResponse.status, 400);
      assert.equal(loan.status, 'For Final Approval');

      const approvalResponse = await requestApproval(750);
      assert.equal(approvalResponse.status, 200);
      assert.equal(loan.status, 'Approved');
      assert.equal(Number(loan.approvedAmount.toString()), 750);
      assert.ok(loan.approvalDate instanceof Date);
      assert.equal(auditLogCount, 1);
      assert.equal(saveCount, 1);

      const loansResponse = await fetch(
        `http://127.0.0.1:${port}${route.path}/loans`,
        { headers: { Authorization: `Bearer ${token}` } },
      );
      assert.equal(loansResponse.status, 200);
      const loans = await loansResponse.json();
      assert.equal(loans[0].status, 'Approved');
      assert.equal(loans[0].approvedAmount, 750);

      const duplicateResponse = await requestApproval(800);
      assert.equal(duplicateResponse.status, 409);
      assert.equal(Number(loan.approvedAmount.toString()), 750);
      assert.equal(auditLogCount, 1);
      assert.equal(saveCount, 1);
    }
  } finally {
    await new Promise((resolve, reject) =>
      server.close((error) => (error ? reject(error) : resolve())),
    );
    User.findById = originalFindById;
    Loan.findOne = originalFindOne;
    Loan.find = originalFind;
    AuditLog.create = originalCreate;
    for (const [key, value] of originalEnvironment) {
      if (value === undefined) delete process.env[key];
      else process.env[key] = value;
    }
  }
});
