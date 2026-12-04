const test = require('node:test');
const assert = require('node:assert/strict');
const mongoose = require('mongoose');

const sourceModels = [
  require('../src/modules/users/User'),
  require('../src/modules/users/Account'),
  require('../src/modules/loans/Loan'),
  require('../src/modules/loans/RepaymentSchedule'),
  require('../src/modules/payments/Transaction'),
  require('../src/modules/audit/AuditLog'),
];
const { transactionSupport } = require('../src/modules/bankReconciliation/common');
const loanRepaymentService = require('../src/modules/loans/loanRepaymentService');

const REPLICA_SET_URI = process.env.M11_TEST_REPLICA_SET_URI;
const STANDALONE_URI = process.env.M11_TEST_STANDALONE_URI;

function isolatedUri(baseUri, databaseName) {
  const parsed = new URL(baseUri);
  parsed.pathname = `/${databaseName}`;
  return parsed.toString();
}

function connectModels(uri, databaseName) {
  const connection = mongoose.createConnection(isolatedUri(uri, databaseName), {
    serverSelectionTimeoutMS: 5000,
  });
  const dependencies = { mongoose: connection };
  for (const source of sourceModels) {
    dependencies[source.modelName] = connection.model(
      source.modelName,
      source.schema,
      source.collection.name,
    );
  }
  let nowMs = Date.parse('2026-12-01T00:00:00.000Z');
  dependencies.now = () => {
    nowMs += 1000;
    return new Date(nowMs);
  };
  return { connection, dependencies };
}

async function initializeModels(dependencies) {
  await Promise.all(Object.values(dependencies)
    .filter((model) => model && typeof model.init === 'function')
    .map((model) => model.init()));
}

async function createMemberAndLoan(dependencies, {
  loanId = 'M11-LOAN-001',
  amount = '3.30',
  scheduleAmounts = [
    { principal: '1.00', interest: '0.10' },
    { principal: '2.00', interest: '0.20' },
  ],
} = {}) {
  const member = await dependencies.User.create({
    userId: `MEM-${loanId}`,
    memberId: `MEMBER-${loanId}`,
    firstName: 'M11',
    lastName: 'Member',
    email: `${loanId.toLowerCase()}@example.test`,
    passwordHash: 'not-used-by-integration-test',
    role: 'member',
    membershipStatus: 'Active',
    accountStatus: 'Active',
  });
  const loan = await dependencies.Loan.create({
    loanId,
    userId: member._id,
    memberId: member.memberId,
    releasedAmount: mongoose.Types.Decimal128.fromString(amount),
    remainingBalance: mongoose.Types.Decimal128.fromString(amount),
    releaseDate: new Date('2026-11-01T00:00:00.000Z'),
    nextDueDate: new Date('2026-12-01T00:00:00.000Z'),
    status: 'Active',
  });
  const account = await dependencies.Account.create({
    userId: member._id,
    memberId: member.memberId,
    shareCapital: mongoose.Types.Decimal128.fromString('250.00'),
    savingsBalance: mongoose.Types.Decimal128.fromString('600.00'),
    activeLoanBalance: mongoose.Types.Decimal128.fromString(amount),
    outstandingLoanBalance: mongoose.Types.Decimal128.fromString(amount),
    totalRepayments: mongoose.Types.Decimal128.fromString('0.00'),
    accountStatus: 'Active',
  });
  const scheduleDocs = [];
  let dueDate = new Date('2026-12-01T00:00:00.000Z');
  for (const [index, item] of scheduleAmounts.entries()) {
    const principal = mongoose.Types.Decimal128.fromString(item.principal);
    const interest = mongoose.Types.Decimal128.fromString(item.interest);
    const total = (Number(item.principal) + Number(item.interest)).toFixed(2);
    scheduleDocs.push({
      loanId: loan._id,
      memberId: member.memberId,
      dueDate,
      principalAmount: principal,
      interestAmount: interest,
      totalAmortization: mongoose.Types.Decimal128.fromString(total),
      paidAmount: mongoose.Types.Decimal128.fromString('0.00'),
      remainingAmount: mongoose.Types.Decimal128.fromString(total),
      paymentStatus: 'Pending',
    });
    dueDate = new Date(Date.UTC(2027, 0 + index, 1));
  }
  const schedules = await dependencies.RepaymentSchedule.create(scheduleDocs);
  const staffActorId = new mongoose.Types.ObjectId();
  const cashierActorId = new mongoose.Types.ObjectId();
  const accountingActorId = new mongoose.Types.ObjectId();
  return {
    member,
    loan,
    account,
    schedules,
    loanOfficer: {
      sub: staffActorId.toString(),
      userId: 'LO-M11-TEST',
      role: 'loanOfficer',
    },
    cashier: {
      sub: cashierActorId.toString(),
      userId: 'CASH-M11-TEST',
      role: 'cashier',
    },
    accountingOfficer: {
      sub: accountingActorId.toString(),
      userId: 'AO-M11-TEST',
      role: 'accountingOfficer',
    },
  };
}

