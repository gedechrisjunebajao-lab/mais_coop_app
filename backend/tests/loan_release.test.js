const test = require('node:test');
const assert = require('node:assert/strict');
const express = require('express');
const jwt = require('jsonwebtoken');
const mongoose = require('mongoose');
const Account = require('../src/modules/users/Account');
const AuditLog = require('../src/modules/audit/AuditLog');
const Loan = require('../src/modules/loans/Loan');
const RepaymentSchedule = require('../src/modules/loans/RepaymentSchedule');
const Transaction = require('../src/modules/payments/Transaction');
const User = require('../src/modules/users/User');
const stagingRoutes = require('../src/modules/staging/routes');
const cooperativeRoutes = require('../src/modules/cooperative/routes');
const memberDataService = require('../src/modules/cooperative/memberDataService');
const {
  addCalendarMonths,
  createInstallments,
  releaseApprovedLoan,
} = require('../src/modules/cooperative/loanReleaseService');

const userId = new mongoose.Types.ObjectId();
const loanObjectId = new mongoose.Types.ObjectId();
const memberId = 'MEM-LOAN-RELEASE-TEST';
const fixedReleaseDate = new Date('2030-01-31T12:00:00.000Z');

function decimal(value) {
  return mongoose.Types.Decimal128.fromString(Number(value).toFixed(2));
}

function makeState({ accountPresent = true, status = 'Approved' } = {}) {
  return {
    loan: {
      _id: loanObjectId,
      loanId: 'LOAN-RELEASE-TEST',
      userId,
      memberId,
      approvedAmount: decimal(1000),
      releasedAmount: decimal(0),
      remainingBalance: decimal(0),
      interestAmount: decimal(0),
      monthlyAmortization: decimal(0),
      loanTerm: 3,
      status,
      releaseDate: null,
      nextDueDate: null,
    },
    account: accountPresent
      ? {
          userId,
          memberId,
          activeLoanBalance: decimal(20),
          outstandingLoanBalance: decimal(50),
          async save() {},
        }
      : null,
    transactions: [],
    schedules: [],
    audits: [],
  };
}

function makeDependencies(state, { failScheduleCreation = false } = {}) {
  const db = {
    async startSession() {
      let snapshot;
      return {
        startTransaction() {
          snapshot = {
            loan: { ...state.loan },
            account: state.account ? { ...state.account } : null,
            transactions: [...state.transactions],
            schedules: [...state.schedules],
            audits: [...state.audits],
          };
        },
        async commitTransaction() {},
        async abortTransaction() {
          state.loan = snapshot.loan;
          state.account = snapshot.account;
          state.transactions.splice(0, state.transactions.length, ...snapshot.transactions);
          state.schedules.splice(0, state.schedules.length, ...snapshot.schedules);
          state.audits.splice(0, state.audits.length, ...snapshot.audits);
        },
        async endSession() {},
      };
    },
  };
  const query = (value) => ({
    session() {
      return this;
    },
    then(resolve, reject) {
      return Promise.resolve(value).then(resolve, reject);
    },
  });
  return {
    mongoose: db,
    Loan: {
      findOne: () => query(state.loan),
      findOneAndUpdate: (_filter, update) => {
        Object.assign(state.loan, update.$set);
        return query(state.loan);
      },
    },
    Account: {
      findOne: () => query(state.account),
    },
    Transaction: {
      findOne: ({ relatedLoanId }) =>
        query(state.transactions.find((item) => String(item.relatedLoanId) === String(relatedLoanId)) || null),
      create: async (items) => {
        state.transactions.push(...items);
        return items;
      },
    },
    RepaymentSchedule: {
      countDocuments: () => query(state.schedules.length),
      insertMany: async (items) => {
        state.schedules.push(...items);
        if (failScheduleCreation) throw new Error('Schedule storage failed.');
        return items;
      },
    },
    AuditLog: {
      create: async (items) => {
        state.audits.push(...items);
        return items;
      },
    },
  };
}

function releaseInput(overrides = {}) {
  return {
    loanId: 'LOAN-RELEASE-TEST',
    releasedAmount: 100.01,
    nextDueDate: new Date('2030-02-28T12:00:00.000Z'),
    releasedBy: userId,
    employeeName: 'Test Cashier',
    role: 'cashier',
    auditIdPrefix: 'AUD',
    ...overrides,
  };
}

