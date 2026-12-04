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
  LoanMonitorError,
  getLoanMonitorLoans,
  getLoanTimeline,
  safeAddCents,
} = require('../src/modules/loans/loanMonitorService');

const TEST_SECRET = 'loan-monitor-test-secret';

function d128(value) {
  return mongoose.Types.Decimal128.fromString(String(value));
}

function queryResult(value, tracker = null) {
  let max = Infinity;
  let sortSpec = null;
  const query = {
    select(fields) { if (tracker) tracker.fields = fields; return query; },
    sort(spec) { sortSpec = spec; if (tracker) tracker.sort = spec; return query; },
    limit(count) { max = count; if (tracker) tracker.limit = count; return query; },
    lean() { return query; },
    then(resolve, reject) {
      let result = Array.isArray(value) ? [...value] : value;
      if (Array.isArray(result) && sortSpec) {
        const [field, direction] = Object.entries(sortSpec)[0];
        result.sort((left, right) => direction * String(left[field]).localeCompare(String(right[field])));
      }
      if (Array.isArray(result)) result = result.slice(0, max);
      return Promise.resolve(result).then(resolve, reject);
    },
  };
  return query;
}

function loanRecord(overrides = {}) {
  return {
    _id: 'loan-object-id',
    loanId: 'LN-1',
    memberId: 'MEM-1',
    status: 'Paid',
    loanTerm: 1,
    requestedAmount: d128('100.00'),
    approvedAmount: d128('100.00'),
    releasedAmount: d128('100.00'),
    interestAmount: d128('10.00'),
    penaltyAmount: d128('0.00'),
    remainingBalance: d128('0.00'),
    monthlyAmortization: d128('110.00'),
    applicationDate: new Date('2026-01-01T00:00:00Z'),
    approvalDate: new Date('2026-01-02T00:00:00Z'),
    releaseDate: new Date('2026-01-03T00:00:00Z'),
    nextDueDate: null,
    stageHistory: [{
      status: 'Approved',
      actorId: 'actor-1',
      role: 'headAdmin',
      at: new Date('2026-01-02T10:00:00Z'),
      remarks: 'approved',
    }],
    collectionFollowUps: [],
    ...overrides,
  };
}

function dependencies({ loan = loanRecord(), loans, schedules = [], transactions = [], audits = [] } = {}) {
  return {
    Loan: {
      find: (filter) => {
        let rows = loans || [loan];
        if (filter.loanId?.$gt) rows = rows.filter((item) => item.loanId > filter.loanId.$gt);
        if (filter.memberId) rows = rows.filter((item) => item.memberId === filter.memberId);
        return queryResult(rows);
      },
      findOne: (filter) => queryResult(filter.loanId === loan.loanId ? loan : null),
    },
    RepaymentSchedule: { find: () => queryResult(schedules) },
    Transaction: { find: () => queryResult(transactions) },
    AuditLog: { find: () => queryResult(audits) },
    now: () => new Date('2026-02-01T00:00:00Z'),
  };
}

test('M15 loan list uses strict integer cents and keyset pagination', async () => {
  const deps = dependencies({
    loans: [
      loanRecord({ loanId: 'LN-1' }),
      loanRecord({ loanId: 'LN-2', memberId: 'MEM-2' }),
    ],
  });

  const firstPage = await getLoanMonitorLoans({ limit: '1' }, deps);
  assert.equal(firstPage.snapshotType, 'current');
  assert.equal(firstPage.amountUnit, 'cents');
  assert.equal(firstPage.items[0].remainingBalanceCents, 0);
  assert.equal(firstPage.items[0].requestedAmountCents, 10000);
  assert.equal(firstPage.page.hasMore, true);
  assert.ok(firstPage.page.nextCursor);

  const secondPage = await getLoanMonitorLoans({ after: firstPage.page.nextCursor }, deps);
  assert.equal(secondPage.items[0].loanId, 'LN-2');
  assert.equal(secondPage.page.hasMore, false);
  await assert.rejects(
    getLoanMonitorLoans({ asOf: '2026-01-01' }, deps),
    (error) => error instanceof LoanMonitorError && error.statusCode === 400,
  );
  await assert.rejects(
    getLoanMonitorLoans({ status: 'Paid' }, deps),
    (error) => error instanceof LoanMonitorError && error.statusCode === 400,
  );
});

