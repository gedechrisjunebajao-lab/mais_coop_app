const test = require('node:test');
const assert = require('node:assert/strict');
const express = require('express');
const jwt = require('jsonwebtoken');
const mongoose = require('mongoose');
const User = require('../src/modules/users/User');
const Transaction = require('../src/modules/payments/Transaction');
const AuditLog = require('../src/modules/audit/AuditLog');
const cooperativeRoutes = require('../src/modules/cooperative/routes');
const stagingRoutes = require('../src/modules/staging/routes');
const loanRepaymentService = require('../src/modules/loans/loanRepaymentService');

function tokenFor(role, staging, secret, userId) {
  return jwt.sign(
    {
      sub: userId,
      userId: 'USR-M11-ROUTE',
      role,
      ...(staging ? { staging: true, tokenPurpose: 'staging' } : {}),
    },
    secret,
    {
      issuer: 'mais-coop',
      audience: staging ? 'mais-coop-staging' : 'mais-coop-app',
    },
  );
}

async function request(server, path, token, method = 'GET', body = null) {
  const address = server.address();
  try {
    const response = await fetch(`http://127.0.0.1:${address.port}${path}`, {
      method,
      signal: AbortSignal.timeout(10000),
      headers: {
        Authorization: `Bearer ${token}`,
        ...(body ? {
          'Content-Type': 'application/json',
          'Idempotency-Key': 'm11-route-key-0001',
        } : {}),
      },
      ...(body ? { body: JSON.stringify(body) } : {}),
    });
    return response.status;
  } catch (error) {
    throw new Error(`${method} ${path} failed: ${error.message}`);
  }
}