test('calendar installments clamp month ends and reconcile the final cent amount', () => {
  assert.equal(addCalendarMonths(fixedReleaseDate, 1).toISOString(), '2030-02-28T12:00:00.000Z');
  const schedules = createInstallments({
    loanId: loanObjectId,
    memberId,
    principalCents: 1001,
    count: 3,
    firstDueDate: new Date('2030-01-31T12:00:00.000Z'),
  });
  assert.deepEqual(
    schedules.map((schedule) => schedule.principalAmount.toString()),
    ['3.33', '3.33', '3.35'],
  );
  assert.deepEqual(
    schedules.map((schedule) => schedule.dueDate.toISOString()),
    [
      '2030-01-31T12:00:00.000Z',
      '2030-02-28T12:00:00.000Z',
      '2030-03-31T12:00:00.000Z',
    ],
  );
  assert.equal(
    schedules.reduce((sum, schedule) => sum + Number(schedule.totalAmortization.toString()), 0).toFixed(2),
    '10.01',
  );
  assert.ok(schedules.every((schedule) => Number(schedule.interestAmount.toString()) === 0));
  assert.throws(
    () => createInstallments({
      loanId: loanObjectId,
      memberId,
      principalCents: 100,
      count: 0,
      firstDueDate: fixedReleaseDate,
    }),
    (error) => error.statusCode === 409,
  );
  assert.throws(
    () => createInstallments({
      loanId: loanObjectId,
      memberId,
      principalCents: 2,
      count: 3,
      firstDueDate: fixedReleaseDate,
    }),
    (error) => error.statusCode === 409,
  );
});

test('successful release posts balances, transaction, audit, and all installments atomically', async () => {
  const state = makeState();
  const dependencies = makeDependencies(state);
  const result = await releaseApprovedLoan(releaseInput(), dependencies);

  assert.equal(result.loan.status, 'Active');
  assert.equal(result.loan.nextDueDate.toISOString(), '2030-02-28T12:00:00.000Z');
  assert.equal(state.account.activeLoanBalance.toString(), '120.01');
  assert.equal(state.account.outstandingLoanBalance.toString(), '150.01');
  assert.equal(state.transactions.length, 1);
  assert.equal(state.transactions[0].transactionType, 'Loan Disbursement');
  assert.equal(state.transactions[0].status, 'Posted');
  assert.equal(state.schedules.length, 3);
  assert.equal(state.audits.length, 1);
  assert.equal(
    state.schedules.reduce((sum, schedule) => sum + Number(schedule.totalAmortization.toString()), 0).toFixed(2),
    '100.01',
  );
});

test('default first due date is one calendar month after persisted release date', async () => {
  const state = makeState();
  await releaseApprovedLoan(
    releaseInput({ nextDueDate: null }),
    makeDependencies(state),
  );
  assert.equal(
    state.schedules[0].dueDate.toISOString(),
    addCalendarMonths(state.loan.releaseDate, 1).toISOString(),
  );
});

test('release rejects a missing account without changing the loan', async () => {
  const state = makeState({ accountPresent: false });
  await assert.rejects(
    releaseApprovedLoan(releaseInput(), makeDependencies(state)),
    (error) => error.statusCode === 409,
  );
  assert.equal(state.loan.status, 'Approved');
  assert.equal(state.transactions.length, 0);
  assert.equal(state.schedules.length, 0);
});

test('release rejects missing or invalid persisted installment terms', async () => {
  const state = makeState();
  state.loan.loanTerm = 0;
  await assert.rejects(
    releaseApprovedLoan(releaseInput(), makeDependencies(state)),
    (error) => error.statusCode === 409,
  );
  assert.equal(state.loan.status, 'Approved');
  assert.equal(state.transactions.length, 0);
  assert.equal(state.schedules.length, 0);
});

test('schedule persistence failure rolls back every release mutation', async () => {
  const state = makeState();
  await assert.rejects(
    releaseApprovedLoan(releaseInput(), makeDependencies(state, { failScheduleCreation: true })),
    /Schedule storage failed/,
  );
  assert.equal(state.loan.status, 'Approved');
  assert.equal(Number(state.account.activeLoanBalance.toString()), 20);
  assert.equal(Number(state.account.outstandingLoanBalance.toString()), 50);
  assert.equal(state.transactions.length, 0);
  assert.equal(state.schedules.length, 0);
  assert.equal(state.audits.length, 0);
});