test('M15 timeline correlates persisted status history and keeps repayment and reversal separate', async () => {
  const loan = loanRecord();
  const postedAt = new Date('2026-01-10T09:00:00Z');
  const reviewedAt = new Date('2026-01-11T09:00:00Z');
  const deps = dependencies({
    loan,
    schedules: [{
      _id: 'schedule-1',
      loanId: loan._id,
      dueDate: new Date('2026-01-03T00:00:00Z'),
      principalAmount: d128('100.00'),
      interestAmount: d128('10.00'),
      totalAmortization: d128('110.00'),
      paidAmount: d128('110.00'),
      remainingAmount: d128('0.00'),
      paymentStatus: 'Paid',
    }],
    transactions: [
      {
        _id: 'disbursement-object-id',
        transactionId: 'TX-DISB',
        transactionType: 'Loan Disbursement',
        amount: d128('100.00'),
        status: 'Posted',
        postedAt: new Date('2026-01-03T10:00:00Z'),
      },
      {
        _id: 'transaction-object-id',
        transactionId: 'TX-1',
        transactionType: 'Loan Repayment',
        amount: d128('100.00'),
        status: 'Reversed',
        postedAt,
        repaymentPosting: {
          postingId: 'POST-1',
          amountCents: 10000,
          allocations: [{
            amountCents: 10000,
            previousPaidAmountCents: 0,
            previousRemainingAmountCents: 10000,
            resultingPaidAmountCents: 10000,
            resultingRemainingAmountCents: 0,
          }],
          loanAfter: { status: 'Paid' },
        },
        repaymentReversal: {
          status: 'Approved',
          reviewedAt,
          reversalReference: 'REV-1',
          reviewReason: 'Duplicate payment',
        },
      },
    ],
    audits: [
      {
        auditId: 'AUD-1',
        userId: 'actor-1',
        role: 'headAdmin',
        action: 'Updated loan application status',
        previousValue: 'For Final Approval',
        newValue: 'Approved',
        reason: 'approved',
        createdAt: new Date('2026-01-02T10:00:01Z'),
      },
      {
        auditId: 'AUD-RELEASE',
        userId: 'actor-2',
        role: 'accountingOfficer',
        action: 'Released approved loan',
        previousValue: 'For Release',
        newValue: 'Active',
        createdAt: new Date('2026-01-03T10:00:01Z'),
      },
    ],
  });

  const result = await getLoanTimeline('LN-1', {}, deps);
  const statusEvent = result.timeline.events.find((event) => event.type === 'status_transition');
  const repayment = result.timeline.events.find((event) => event.type === 'repayment_posted');
  const reversal = result.timeline.events.find((event) => event.type === 'repayment_reversal_approved');
  const releaseEvents = result.timeline.events.filter((event) => event.type === 'loan_release');

  assert.equal(statusEvent.correlation, 'corroborated');
  assert.equal(statusEvent.timestampDisagreement, true);
  assert.equal(statusEvent.previousStatus, 'For Final Approval');
  assert.equal(repayment.amountCents, 10000);
  assert.equal(repayment.postingStatus, 'Posted');
  assert.equal(repayment.currentTransactionStatus, 'Reversed');
  assert.equal(reversal.amountCents, 10000);
  assert.equal(reversal.reversalReference, 'REV-1');
  assert.equal(releaseEvents.length, 1);
  assert.equal(releaseEvents[0].correlation, 'corroborated_by_loan_link');
  assert.equal(releaseEvents[0].sources.length, 2);
  assert.equal(result.currentLoan.closureEvidence.paidAt, null);
  assert.equal(result.timeline.historicalSnapshotAvailable, false);
  assert.equal(result.timeline.historyCompleteness.crossCollectionSnapshotConsistent, false);

  const paidResult = await getLoanTimeline('LN-1', {}, dependencies({
    loan,
    transactions: [{
      _id: 'transaction-paid-id',
      transactionId: 'TX-PAID',
      transactionType: 'Loan Repayment',
      amount: d128('100.00'),
      status: 'Posted',
      postedAt,
      repaymentPosting: {
        postingId: 'POST-PAID',
        amountCents: 10000,
        allocations: [{
          amountCents: 10000,
          previousPaidAmountCents: 0,
          previousRemainingAmountCents: 10000,
          resultingPaidAmountCents: 10000,
          resultingRemainingAmountCents: 0,
        }],
        loanAfter: { status: 'Paid' },
      },
      repaymentReversal: { status: 'None' },
    }],
  }));
  assert.equal(paidResult.currentLoan.closureEvidence.paidAt, postedAt.toISOString());

  const datePage = await getLoanTimeline('LN-1', {
    startDate: '2026-01-10',
    endDate: '2026-01-10',
  }, deps);
  assert.ok(datePage.timeline.events.some((event) => event.type === 'repayment_posted'));
  assert.ok(!datePage.timeline.events.some((event) => event.type === 'repayment_reversal_approved'));
  assert.ok(datePage.timeline.unfilterableEventCount > 0);
});