test('normal and staging M11 routes enforce the role matrix and share service handlers', async () => {
  const secret = 'm11-route-test-secret';
  const userId = '507f1f77bcf86cd799439011';
  const environmentKeys = ['JWT_SECRET', 'NODE_ENV', 'STAGING_ACCESS_ENABLED', 'STAGING_ACCOUNT_EMAILS'];
  const originalEnvironment = new Map(environmentKeys.map((key) => [key, process.env[key]]));
  const originalFindById = User.findById;
  const originalFindOne = User.findOne;
  const originalTransactionMethods = {
    create: Transaction.create,
    findOne: Transaction.findOne,
    findOneAndUpdate: Transaction.findOneAndUpdate,
  };
  const originalAuditCreate = AuditLog.create;
  const originalStartSession = mongoose.startSession;
  const originalMethods = {
    createPendingStaffRepayment: loanRepaymentService.createPendingStaffRepayment,
    getLoanSchedule: loanRepaymentService.getLoanSchedule,
    listRepayments: loanRepaymentService.listRepayments,
    postLoanRepayment: loanRepaymentService.postLoanRepayment,
    requestRepaymentReversal: loanRepaymentService.requestRepaymentReversal,
    reviewRepaymentReversal: loanRepaymentService.reviewRepaymentReversal,
  };
  const user = {
    _id: userId,
    userId: 'USR-M11-ROUTE',
    email: 'm11-route@example.test',
    role: 'loanOfficer',
    accountStatus: 'Active',
  };
  Object.assign(process.env, {
    JWT_SECRET: secret,
    NODE_ENV: 'test',
    STAGING_ACCESS_ENABLED: 'true',
    STAGING_ACCOUNT_EMAILS: user.email,
  });
  User.findById = async () => user;
  loanRepaymentService.createPendingStaffRepayment = async () => ({ transaction: {}, idempotentReplay: false });
  loanRepaymentService.getLoanSchedule = async () => ({ loan: {}, schedules: [] });
  loanRepaymentService.listRepayments = async () => [];
  loanRepaymentService.postLoanRepayment = async () => ({ transaction: {} });
  loanRepaymentService.requestRepaymentReversal = async () => ({ transaction: {}, idempotentReplay: false });
  loanRepaymentService.reviewRepaymentReversal = async () => ({ transaction: {} });

  const app = express();
  app.use(express.json());
  app.use('/api/cooperative', cooperativeRoutes);
  app.use('/api/staging', stagingRoutes);
  const server = app.listen(0, '127.0.0.1');

  const actions = [
    { suffix: '/m11/repayments', method: 'GET', role: 'loanOfficer', expected: 200 },
    { suffix: '/m11/loans/LN-1/schedule', method: 'GET', role: 'cashier', expected: 200 },
    {
      suffix: '/m11/repayments',
      method: 'POST',
      role: 'loanOfficer',
      body: {
        transactionType: 'Loan Repayment',
        amount: '10.00',
        referenceNumber: 'M11-REF-01',
        memberId: 'MEM-1',
        paymentMethod: 'Cash',
        relatedLoanId: '507f1f77bcf86cd799439012',
      },
      expected: 201,
    },
    { suffix: '/m11/repayments/TXN-1/post', method: 'POST', role: 'cashier', body: {}, expected: 200 },
    {
      suffix: '/m11/repayments/TXN-1/reversal-request',
      method: 'POST',
      role: 'cashier',
      body: { reason: 'Duplicate cash entry' },
      expected: 202,
    },
    {
      suffix: '/m11/repayments/TXN-1/reversal-review',
      method: 'POST',
      role: 'accountingOfficer',
      body: { action: 'approve', reason: 'Verified duplicate' },
      expected: 200,
    },
  ];

  try {
    await new Promise((resolve) => server.once('listening', resolve));
    for (const staging of [false, true]) {
      for (const action of actions) {
        user.role = action.role;
        const token = tokenFor(action.role, staging, secret, userId);
        const prefix = staging ? '/api/staging' : '/api/cooperative';
        assert.equal(
          await request(server, `${prefix}${action.suffix}`, token, action.method, action.body || null),
          action.expected,
          `${staging ? 'staging' : 'normal'} ${action.role} ${action.method} ${action.suffix}`,
        );
      }

      for (const role of ['bookkeepingOfficer', 'headAdmin', 'itAdmin']) {
        user.role = role;
        const token = tokenFor(role, staging, secret, userId);
        const prefix = staging ? '/api/staging' : '/api/cooperative';
        assert.equal(
          await request(server, `${prefix}/m11/repayments`, token),
          403,
          `${staging ? 'staging' : 'normal'} ${role} cannot view M11`,
        );
      }
    }

    let memberLookups = 0;
    let creates = 0;
    let auditCreates = 0;
    User.findOne = async () => {
      memberLookups += 1;
      throw new Error('Repayment rejection must precede member lookup.');
    };
    Transaction.create = async () => {
      creates += 1;
      throw new Error('Repayment rejection must precede transaction creation.');
    };
    AuditLog.create = async () => {
      auditCreates += 1;
      throw new Error('Repayment rejection must precede audit creation.');
    };
    user.role = 'cashier';
    const cashierToken = tokenFor('cashier', false, secret, userId);
    const repaymentBody = {
      transactionType: 'Loan Repayment',
      amount: '10.00',
      referenceNumber: 'M11-LEGACY-REF',
      memberId: 'MEM-1',
      paymentMethod: 'Cash',
      relatedLoanId: '507f1f77bcf86cd799439012',
    };
    assert.equal(
      await request(server, '/api/cooperative/transactions', cashierToken, 'POST', repaymentBody),
      409,
    );
    assert.equal(
      await request(server, '/api/cooperative/vouchers', cashierToken, 'POST', {
        ...repaymentBody,
        voucherType: 'Receipt',
      }),
      409,
    );
    assert.equal(memberLookups, 0);
    assert.equal(creates, 0);
    assert.equal(auditCreates, 0);

    const repaymentDocument = {
      transactionType: 'Loan Repayment',
      save: async () => {
        creates += 1;
      },
    };
    Transaction.findOne = () => ({
      select() { return this; },
      lean: async () => repaymentDocument,
      session: async () => repaymentDocument,
    });
    let transactionSessions = 0;
    Transaction.findOneAndUpdate = async () => {
      creates += 1;
    };
    mongoose.startSession = async () => {
      transactionSessions += 1;
      throw new Error('Generic transaction posting must reject before starting a session.');
    };
    user.role = 'headAdmin';
    const headAdminToken = tokenFor('headAdmin', false, secret, userId);
    assert.equal(
      await request(
        server,
        '/api/cooperative/transactions/TXN-LEGACY-REPAYMENT/post',
        headAdminToken,
        'POST',
        {},
      ),
      409,
    );
    assert.equal(transactionSessions, 0);
    assert.equal(creates, 0);

    let voucherStarts = 0;
    mongoose.startSession = async () => {
      voucherStarts += 1;
      return {
        startTransaction() {},
        abortTransaction: async () => {},
        endSession() {},
      };
    };
    user.role = 'accountingOfficer';
    const accountingToken = tokenFor('accountingOfficer', false, secret, userId);
    assert.equal(
      await request(
        server,
        '/api/cooperative/vouchers/TXN-LEGACY-REPAYMENT/post',
        accountingToken,
        'PATCH',
        {},
      ),
      403,
    );
    assert.equal(voucherStarts, 0);
    assert.equal(creates, 0);
    assert.equal(auditCreates, 0);
  } finally {
    if (typeof server.closeAllConnections === 'function') {
      server.closeAllConnections();
    }
    await new Promise((resolve, reject) =>
      server.close((error) => (error ? reject(error) : resolve())),
    );
    User.findById = originalFindById;
    User.findOne = originalFindOne;
    Object.assign(Transaction, originalTransactionMethods);
    AuditLog.create = originalAuditCreate;
    mongoose.startSession = originalStartSession;
    Object.assign(loanRepaymentService, originalMethods);
    for (const [key, value] of originalEnvironment) {
      if (value == null) delete process.env[key];
      else process.env[key] = value;
    }
  }
});