test('retry after a completed release is idempotent', async () => {
  const state = makeState();
  const dependencies = makeDependencies(state);
  await releaseApprovedLoan(releaseInput(), dependencies);
  await releaseApprovedLoan(releaseInput(), dependencies);
  assert.equal(state.account.outstandingLoanBalance.toString(), '150.01');
  assert.equal(state.transactions.length, 1);
  assert.equal(state.schedules.length, 3);
  assert.equal(state.audits.length, 1);
});

test('released records flow through member dashboard and repayment queries', async () => {
  const state = makeState();
  await releaseApprovedLoan(releaseInput(), makeDependencies(state));
  const originals = {
    loanFind: Loan.find,
    scheduleFind: RepaymentSchedule.find,
    transactionFind: Transaction.find,
  };
  const query = (value) => ({
    select() {
      return this;
    },
    populate() {
      return this;
    },
    sort() {
      return this;
    },
    limit() {
      return this;
    },
    lean: async () => value,
  });
  Loan.find = () => query([state.loan]);
  RepaymentSchedule.find = () => query(state.schedules);
  Transaction.find = (filter) => query(
    filter.transactionType === 'Loan Repayment' ? [] : state.transactions,
  );
  try {
    const user = {
      _id: userId,
      userId: 'USR-RELEASE-TEST',
      memberId,
      firstName: 'Test',
      lastName: 'Member',
      membershipStatus: 'Active',
    };
    const dashboard = await memberDataService.getDashboard(user, state.account);
    const repayments = await memberDataService.getRepayments(userId);

    assert.equal(dashboard.outstandingLoanBalance, 150.01);
    assert.equal(dashboard.activeLoanBalance, 120.01);
    assert.equal(dashboard.loans[0].id, state.loan.loanId);
    assert.equal(dashboard.loans[0].status, 'Active');
    assert.equal(dashboard.recentTransactions[0].transactionType, 'Loan Disbursement');
    assert.equal(repayments.records.length, 3);
    assert.equal(
      repayments.records.reduce((sum, record) => sum + record.amount, 0).toFixed(2),
      '100.01',
    );
    assert.ok(repayments.records.every((record) => record.loanId === state.loan.loanId));
  } finally {
    Loan.find = originals.loanFind;
    RepaymentSchedule.find = originals.scheduleFind;
    Transaction.find = originals.transactionFind;
  }
});