test('M15 exposes staging audit-only transitions without synthesizing stage history', async () => {
  const result = await getLoanTimeline('LN-1', {}, dependencies({
    loan: loanRecord({ stageHistory: [] }),
    audits: [{
      auditId: 'AUD-STAGING-1',
      userId: 'actor-1',
      role: 'loanOfficer',
      action: 'Updated loan application status',
      previousValue: 'Submitted',
      newValue: 'Under Evaluation',
      reason: '',
      createdAt: new Date('2026-01-03T10:00:00Z'),
    }],
  }));
  const event = result.timeline.events.find((item) => item.type === 'status_transition');
  assert.equal(event.correlation, 'audit_only');
  assert.equal(event.status, 'Under Evaluation');
  assert.equal(event.previousStatus, 'Submitted');
  assert.equal(event.sources[0].auditId, 'AUD-STAGING-1');
  assert.equal(result.timeline.historyCompleteness.stageHistoryPresent, false);
});

test('M15 flags ambiguous, duplicate, and conflicting lifecycle evidence', async () => {
  const duplicateEntry = {
    status: 'Approved',
    actorId: 'actor-1',
    role: 'headAdmin',
    at: new Date('2026-01-02T10:00:00Z'),
    remarks: 'approved',
  };
  const result = await getLoanTimeline('LN-1', {}, dependencies({
    loan: loanRecord({ stageHistory: [duplicateEntry, { ...duplicateEntry }] }),
    audits: [
      {
        auditId: 'AUD-DUP-1',
        userId: 'actor-1',
        role: 'headAdmin',
        action: 'Updated loan application status',
        previousValue: 'For Final Approval',
        newValue: 'Approved',
        reason: 'approved',
        createdAt: new Date('2026-01-02T10:00:01Z'),
      },
      {
        auditId: 'AUD-CONFLICT',
        userId: 'actor-1',
        role: 'headAdmin',
        action: 'Updated loan application status',
        previousValue: 'Returned for Correction',
        newValue: 'Approved',
        reason: 'different evidence',
        createdAt: new Date('2026-01-02T10:01:00Z'),
      },
    ],
  }));
  const statusEvents = result.timeline.events.filter((event) => event.type === 'status_transition');
  assert.ok(statusEvents.some((event) => event.correlation === 'duplicate'));
  assert.ok(statusEvents.some((event) => event.integrityFlag === 'status_history_correlation_ambiguous'));
  assert.ok(statusEvents.some((event) => event.integrityFlag === 'status_history_conflict'));
});

test('M15 flags missing and inconsistent repayment evidence and rejects invalid stored money', async () => {
  const missingPosting = {
    transactionId: 'TX-MISSING',
    transactionType: 'Loan Repayment',
    amount: d128('25.00'),
    status: 'Posted',
    postedAt: new Date('2026-01-10T00:00:00Z'),
    repaymentPosting: null,
  };
  const mismatchedPosting = {
    transactionId: 'TX-MISMATCH',
    transactionType: 'Loan Repayment',
    amount: d128('26.00'),
    status: 'Posted',
    postedAt: new Date('2026-01-11T00:00:00Z'),
    repaymentPosting: {
      amountCents: 2500,
      allocations: [{
        amountCents: 2500,
        previousPaidAmountCents: 0,
        previousRemainingAmountCents: 2500,
        resultingPaidAmountCents: 2500,
        resultingRemainingAmountCents: 0,
      }],
    },
  };
  const missingPostedAt = {
    transactionId: 'TX-NO-POSTED-AT',
    transactionType: 'Loan Repayment',
    amount: d128('10.00'),
    status: 'Posted',
    transactionDate: new Date('2026-01-12T00:00:00Z'),
    repaymentPosting: {
      amountCents: 1000,
      allocations: [{
        amountCents: 1000,
        previousPaidAmountCents: 0,
        previousRemainingAmountCents: 1000,
        resultingPaidAmountCents: 1000,
        resultingRemainingAmountCents: 0,
      }],
    },
  };
  const result = await getLoanTimeline('LN-1', {}, dependencies({
    transactions: [missingPosting, mismatchedPosting, missingPostedAt],
  }));
  const exceptions = result.timeline.events.filter((event) => event.type === 'repayment_posting_exception');
  assert.deepEqual(exceptions.map((event) => event.integrityFlag).sort(), [
    'repayment_posting_amount_mismatch',
    'repayment_posting_evidence_missing',
  ]);
  const untimeablePosting = result.timeline.events.find((event) => event.transactionId === 'TX-NO-POSTED-AT');
  assert.equal(untimeablePosting.type, 'repayment_posted');
  assert.equal(untimeablePosting.eventAt, null);
  assert.equal(untimeablePosting.integrityFlag, 'posted_repayment_missing_posted_at');

  await assert.rejects(
    getLoanMonitorLoans({}, dependencies({ loan: loanRecord({ remainingBalance: d128('1.001') }) })),
    (error) => error instanceof LoanMonitorError && error.statusCode === 500,
  );
  assert.throws(
    () => safeAddCents(Number.MAX_SAFE_INTEGER, 1, 'test total'),
    (error) => error instanceof LoanMonitorError && error.statusCode === 500,
  );
});