async function makePendingTransaction(dependencies, party, {
  transactionId,
  amount,
  createdBy,
  idempotencyKey,
  status = 'Pending',
}) {
  return dependencies.Transaction.create({
    transactionId,
    referenceNumber: `REF-${transactionId}`,
    userId: party.member._id,
    memberId: party.member.memberId,
    transactionType: 'Loan Repayment',
    amount: mongoose.Types.Decimal128.fromString(amount),
    paymentMethod: 'Bank Transfer',
    relatedLoanId: party.loan._id,
    createdBy: createdBy || party.member._id,
    createdByRole: createdBy ? 'loanOfficer' : 'member',
    idempotencyKey,
    status,
  });
}

test('M11 posting and reversal are atomic and idempotent on a replica set', {
  skip: !REPLICA_SET_URI,
}, async () => {
  const databaseName = `m11_replica_${process.pid}_${Date.now()}`;
  const { connection, dependencies } = connectModels(REPLICA_SET_URI, databaseName);
  try {
    await connection.asPromise();
    await initializeModels(dependencies);
    assert.equal(await transactionSupport({ mongoose: connection }), true);
    const party = await createMemberAndLoan(dependencies);
    const staffInput = {
      transactionType: 'Loan Repayment',
      amountCents: 150,
      amount: '1.50',
      referenceNumber: 'M11-STAFF-REF-001',
      memberId: party.member.memberId,
      paymentMethod: 'Bank Transfer',
      relatedLoanId: String(party.loan._id),
      category: 'Loan',
      description: 'M11 integration repayment',
      idempotencyKey: 'm11-staff-key-0001',
    };
    const entryAttempts = await Promise.all([
      loanRepaymentService.createPendingStaffRepayment(staffInput, party.loanOfficer, dependencies),
      loanRepaymentService.createPendingStaffRepayment(staffInput, party.loanOfficer, dependencies),
    ]);
    assert.equal(entryAttempts.filter((result) => result.idempotentReplay).length, 1);
    const entry = entryAttempts[0];
    await assert.rejects(
      loanRepaymentService.createPendingStaffRepayment({
        ...staffInput,
        description: 'Different payload using the same idempotency key.',
      }, party.loanOfficer, dependencies),
      (error) => error.statusCode === 409,
    );
    await assert.rejects(
      loanRepaymentService.createPendingStaffRepayment({
        ...staffInput,
        referenceNumber: 'M11-STAFF-REF-001',
        idempotencyKey: 'm11-staff-key-0002',
      }, party.loanOfficer, dependencies),
      (error) => error.statusCode === 409,
    );
    await makePendingTransaction(dependencies, party, {
      transactionId: 'M11-MEMBER-KEY-COLLISION',
      amount: '0.10',
      idempotencyKey: 'm11-member-key-collision',
      status: 'Cancelled',
    });
    await assert.rejects(
      loanRepaymentService.createPendingStaffRepayment({
        ...staffInput,
        referenceNumber: 'M11-STAFF-REF-003',
        idempotencyKey: 'm11-member-key-collision',
      }, party.loanOfficer, dependencies),
      (error) => error.statusCode === 409,
    );

    const concurrentPosts = await Promise.all([
      loanRepaymentService.postLoanRepayment(
        entry.transaction.transactionId,
        party.cashier,
        dependencies,
      ),
      loanRepaymentService.postLoanRepayment(
        entry.transaction.transactionId,
        party.cashier,
        dependencies,
      ),
    ]);
    assert.equal(concurrentPosts.filter((result) => result.idempotentReplay).length, 1);
    assert.deepEqual(
      concurrentPosts[0].transaction.repaymentPosting.allocations.map((item) => item.amountCents),
      [110, 40],
    );

    const postedLoan = await dependencies.Loan.findById(party.loan._id).lean();
    const postedAccount = await dependencies.Account.findById(party.account._id).lean();
    const postedSchedules = await dependencies.RepaymentSchedule.find({ loanId: party.loan._id })
      .sort({ dueDate: 1 }).lean();
    assert.equal(postedLoan.remainingBalance.toString(), '1.80');
    assert.equal(postedSchedules[0].paymentStatus, 'Paid');
    assert.equal(postedSchedules[1].paidAmount.toString(), '0.40');
    assert.equal(postedSchedules[1].remainingAmount.toString(), '1.80');
    assert.equal(postedLoan.nextDueDate.toISOString(), postedSchedules[1].dueDate.toISOString());
    assert.equal(postedAccount.activeLoanBalance.toString(), '1.80');
    assert.equal(postedAccount.outstandingLoanBalance.toString(), '1.80');
    assert.equal(postedAccount.totalRepayments.toString(), '1.50');
    assert.equal(postedAccount.savingsBalance.toString(), '600.00');
    assert.equal(postedAccount.shareCapital.toString(), '250.00');

    const reversalRequests = await Promise.all([
      loanRepaymentService.requestRepaymentReversal({
        transactionId: entry.transaction.transactionId,
        idempotencyKey: 'm11-reversal-key-001',
        reason: 'Correct an incorrectly entered repayment.',
        actor: party.cashier,
      }, dependencies),
      loanRepaymentService.requestRepaymentReversal({
        transactionId: entry.transaction.transactionId,
        idempotencyKey: 'm11-reversal-key-001',
        reason: 'Correct an incorrectly entered repayment.',
        actor: party.cashier,
      }, dependencies),
    ]);
    assert.equal(reversalRequests.filter((result) => result.idempotentReplay).length, 1);
    const reversalReviews = await Promise.all([
      loanRepaymentService.reviewRepaymentReversal({
        transactionId: entry.transaction.transactionId,
        action: 'approve',
        reason: 'Verified entry error.',
        actor: party.accountingOfficer,
      }, dependencies),
      loanRepaymentService.reviewRepaymentReversal({
        transactionId: entry.transaction.transactionId,
        action: 'approve',
        reason: 'Verified entry error.',
        actor: party.accountingOfficer,
      }, dependencies),
    ]);
    assert.equal(reversalReviews.filter((result) => result.idempotentReplay).length, 1);
    const reversed = reversalReviews[0];
    assert.equal(reversed.transaction.status, 'Reversed');
    assert.ok(reversed.transaction.repaymentReversal.reversalReference);
    const restoredLoan = await dependencies.Loan.findById(party.loan._id).lean();
    const restoredAccount = await dependencies.Account.findById(party.account._id).lean();
    const restoredSchedules = await dependencies.RepaymentSchedule.find({ loanId: party.loan._id })
      .sort({ dueDate: 1 }).lean();
    assert.equal(restoredLoan.remainingBalance.toString(), '3.30');
    assert.equal(restoredLoan.status, 'Active');
    assert.equal(restoredSchedules[0].remainingAmount.toString(), '1.10');
    assert.equal(restoredSchedules[0].paymentStatus, 'Pending');
    assert.equal(restoredSchedules[1].remainingAmount.toString(), '2.20');
    assert.equal(restoredAccount.activeLoanBalance.toString(), '3.30');
    assert.equal(restoredAccount.outstandingLoanBalance.toString(), '3.30');
    assert.equal(restoredAccount.totalRepayments.toString(), '0.00');

    const rollbackEntry = await makePendingTransaction(dependencies, party, {
      transactionId: 'M11-ROLLBACK-001',
      amount: '1.00',
    });
    const failingAudit = {
      create: async () => {
        throw new Error('injected audit failure');
      },
    };
    await assert.rejects(
      loanRepaymentService.postLoanRepayment(
        rollbackEntry.transactionId,
        party.cashier,
        { ...dependencies, AuditLog: failingAudit },
      ),
      /injected audit failure/,
    );
    const afterRollback = await dependencies.Transaction.findById(rollbackEntry._id).lean();
    const loanAfterRollback = await dependencies.Loan.findById(party.loan._id).lean();
    const accountAfterRollback = await dependencies.Account.findById(party.account._id).lean();
    assert.equal(afterRollback.status, 'Pending');
    assert.equal(loanAfterRollback.remainingBalance.toString(), '3.30');
    assert.equal(accountAfterRollback.totalRepayments.toString(), '0.00');
    const schedulesAfterRollback = await dependencies.RepaymentSchedule.find({ loanId: party.loan._id })
      .sort({ dueDate: 1 }).lean();
    assert.equal(schedulesAfterRollback[0].remainingAmount.toString(), '1.10');
    assert.equal(schedulesAfterRollback[1].remainingAmount.toString(), '2.20');
    await dependencies.Transaction.updateOne(
      { _id: rollbackEntry._id },
      { $set: { status: 'Cancelled' } },
    );

    const finalizedEntry = await makePendingTransaction(dependencies, party, {
      transactionId: 'M11-FINAL-001',
      amount: '3.30',
    });
    const finalized = await loanRepaymentService.postLoanRepayment(
      finalizedEntry.transactionId,
      party.cashier,
      dependencies,
    );
    assert.equal(finalized.transaction.status, 'Posted');
    const fullyPaidLoan = await dependencies.Loan.findById(party.loan._id).lean();
    assert.equal(fullyPaidLoan.status, 'Paid');
    assert.equal(fullyPaidLoan.remainingBalance.toString(), '0.00');
    assert.equal(fullyPaidLoan.nextDueDate, null);

    const laterParty = await createMemberAndLoan(dependencies, {
      loanId: 'M11-LOAN-LATER',
      amount: '2.00',
      scheduleAmounts: [
        { principal: '1.00', interest: '0.00' },
        { principal: '1.00', interest: '0.00' },
      ],
    });
    const first = await makePendingTransaction(dependencies, laterParty, {
      transactionId: 'M11-LATER-FIRST',
      amount: '1.00',
    });
    await loanRepaymentService.postLoanRepayment(first.transactionId, laterParty.cashier, dependencies);
    const second = await makePendingTransaction(dependencies, laterParty, {
      transactionId: 'M11-LATER-SECOND',
      amount: '0.50',
    });
    await loanRepaymentService.postLoanRepayment(second.transactionId, laterParty.cashier, dependencies);
    await loanRepaymentService.requestRepaymentReversal({
      transactionId: first.transactionId,
      idempotencyKey: 'm11-later-reversal-001',
      reason: 'Unsafe after a later repayment.',
      actor: laterParty.cashier,
    }, dependencies);
    await assert.rejects(
      loanRepaymentService.reviewRepaymentReversal({
        transactionId: first.transactionId,
        action: 'approve',
        reason: 'Cannot unwind later allocations.',
        actor: laterParty.accountingOfficer,
      }, dependencies),
      (error) => error.statusCode === 409,
    );
    const firstAfterRejectedReview = await dependencies.Transaction.findById(first._id).lean();
    assert.equal(firstAfterRejectedReview.status, 'Posted');
    assert.equal(firstAfterRejectedReview.repaymentReversal.status, 'Requested');
  } finally {
    try {
      if (connection.readyState === 1) await connection.dropDatabase();
    } finally {
      await connection.close();
    }
  }
});