test('normal and staging release endpoints use the same atomic release service', async () => {
  const environment = new Map(
    ['JWT_SECRET', 'NODE_ENV', 'STAGING_ACCESS_ENABLED', 'STAGING_ACCOUNT_EMAILS']
      .map((key) => [key, process.env[key]]),
  );
  const originalMethods = {
    startSession: mongoose.startSession,
    accountFindOne: Account.findOne,
    auditCreate: AuditLog.create,
    loanFindOne: Loan.findOne,
    loanFindOneAndUpdate: Loan.findOneAndUpdate,
    scheduleCountDocuments: RepaymentSchedule.countDocuments,
    scheduleInsertMany: RepaymentSchedule.insertMany,
    transactionFindOne: Transaction.findOne,
    transactionCreate: Transaction.create,
    userFindById: User.findById,
  };
  const headAdmin = {
    _id: userId,
    userId: 'USR-RELEASE-TEST',
    email: 'release.test@example.test',
    role: 'headAdmin',
    accountStatus: 'Active',
  };
  Object.assign(process.env, {
    JWT_SECRET: 'loan-release-route-test-secret',
    NODE_ENV: 'development',
    STAGING_ACCESS_ENABLED: 'true',
    STAGING_ACCOUNT_EMAILS: headAdmin.email,
  });
  User.findById = async () => headAdmin;

  const app = express();
  app.use(express.json());
  app.use('/api/staging', stagingRoutes);
  app.use('/api/cooperative', cooperativeRoutes);
  const server = app.listen(0, '127.0.0.1');

  try {
    await new Promise((resolve) => server.once('listening', resolve));
    for (const route of [
      {
        path: '/api/cooperative',
        audience: 'mais-coop-app',
        claims: { sub: userId.toString(), userId: headAdmin.userId, role: 'headAdmin' },
      },
      {
        path: '/api/staging',
        audience: 'mais-coop-staging',
        claims: {
          sub: userId.toString(),
          userId: headAdmin.userId,
          role: 'headAdmin',
          staging: true,
          tokenPurpose: 'staging',
        },
      },
    ]) {
      const state = makeState();
      const dependencies = makeDependencies(state);
      mongoose.startSession = dependencies.mongoose.startSession;
      Account.findOne = dependencies.Account.findOne;
      AuditLog.create = dependencies.AuditLog.create;
      Loan.findOne = dependencies.Loan.findOne;
      Loan.findOneAndUpdate = dependencies.Loan.findOneAndUpdate;
      RepaymentSchedule.countDocuments = dependencies.RepaymentSchedule.countDocuments;
      RepaymentSchedule.insertMany = dependencies.RepaymentSchedule.insertMany;
      Transaction.findOne = dependencies.Transaction.findOne;
      Transaction.create = dependencies.Transaction.create;

      const token = jwt.sign(route.claims, process.env.JWT_SECRET, {
        issuer: 'mais-coop',
        audience: route.audience,
        expiresIn: '5m',
      });
      const response = await fetch(
        `http://127.0.0.1:${server.address().port}${route.path}/loans/${state.loan.loanId}/release`,
        {
          method: 'POST',
          headers: {
            Authorization: `Bearer ${token}`,
            'Content-Type': 'application/json',
          },
          body: JSON.stringify({ releasedAmount: 100.01 }),
        },
      );
      assert.equal(response.status, 200);
      assert.equal(state.loan.status, 'Active');
      assert.equal(state.account.outstandingLoanBalance.toString(), '150.01');
      assert.equal(state.transactions.length, 1);
      assert.equal(state.schedules.length, 3);

      const missingAccountState = makeState({ accountPresent: false });
      const missingAccountDependencies = makeDependencies(missingAccountState);
      mongoose.startSession = missingAccountDependencies.mongoose.startSession;
      Account.findOne = missingAccountDependencies.Account.findOne;
      AuditLog.create = missingAccountDependencies.AuditLog.create;
      Loan.findOne = missingAccountDependencies.Loan.findOne;
      Loan.findOneAndUpdate = missingAccountDependencies.Loan.findOneAndUpdate;
      RepaymentSchedule.countDocuments = missingAccountDependencies.RepaymentSchedule.countDocuments;
      RepaymentSchedule.insertMany = missingAccountDependencies.RepaymentSchedule.insertMany;
      Transaction.findOne = missingAccountDependencies.Transaction.findOne;
      Transaction.create = missingAccountDependencies.Transaction.create;
      const missingAccountResponse = await fetch(
        `http://127.0.0.1:${server.address().port}${route.path}/loans/${missingAccountState.loan.loanId}/release`,
        {
          method: 'POST',
          headers: {
            Authorization: `Bearer ${token}`,
            'Content-Type': 'application/json',
          },
          body: JSON.stringify({ releasedAmount: 100.01 }),
        },
      );
      assert.equal(missingAccountResponse.status, 409);
      assert.equal(missingAccountState.loan.status, 'Approved');
      assert.equal(missingAccountState.transactions.length, 0);
      assert.equal(missingAccountState.schedules.length, 0);
    }
  } finally {
    await new Promise((resolve, reject) =>
      server.close((error) => (error ? reject(error) : resolve())),
    );
    mongoose.startSession = originalMethods.startSession;
    Account.findOne = originalMethods.accountFindOne;
    AuditLog.create = originalMethods.auditCreate;
    Loan.findOne = originalMethods.loanFindOne;
    Loan.findOneAndUpdate = originalMethods.loanFindOneAndUpdate;
    RepaymentSchedule.countDocuments = originalMethods.scheduleCountDocuments;
    RepaymentSchedule.insertMany = originalMethods.scheduleInsertMany;
    Transaction.findOne = originalMethods.transactionFindOne;
    Transaction.create = originalMethods.transactionCreate;
    User.findById = originalMethods.userFindById;
    for (const [key, value] of environment) {
      if (value === undefined) delete process.env[key];
      else process.env[key] = value;
    }
  }
});
