const test = require('node:test');
const assert = require('node:assert/strict');
const http = require('node:http');
const jwt = require('jsonwebtoken');
const mongoose = require('mongoose');

const app = require('../src/app');
const Loan = require('../src/modules/loans/Loan');
const RepaymentSchedule = require('../src/modules/loans/RepaymentSchedule');
const Transaction = require('../src/modules/payments/Transaction');
const User = require('../src/modules/users/User');
const dcaLpatService = require('../src/modules/reports/dcaLpatService');
const SourceTransaction = require('../src/modules/payments/Transaction');

const TEST_SECRET = 'dca-lpat-test-secret';
const NOW = new Date('2026-12-04T00:00:00.000Z');
const MONGO_TEST_URI = process.env.M14_TEST_MONGO_URI;

function transactionCursor(rows, onFind) {
  return {
    find(filter) {
      if (onFind) onFind(filter);
      const query = {
        select() { return query; },
        lean() { return query; },
        cursor() {
          return {
            async *[Symbol.asyncIterator]() {
              for (const row of rows) yield row;
            },
          };
        },
      };
      return query;
    },
  };
}

function validPosting({
  transactionId,
  status = 'Posted',
  amount = '10.00',
  amountCents = 1000,
  postedAt = new Date('2026-03-01T00:00:00.000Z'),
  reversal = { status: 'None' },
  allocations = [{ scheduleId: 'schedule-1', amountCents }],
} = {}) {
  return {
    transactionId,
    transactionType: 'Loan Repayment',
    status,
    amount,
    relatedLoanId: 'loan-1',
    postedBy: 'cashier-1',
    postedAt,
    repaymentPosting: {
      postingId: `posting-${transactionId}`,
      amountCents,
      allocations,
    },
    repaymentReversal: reversal,
  };
}

function makeLoanQuery(rows) {
  const query = {
    populate() { return query; },
    sort() { return query; },
    lean() { return query; },
    then(resolve, reject) {
      return Promise.resolve(rows).then(resolve, reject);
    },
  };
  return query;
}