test('M11 fails closed on standalone MongoDB before financial writes', {
  skip: !STANDALONE_URI,
}, async () => {
  const databaseName = `m11_standalone_${process.pid}_${Date.now()}`;
  const { connection, dependencies } = connectModels(STANDALONE_URI, databaseName);
  try {
    await connection.asPromise();
    await initializeModels(dependencies);
    assert.equal(await transactionSupport({ mongoose: connection }), false);
    const party = await createMemberAndLoan(dependencies);
    const entry = await makePendingTransaction(dependencies, party, {
      transactionId: 'M11-STANDALONE-PENDING',
      amount: '1.00',
    });
    await assert.rejects(
      loanRepaymentService.postLoanRepayment(entry.transactionId, party.cashier, dependencies),
      (error) => error.statusCode === 503,
    );
    const unchangedTransaction = await dependencies.Transaction.findById(entry._id).lean();
    const unchangedLoan = await dependencies.Loan.findById(party.loan._id).lean();
    const unchangedAccount = await dependencies.Account.findById(party.account._id).lean();
    assert.equal(unchangedTransaction.status, 'Pending');
    assert.equal(unchangedLoan.remainingBalance.toString(), '3.30');
    assert.equal(unchangedAccount.totalRepayments.toString(), '0.00');
  } finally {
    try {
      if (connection.readyState === 1) await connection.dropDatabase();
    } finally {
      await connection.close();
    }
  }
});