test('M15 flags reversal records without complete independent approval evidence', async () => {
  const posting = {
    amountCents: 500,
    allocations: [{
      amountCents: 500,
      previousPaidAmountCents: 0,
      previousRemainingAmountCents: 500,
      resultingPaidAmountCents: 500,
      resultingRemainingAmountCents: 0,
    }],
  };
  const result = await getLoanTimeline('LN-1', {}, dependencies({
    transactions: [
      {
        transactionId: 'TX-NOT-REVERSED',
        transactionType: 'Loan Repayment',
        amount: d128('5.00'),
        status: 'Posted',
        postedAt: new Date('2026-01-10T00:00:00Z'),
        repaymentPosting: posting,
        repaymentReversal: {
          status: 'Approved',
          reviewedAt: new Date('2026-01-11T00:00:00Z'),
          reversalReference: 'REV-WRONG-STATUS',
        },
      },
      {
        transactionId: 'TX-MISSING-REVERSAL',
        transactionType: 'Loan Repayment',
        amount: d128('5.00'),
        status: 'Reversed',
        postedAt: new Date('2026-01-12T00:00:00Z'),
        repaymentPosting: posting,
        repaymentReversal: { status: 'None' },
      },
    ],
  }));
  const reversalExceptions = result.timeline.events.filter(
    (event) => event.type === 'repayment_reversal_exception',
  );
  assert.equal(reversalExceptions.length, 2);
  assert.ok(reversalExceptions.some(
    (event) => event.integrityFlag === 'approved_reversal_evidence_inconsistent',
  ));
  assert.ok(reversalExceptions.some(
    (event) => event.integrityFlag === 'reversed_transaction_missing_approved_reversal_evidence',
  ));
});

test('M15 timeline date and page inputs fail closed', async () => {
  await assert.rejects(
    getLoanTimeline('LN-1', { startDate: '2026-02-30' }, dependencies()),
    (error) => error instanceof LoanMonitorError && error.statusCode === 400,
  );
  await assert.rejects(
    getLoanTimeline('LN-1', { asOf: '2026-01-01' }, dependencies()),
    (error) => error instanceof LoanMonitorError && error.statusCode === 400,
  );
  await assert.rejects(
    getLoanTimeline('LN-1', { page: Number.MAX_SAFE_INTEGER, limit: 100 }, dependencies()),
    (error) => error instanceof LoanMonitorError && error.statusCode === 400,
  );
});

test('M15 timeline queries are scoped to one loan and source reads are capped', async () => {
  const loan = loanRecord();
  const calls = {};
  const tracked = (name, value) => queryResult(value, calls[name] || (calls[name] = {}));
  const deps = {
    Loan: {
      findOne(filter) {
        calls.loanFilter = filter;
        return tracked('loan', loan);
      },
    },
    RepaymentSchedule: {
      find(filter) {
        calls.scheduleFilter = filter;
        return tracked('schedule', []);
      },
    },
    Transaction: {
      find(filter) {
        calls.transactionFilter = filter;
        return tracked('transaction', []);
      },
    },
    AuditLog: {
      find(filter) {
        calls.auditFilter = filter;
        return tracked('audit', []);
      },
    },
    now: () => new Date('2026-02-01T00:00:00Z'),
  };

  await getLoanTimeline('LN-1', {}, deps);
  assert.deepEqual(calls.loanFilter, { loanId: 'LN-1' });
  assert.deepEqual(calls.scheduleFilter, { loanId: loan._id });
  assert.deepEqual(calls.transactionFilter, {
    relatedLoanId: loan._id,
    transactionType: { $in: ['Loan Disbursement', 'Loan Repayment'] },
  });
  assert.deepEqual(calls.auditFilter, { relatedRecordId: 'LN-1', module: 'Loans' });
  assert.equal(calls.schedule.limit, 501);
  assert.equal(calls.transaction.limit, 501);
  assert.equal(calls.audit.limit, 501);
});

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