function makeScheduleQuery(rows) {
  const query = {
    lean() { return query; },
    then(resolve, reject) {
      return Promise.resolve(rows).then(resolve, reject);
    },
  };
  return query;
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

test('M14 current summary delegates to strict M06 without implying historical state', async () => {
  let receivedQuery;
  let receivedOptions;
  const result = await dcaLpatService.getCurrentPortfolioSummary(
    { scope: 'current' },
    {
      now: () => NOW,
      getLoanPortfolioAnalysis: async (query, options) => {
        receivedQuery = query;
        receivedOptions = options;
        return {
          definitions: { parRule: 'M06 rule' },
          portfolioSummary: { totalOutstandingBalance: 123.45 },
        };
      },
    },
  );

  assert.deepEqual(receivedQuery, { asOf: NOW.toISOString() });
  assert.deepEqual(receivedOptions, { strictMoney: true });
  assert.equal(result.scope, 'current');
  assert.equal(result.portfolioAsOf, NOW.toISOString());
  assert.equal(result.historicalPortfolioSnapshotAvailable, false);
  assert.equal(result.portfolioSummary.totalOutstandingBalance, 123.45);
  await assert.rejects(
    () => dcaLpatService.getCurrentPortfolioSummary({ scope: 'current', asOf: '2020-01-01' }),
    (error) => error instanceof dcaLpatService.DcaLpatError && error.statusCode === 400,
  );
  await assert.rejects(
    () => dcaLpatService.getCurrentPortfolioSummary({ asOf: '2020-01-01' }),
    (error) => error instanceof dcaLpatService.DcaLpatError && error.statusCode === 400,
  );
});

test('M14 date-range collections use inclusive UTC event dates and separate reversals', async () => {
  const filterCapture = {};
  const rows = [
    validPosting({
      transactionId: 'TX-START',
      amount: '10.00',
      amountCents: 1000,
      postedAt: new Date('2026-03-01T00:00:00.000Z'),
    }),
    validPosting({
      transactionId: 'TX-END',
      amount: '5.00',
      amountCents: 500,
      postedAt: new Date('2026-03-31T23:59:59.999Z'),
    }),
    validPosting({
      transactionId: 'TX-REVERSAL',
      status: 'Reversed',
      amount: '7.00',
      amountCents: 700,
      postedAt: new Date('2026-02-28T23:59:59.999Z'),
      reversal: {
        status: 'Approved',
        reviewedAt: new Date('2026-03-31T23:59:59.999Z'),
        reviewedBy: 'accounting-1',
        reviewReason: 'Duplicate repayment',
        reversalReference: 'REV-TX-REVERSAL',
      },
    }),
    validPosting({
      transactionId: 'TX-MISMATCH',
      amount: '8.00',
      amountCents: 800,
      allocations: [{ scheduleId: 'schedule-1', amountCents: 700 }],
      postedAt: new Date('2026-03-15T12:00:00.000Z'),
    }),
  ];

  const result = await dcaLpatService.getCollectionActivity(
    { scope: 'dateRange', startDate: '2026-03-01', endDate: '2026-03-31' },
    {
      Transaction: transactionCursor(rows, (filter) => {
        filterCapture.value = filter;
      }),
    },
  );

  assert.equal(filterCapture.value.transactionType, 'Loan Repayment');
  assert.deepEqual(filterCapture.value.status, { $in: ['Posted', 'Reversed'] });
  assert.equal(
    filterCapture.value.$or[0].postedAt.$gte.toISOString(),
    '2026-03-01T00:00:00.000Z',
  );
  assert.equal(
    filterCapture.value.$or[0].postedAt.$lt.toISOString(),
    '2026-04-01T00:00:00.000Z',
  );
  assert.equal(result.postedCollections.transactionCount, 2);
  assert.equal(result.postedCollections.amountCents, 1500);
  assert.equal(result.approvedReversals.eventCount, 1);
  assert.equal(result.approvedReversals.amountCents, 700);
  assert.equal(result.approvedReversals.nettedAgainstCollections, false);
  assert.equal(result.dataQuality.exceptionCount, 1);
  assert.equal(result.dataQuality.exceptions[0].code, 'allocation_total_mismatch');
  assert.deepEqual(
    result.dailyActivity.map((day) => day.date),
    ['2026-03-01', '2026-03-31'],
  );
});

test('M14 rejects invalid money and unsafe collection aggregates', async () => {
  const invalid = validPosting({ transactionId: 'TX-BAD', amount: '1.001', amountCents: 100 });
  const invalidWithoutPosting = {
    ...validPosting({ transactionId: 'TX-BAD-LEGACY', amount: '1.001', amountCents: 100 }),
    repaymentPosting: null,
  };
  await assert.rejects(
    () => dcaLpatService.getCollectionActivity(
      { scope: 'dateRange', startDate: '2026-03-01', endDate: '2026-03-31' },
      { Transaction: transactionCursor([invalid]) },
    ),
    (error) => error instanceof dcaLpatService.DcaLpatError && error.statusCode === 500,
  );
  await assert.rejects(
    () => dcaLpatService.getCollectionActivity(
      { scope: 'dateRange', startDate: '2026-03-01', endDate: '2026-03-31' },
      { Transaction: transactionCursor([invalidWithoutPosting]) },
    ),
    (error) => error instanceof dcaLpatService.DcaLpatError && error.statusCode === 500,
  );

  const amountCents = 5000000000000000;
  const largeTransactions = [
    validPosting({
      transactionId: 'TX-LARGE-1',
      amount: '50000000000000.00',
      amountCents,
    }),
    validPosting({
      transactionId: 'TX-LARGE-2',
      amount: '50000000000000.00',
      amountCents,
    }),
  ];
  await assert.rejects(
    () => dcaLpatService.getCollectionActivity(
      { scope: 'dateRange', startDate: '2026-03-01', endDate: '2026-03-31' },
      { Transaction: transactionCursor(largeTransactions) },
    ),
    (error) => error instanceof dcaLpatService.DcaLpatError && /safe integer-cent/.test(error.message),
  );

  await assert.rejects(
    () => dcaLpatService.getCollectionActivity(
      { scope: 'dateRange', startDate: '2026-03-02', endDate: '2026-03-01' },
      { Transaction: transactionCursor([]) },
    ),
    (error) => error instanceof dcaLpatService.DcaLpatError && error.statusCode === 400,
  );
});

test('M14 verification is read-only and exposes incomplete M11 evidence', async () => {
  let filter;
  const result = await dcaLpatService.getVerificationSummary({}, {
    now: () => NOW,
    Transaction: transactionCursor([
      {
        transactionId: 'TX-LEGACY',
        transactionType: 'Loan Repayment',
        status: 'Posted',
        amount: '10.00',
        relatedLoanId: 'loan-1',
        postedBy: 'cashier-1',
        postedAt: new Date('2026-03-01T00:00:00.000Z'),
        repaymentPosting: null,
      },
    ], (query) => {
      filter = query;
    }),
  });

  assert.deepEqual(filter, {
    transactionType: 'Loan Repayment',
    status: { $in: ['Posted', 'Reversed'] },
  });
  assert.equal(result.examinedCount, 1);
  assert.equal(result.exceptionCount, 1);
  assert.equal(result.exceptions[0].code, 'posting_evidence_missing');
  assert.equal(result.writesPerformed, false);
});

test('M14 normal and staging routes enforce existing grants and separate audiences', async () => {
  const previous = {
    secret: process.env.JWT_SECRET,
    env: process.env.NODE_ENV,
    stagingEnabled: process.env.STAGING_ACCESS_ENABLED,
    stagingEmails: process.env.STAGING_ACCOUNT_EMAILS,
  };
  const originalLoanFind = Loan.find;
  const originalScheduleFind = RepaymentSchedule.find;
  const originalTransactionFind = Transaction.find;
  const originalUserFindById = User.findById;

  process.env.JWT_SECRET = TEST_SECRET;
  process.env.NODE_ENV = 'test';
  process.env.STAGING_ACCESS_ENABLED = 'true';
  process.env.STAGING_ACCOUNT_EMAILS = 'stg.accounting@example.test';
  Loan.find = () => makeLoanQuery([]);
  RepaymentSchedule.find = () => makeScheduleQuery([]);
  Transaction.find = (filter) => transactionCursor([], () => {}).find(filter);
  User.findById = async () => ({
    _id: '507f1f77bcf86cd799439011',
    userId: 'AO-STG',
    email: 'stg.accounting@example.test',
    role: 'accountingOfficer',
    accountStatus: 'Active',
  });

  const server = http.createServer(app);
  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  const baseUrl = `http://127.0.0.1:${server.address().port}`;

  try {
    const aoToken = makeToken({ sub: '507f1f77bcf86cd799439011', userId: 'AO-1', role: 'accountingOfficer' });
    const headToken = makeToken({ sub: '507f1f77bcf86cd799439012', userId: 'HA-1', role: 'headAdmin' });
    const loanToken = makeToken({ sub: '507f1f77bcf86cd799439013', userId: 'LO-1', role: 'loanOfficer' });
    const stagingAoToken = makeToken({
      sub: '507f1f77bcf86cd799439011',
      userId: 'AO-STG',
      role: 'accountingOfficer',
      staging: true,
    });

    const request = (path, token) => fetch(`${baseUrl}${path}`, {
      headers: { Authorization: `Bearer ${token}` },
    });
    const currentPath = '/api/cooperative/m14/lpat/summary?scope=current';
    const collectionPath = '/api/cooperative/m14/lpat/collections?scope=dateRange&startDate=2026-03-01&endDate=2026-03-31';
    const verificationPath = '/api/cooperative/m14/lpat/verification';

    assert.equal((await request(currentPath, aoToken)).status, 200);
    assert.equal((await request(currentPath, headToken)).status, 200);
    assert.equal((await request(currentPath, loanToken)).status, 403);
    assert.equal((await request(collectionPath, aoToken)).status, 200);
    assert.equal((await request(collectionPath, headToken)).status, 403);
    assert.equal((await request(verificationPath, aoToken)).status, 200);
    assert.equal((await request(verificationPath, headToken)).status, 403);

    const stagingPath = currentPath.replace('/api/cooperative', '/api/staging');
    assert.ok([401, 403].includes((await request(currentPath, stagingAoToken)).status));
    assert.ok([401, 403].includes((await request(stagingPath, aoToken)).status));
    assert.equal((await request(stagingPath, stagingAoToken)).status, 200);
    assert.equal(
      (await request(
        '/api/staging/m14/lpat/collections?scope=dateRange&startDate=2026-03-01&endDate=2026-03-31',
        stagingAoToken,
      )).status,
      200,
    );
    assert.equal(
      (await request('/api/staging/m14/lpat/verification', stagingAoToken)).status,
      200,
    );
  } finally {
    Loan.find = originalLoanFind;
    RepaymentSchedule.find = originalScheduleFind;
    Transaction.find = originalTransactionFind;
    User.findById = originalUserFindById;
    process.env.JWT_SECRET = previous.secret;
    process.env.NODE_ENV = previous.env;
    process.env.STAGING_ACCESS_ENABLED = previous.stagingEnabled;
    process.env.STAGING_ACCOUNT_EMAILS = previous.stagingEmails;
    await new Promise((resolve) => server.close(resolve));
  }
});

test('M14 cursor filters and processes real MongoDB transaction records', {
  skip: !MONGO_TEST_URI,
}, async () => {
  const databaseName = `m14_it_${process.pid}_${Date.now()}`;
  const parsedUri = new URL(MONGO_TEST_URI);
  parsedUri.pathname = `/${databaseName}`;
  const connection = mongoose.createConnection(parsedUri.toString(), {
    serverSelectionTimeoutMS: 5000,
  });

  try {
    await connection.asPromise();
    const Model = connection.model(
      'Transaction',
      SourceTransaction.schema,
      SourceTransaction.collection.name,
    );
    await Model.init();

    const userId = new mongoose.Types.ObjectId();
    const loanId = new mongoose.Types.ObjectId();
    const scheduleId = new mongoose.Types.ObjectId();
    const postedAt = new Date('2026-03-01T00:00:00.000Z');
    const docs = [
      {
        transactionId: 'M14-MONGO-POSTED',
        transactionType: 'Loan Repayment',
        status: 'Posted',
        amount: mongoose.Types.Decimal128.fromString('10.00'),
        relatedLoanId: loanId,
        userId,
        memberId: 'M14-MEMBER',
        createdBy: userId,
        createdByRole: 'loanOfficer',
        postedBy: userId,
        postedAt,
        referenceNumber: 'M14-MONGO-REF-POSTED',
        repaymentPosting: {
          postingId: 'M14-POSTING-1',
          amountCents: 1000,
          allocations: [{ scheduleId, amountCents: 1000 }],
        },
        repaymentReversal: { status: 'None' },
      },
      {
        transactionId: 'M14-MONGO-REVERSED',
        transactionType: 'Loan Repayment',
        status: 'Reversed',
        amount: mongoose.Types.Decimal128.fromString('5.00'),
        relatedLoanId: loanId,
        userId,
        memberId: 'M14-MEMBER',
        createdBy: userId,
        createdByRole: 'loanOfficer',
        postedBy: userId,
        postedAt: new Date('2026-02-28T23:59:59.999Z'),
        referenceNumber: 'M14-MONGO-REF-REVERSED',
        repaymentPosting: {
          postingId: 'M14-POSTING-2',
          amountCents: 500,
          allocations: [{ scheduleId, amountCents: 500 }],
        },
        repaymentReversal: {
          status: 'Approved',
          reviewedAt: new Date('2026-03-31T23:59:59.999Z'),
          reviewedBy: userId,
          reviewReason: 'Duplicate repayment',
          reversalReference: 'M14-REV-2',
        },
      },
      {
        transactionId: 'M14-MONGO-PENDING',
        transactionType: 'Loan Repayment',
        status: 'Pending',
        amount: mongoose.Types.Decimal128.fromString('20.00'),
        relatedLoanId: loanId,
        userId,
        memberId: 'M14-MEMBER',
        createdBy: userId,
        createdByRole: 'loanOfficer',
        referenceNumber: 'M14-MONGO-REF-PENDING',
      },
    ];
    await Model.collection.insertMany(docs);

    let capturedFilter;
    const report = await dcaLpatService.getCollectionActivity(
      { scope: 'dateRange', startDate: '2026-03-01', endDate: '2026-03-31' },
      {
        Transaction: {
          find(filter) {
            capturedFilter = filter;
            return Model.find(filter);
          },
        },
      },
    );

    assert.equal(report.postedCollections.transactionCount, 1);
    assert.equal(report.postedCollections.amountCents, 1000);
    assert.equal(report.approvedReversals.eventCount, 1);
    assert.equal(report.approvedReversals.amountCents, 500);
    assert.equal(report.dataQuality.exceptionCount, 0);

    const explanation = await Model.find(capturedFilter)
      .select('transactionId postedAt repaymentReversal')
      .lean()
      .explain('executionStats');
    assert.equal(explanation.executionStats.nReturned, 2);
  } finally {
    try {
      if (connection.readyState === 1) {
        await connection.dropDatabase();
      }
    } finally {
      await connection.close();
    }
  }
});
