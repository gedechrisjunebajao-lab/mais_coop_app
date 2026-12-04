const test = require('node:test');
const assert = require('node:assert/strict');
const express = require('express');
const jwt = require('jsonwebtoken');
const User = require('../src/modules/users/User');
const cooperativeRoutes = require('../src/modules/cooperative/routes');
const stagingRoutes = require('../src/modules/staging/routes');
const bankReconciliationService = require('../src/modules/bankReconciliation/bankReconciliationService');
const bankStatementService = require('../src/modules/bankReconciliation/bankStatementService');

function requestStatus(server, path, token) {
  const address = server.address();
  return fetch(`http://127.0.0.1:${address.port}${path}`, {
    headers: { Authorization: `Bearer ${token}` },
  }).then((response) => response.status);
}

test('normal and staging M10 reads allow only Accounting and Bookkeeping Officers', async () => {
  const secret = 'm10-route-permission-test-secret';
  const environmentKeys = ['JWT_SECRET', 'NODE_ENV', 'STAGING_ACCESS_ENABLED', 'STAGING_ACCOUNT_EMAILS'];
  const originalEnvironment = new Map(environmentKeys.map((key) => [key, process.env[key]]));
  const originalFindById = User.findById;
  const originalListBankAccounts = bankReconciliationService.listBankAccounts;
  const originalListStatements = bankStatementService.listStatements;
  const user = {
    _id: '507f1f77bcf86cd799439011',
    userId: 'USR-M10-ROUTE-TEST',
    email: 'm10-route@example.test',
    accountStatus: 'Active',
    role: 'accountingOfficer',
    toObject() {
      return { ...this };
    },
  };
  Object.assign(process.env, {
    JWT_SECRET: secret,
    NODE_ENV: 'test',
    STAGING_ACCESS_ENABLED: 'true',
    STAGING_ACCOUNT_EMAILS: user.email,
  });
  User.findById = async () => user;
  bankReconciliationService.listBankAccounts = async () => [];
  bankStatementService.listStatements = async () => [];

  const app = express();
  app.use(express.json());
  app.use('/api/cooperative', cooperativeRoutes);
  app.use('/api/staging', stagingRoutes);
  const server = app.listen(0, '127.0.0.1');

  try {
    await new Promise((resolve) => server.once('listening', resolve));
    for (const role of ['accountingOfficer', 'bookkeepingOfficer']) {
      user.role = role;
      const normalToken = jwt.sign(
        { sub: user._id, userId: user.userId, role },
        secret,
        { issuer: 'mais-coop', audience: 'mais-coop-app' },
      );
      const stagingToken = jwt.sign(
        { sub: user._id, userId: user.userId, role, staging: true, tokenPurpose: 'staging' },
        secret,
        { issuer: 'mais-coop', audience: 'mais-coop-staging' },
      );
      assert.equal(
        await requestStatus(server, '/api/cooperative/bank-reconciliation/accounts', normalToken),
        200,
      );
      assert.equal(
        await requestStatus(server, '/api/staging/bank-reconciliation/accounts', stagingToken),
        200,
      );
      assert.equal(
        await requestStatus(server, '/api/cooperative/bank-reconciliation/statements', normalToken),
        200,
      );
      assert.equal(
        await requestStatus(server, '/api/staging/bank-reconciliation/statements', stagingToken),
        200,
      );
    }

    for (const role of ['headAdmin', 'itAdmin']) {
      user.role = role;
      const normalToken = jwt.sign(
        { sub: user._id, userId: user.userId, role },
        secret,
        { issuer: 'mais-coop', audience: 'mais-coop-app' },
      );
      const stagingToken = jwt.sign(
        { sub: user._id, userId: user.userId, role, staging: true, tokenPurpose: 'staging' },
        secret,
        { issuer: 'mais-coop', audience: 'mais-coop-staging' },
      );
      assert.equal(
        await requestStatus(server, '/api/cooperative/bank-reconciliation/accounts', normalToken),
        403,
      );
      assert.equal(
        await requestStatus(server, '/api/staging/bank-reconciliation/accounts', stagingToken),
        403,
      );
      assert.equal(
        await requestStatus(server, '/api/cooperative/bank-reconciliation/statements', normalToken),
        403,
      );
      assert.equal(
        await requestStatus(server, '/api/staging/bank-reconciliation/statements', stagingToken),
        403,
      );
    }
  } finally {
    server.close();
    User.findById = originalFindById;
    bankReconciliationService.listBankAccounts = originalListBankAccounts;
    bankStatementService.listStatements = originalListStatements;
    for (const [key, value] of originalEnvironment) {
      if (value == null) delete process.env[key];
      else process.env[key] = value;
    }
  }
});