test('M15 routes enforce view grants and preserve normal/staging authentication separation', async () => {
  const prevSecret = process.env.JWT_SECRET;
  const prevEnv = process.env.NODE_ENV;
  const prevStaging = process.env.STAGING_ACCESS_ENABLED;
  const prevEmails = process.env.STAGING_ACCOUNT_EMAILS;
  const originals = {
    loanFind: Loan.find,
    loanFindOne: Loan.findOne,
    scheduleFind: RepaymentSchedule.find,
    transactionFind: Transaction.find,
    auditFind: AuditLog.find,
    userFindById: User.findById,
  };

  process.env.JWT_SECRET = TEST_SECRET;
  process.env.NODE_ENV = 'test';
  process.env.STAGING_ACCESS_ENABLED = 'true';
  process.env.STAGING_ACCOUNT_EMAILS = 'staging-loan@example.test';
  Loan.find = () => queryResult([]);
  Loan.findOne = () => queryResult(loanRecord());
  RepaymentSchedule.find = () => queryResult([]);
  Transaction.find = () => queryResult([]);
  AuditLog.find = () => queryResult([]);
  User.findById = async () => ({
    _id: '507f1f77bcf86cd799439011',
    userId: 'STG-LOAN',
    email: 'staging-loan@example.test',
    role: 'loanOfficer',
    accountStatus: 'Active',
  });

  const server = http.createServer(app);
  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  const baseUrl = `http://127.0.0.1:${server.address().port}`;

  try {
    const loanOfficerToken = makeToken({ sub: '507f1f77bcf86cd799439011', userId: 'LO-1', role: 'loanOfficer' });
    const headAdminToken = makeToken({ sub: '507f1f77bcf86cd799439012', userId: 'HA-1', role: 'headAdmin' });
    const cashierToken = makeToken({ sub: '507f1f77bcf86cd799439013', userId: 'CS-1', role: 'cashier' });
    const stagingToken = makeToken({
      sub: '507f1f77bcf86cd799439011',
      userId: 'STG-LOAN',
      role: 'loanOfficer',
      staging: true,
    });
    const normalUrl = `${baseUrl}/api/cooperative/m15/loan-monitor/loans`;
    const stagingUrl = `${baseUrl}/api/staging/m15/loan-monitor/loans`;
    const normalTimelineUrl = `${baseUrl}/api/cooperative/m15/loan-monitor/loans/LN-1/timeline`;
    const stagingTimelineUrl = `${baseUrl}/api/staging/m15/loan-monitor/loans/LN-1/timeline`;

    assert.equal((await fetch(normalUrl, { headers: { Authorization: `Bearer ${loanOfficerToken}` } })).status, 200);
    assert.equal((await fetch(normalUrl, { headers: { Authorization: `Bearer ${headAdminToken}` } })).status, 200);
    assert.equal((await fetch(normalUrl, { headers: { Authorization: `Bearer ${cashierToken}` } })).status, 403);
    assert.equal((await fetch(stagingUrl, { headers: { Authorization: `Bearer ${stagingToken}` } })).status, 200);
    assert.equal((await fetch(normalTimelineUrl, { headers: { Authorization: `Bearer ${loanOfficerToken}` } })).status, 200);
    assert.equal((await fetch(normalTimelineUrl, { headers: { Authorization: `Bearer ${headAdminToken}` } })).status, 200);
    assert.equal((await fetch(normalTimelineUrl, { headers: { Authorization: `Bearer ${cashierToken}` } })).status, 403);
    assert.equal((await fetch(stagingTimelineUrl, { headers: { Authorization: `Bearer ${stagingToken}` } })).status, 200);
    assert.ok([401, 403].includes(
      (await fetch(normalUrl, { headers: { Authorization: `Bearer ${stagingToken}` } })).status,
    ));
    assert.ok([401, 403].includes(
      (await fetch(stagingUrl, { headers: { Authorization: `Bearer ${loanOfficerToken}` } })).status,
    ));
  } finally {
    Loan.find = originals.loanFind;
    Loan.findOne = originals.loanFindOne;
    RepaymentSchedule.find = originals.scheduleFind;
    Transaction.find = originals.transactionFind;
    AuditLog.find = originals.auditFind;
    User.findById = originals.userFindById;
    process.env.JWT_SECRET = prevSecret;
    process.env.NODE_ENV = prevEnv;
    process.env.STAGING_ACCESS_ENABLED = prevStaging;
    process.env.STAGING_ACCOUNT_EMAILS = prevEmails;
    await new Promise((resolve) => server.close(resolve));
  }
});
