const test = require('node:test');
const assert = require('node:assert/strict');
const mongoose = require('mongoose');
const Loan = require('../src/modules/loans/Loan');
const LoanProduct = require('../src/modules/loans/LoanProduct');
const RepaymentSchedule = require('../src/modules/loans/RepaymentSchedule');
const Transaction = require('../src/modules/payments/Transaction');
const { computeClaseccoLoan } = require('../src/modules/cooperative/loanComputationService');
const {
  MemberApplicationError,
  getEligibility,
  getRepayments,
  submitApplication,
  submitRepayment,
} = require('../src/modules/cooperative/memberDataService');

const productId = '507f1f77bcf86cd799439022';
const product = {
  _id: new mongoose.Types.ObjectId(productId),
  name: 'Configured product',
  minimumAmount: mongoose.Types.Decimal128.fromString('100'),
  maximumAmount: mongoose.Types.Decimal128.fromString('1000'),
  interestRate: mongoose.Types.Decimal128.fromString('0.015'),
  maximumTermMonths: 12,
};

test('CLASECCO computation matches LOAN COMPUTATION and EXAMPLE OF BILLING spreadsheets', () => {
  const longTerm = computeClaseccoLoan({
    productName: 'Long Term Loan',
    loanAmount: 150000,
    termMonths: 36,
  });
  assert.equal(longTerm.totalInterest, '54000.00');
  assert.equal(longTerm.principalPerMonth, '4166.67');
  assert.equal(longTerm.interestPerMonth, '1500.00');
  assert.equal(longTerm.totalPayablePerMonth, '5866.67');
  assert.equal(longTerm.notarialFee, '200.00');
  assert.equal(longTerm.serviceFee, '4500.00');

  const shortTerm = computeClaseccoLoan({
    productName: 'Short Term Loan',
    loanAmount: 20000,
    termMonths: 3,
  });
  assert.equal(shortTerm.totalInterest, '1800.00');
  assert.equal(shortTerm.totalPayableAmount, '21800.00');
  assert.equal(shortTerm.netAmount, '18700.00');
  assert.equal(shortTerm.loanOnlyPerQuincena, '3633.33');

  const bonus = computeClaseccoLoan({
    productName: 'Employees Benefits Loan',
    loanAmount: 15000,
    termMonths: 1,
  });
  assert.equal(bonus.upfrontInterest, true);
  assert.equal(bonus.totalInterest, '300.00');
  assert.equal(bonus.totalDeduction, '1300.00');
  assert.equal(bonus.netAmount, '13700.00');
  assert.equal(bonus.totalPayableAmount, '15000.00');
});

test('loan application enforces the active product amount and term limits', async () => {
  const originalFindOne = LoanProduct.findOne;
  const originalLoanFindOne = Loan.findOne;
  const originalCreate = Loan.create;
  let created = false;
  LoanProduct.findOne = async () => product;
  Loan.findOne = () => ({ select() { return this; }, lean: async () => null });
  Loan.create = async () => {
    created = true;
    throw new Error('Loan should not be created for an invalid amount.');
  };
  try {
    await assert.rejects(
      submitApplication(
        { _id: new mongoose.Types.ObjectId(), memberId: 'MEM-100' },
        { memberId: 'MEM-100' },
        {
          loanProductId: productId,
          requestedAmount: 99,
          loanTerm: 1,
          loanPurpose: 'Member request',
        },
      ),
      (error) => error instanceof MemberApplicationError && error.statusCode === 400,
    );
    assert.equal(created, false);

    await assert.rejects(
      submitApplication(
        { _id: new mongoose.Types.ObjectId(), memberId: 'MEM-100' },
        { memberId: 'MEM-100' },
        {
          loanProductId: productId,
          requestedAmount: 500,
          loanTerm: 13,
          loanPurpose: 'Member request',
        },
      ),
      (error) => error instanceof MemberApplicationError && error.statusCode === 400,
    );
    assert.equal(created, false);
  } finally {
    LoanProduct.findOne = originalFindOne;
    Loan.findOne = originalLoanFindOne;
    Loan.create = originalCreate;
  }
});

test('application identity, capital snapshot, computation, and status come from the server', async () => {
  const originalFindOne = LoanProduct.findOne;
  const originalLoanFindOne = Loan.findOne;
  const originalCreate = Loan.create;
  const user = {
    _id: new mongoose.Types.ObjectId(),
    memberId: 'VERIFIED-MEMBER',
    membershipStatus: 'Active',
  };
  const account = {
    memberId: 'VERIFIED-MEMBER',
    accountStatus: 'Active',
    shareCapital: mongoose.Types.Decimal128.fromString('12500.00'),
    savingsBalance: mongoose.Types.Decimal128.fromString('3500.00'),
  };
  let createdLoan;
  LoanProduct.findOne = async () => product;
  Loan.findOne = () => ({ select() { return this; }, lean: async () => null });
  Loan.create = async (payload) => {
    createdLoan = payload;
    return { toObject: () => payload };
  };
  try {
    const application = await submitApplication(user, account, {
      loanProductId: productId,
      requestedAmount: 500,
      loanTerm: 6,
      loanPurpose: 'Equipment',
      userId: 'ATTACKER-USER',
      memberId: 'ATTACKER-MEMBER',
      status: 'Approved',
      approvedAmount: 500,
      applicationDetails: {
        totalShareCapital: '999999.00',
        totalSavings: '999999.00',
      },
    });

    assert.equal(createdLoan.userId, user._id);
    assert.equal(createdLoan.memberId, 'VERIFIED-MEMBER');
    assert.equal(createdLoan.status, 'Submitted');
    assert.equal(createdLoan.requestedAmount.toString(), '500.00');
    assert.equal(createdLoan.applicationDetails.totalShareCapital, '12500.00');
    assert.equal(createdLoan.applicationDetails.totalSavings, '3500.00');
    assert.equal(createdLoan.applicationDetails.computation.totalInterest, '45.00');
    assert.equal(application.status, 'Submitted');
    assert.equal(application.productName, 'Configured product');
    assert.equal(application.loanPurpose, 'Equipment');
  } finally {
    LoanProduct.findOne = originalFindOne;
    Loan.findOne = originalLoanFindOne;
    Loan.create = originalCreate;
  }
});

test('loan application is blocked when member has an overdue loan', async () => {
  const originalLoanFindOne = Loan.findOne;
  Loan.findOne = () => ({
    select() { return this; },
    lean: async () => ({ loanId: 'LOAN-OVERDUE-1' }),
  });
  try {
    await assert.rejects(
      submitApplication(
        { _id: new mongoose.Types.ObjectId(), memberId: 'MEM-100', membershipStatus: 'Active' },
        { memberId: 'MEM-100', accountStatus: 'Active' },
        {
          loanProductId: productId,
          requestedAmount: 500,
          loanTerm: 6,
          loanPurpose: 'Medical',
        },
      ),
      (error) => error instanceof MemberApplicationError && error.statusCode === 409,
    );
  } finally {
    Loan.findOne = originalLoanFindOne;
  }
});

test('repayment queries use only the verified member and that member loans', async () => {
  const originals = {
    loanFind: Loan.find,
    scheduleFind: RepaymentSchedule.find,
    transactionFind: Transaction.find,
  };
  const userId = new mongoose.Types.ObjectId();
  const loanObjectId = new mongoose.Types.ObjectId();
  let scheduleFilter;
  let transactionFilter;
  Loan.find = (filter) => {
    assert.equal(filter.userId, userId);
    return {
      select() {
        return this;
      },
      lean: async () => [{ _id: loanObjectId, loanId: 'LOAN-MEMBER' }],
    };
  };
  RepaymentSchedule.find = (filter) => {
    scheduleFilter = filter;
    return {
      select() {
        return this;
      },
      sort() {
        return this;
      },
      lean: async () => [],
    };
  };
  Transaction.find = (filter) => {
    transactionFilter = filter;
    return {
      select() {
        return this;
      },
      sort() {
        return this;
      },
      lean: async () => [],
    };
  };
  try {
    const result = await getRepayments(userId);
    assert.deepEqual(scheduleFilter.loanId.$in, [loanObjectId]);
    assert.equal(transactionFilter.userId, userId);
    assert.equal(transactionFilter.transactionType, 'Loan Repayment');
    assert.deepEqual(result, { records: [] });
  } finally {
    Loan.find = originals.loanFind;
    RepaymentSchedule.find = originals.scheduleFind;
    Transaction.find = originals.transactionFind;
  }
});

test('member repayment data exposes persisted installment schedules', async () => {
  const originals = {
    loanFind: Loan.find,
    scheduleFind: RepaymentSchedule.find,
    transactionFind: Transaction.find,
  };
  const userId = new mongoose.Types.ObjectId();
  const loanObjectId = new mongoose.Types.ObjectId();
  Loan.find = () => ({
    select() {
      return this;
    },
    lean: async () => [{
      _id: loanObjectId,
      loanId: 'LOAN-RELEASED',
      releasedAmount: mongoose.Types.Decimal128.fromString('100.01'),
      remainingBalance: mongoose.Types.Decimal128.fromString('100.01'),
      loanTerm: 3,
    }],
  });
  RepaymentSchedule.find = () => ({
    select() {
      return this;
    },
    sort() {
      return this;
    },
    lean: async () => [
      ['2030-02-28T12:00:00.000Z', '33.33'],
      ['2030-03-31T12:00:00.000Z', '33.33'],
      ['2030-04-30T12:00:00.000Z', '33.35'],
    ].map(([date, amount]) => ({
      _id: new mongoose.Types.ObjectId(),
      loanId: loanObjectId,
      dueDate: new Date(date),
      principalAmount: mongoose.Types.Decimal128.fromString(amount),
      interestAmount: mongoose.Types.Decimal128.fromString('0.00'),
      totalAmortization: mongoose.Types.Decimal128.fromString(amount),
      paidAmount: mongoose.Types.Decimal128.fromString('0.00'),
      remainingAmount: mongoose.Types.Decimal128.fromString(amount),
      paymentStatus: 'Pending',
    })),
  });
  Transaction.find = () => ({
    select() {
      return this;
    },
    sort() {
      return this;
    },
    lean: async () => [],
  });
  try {
    const result = await getRepayments(userId);
    assert.equal(result.records.length, 3);
    const firstInstallment = result.records.find((record) => record.installmentNumber === 1);
    assert.equal(firstInstallment.type, 'schedule');
    assert.equal(firstInstallment.loanId, 'LOAN-RELEASED');
    assert.equal(firstInstallment.amount, 33.33);
    assert.equal(firstInstallment.interestAmount, 0);
    assert.equal(firstInstallment.originalLoanAmount, 100.01);
    assert.equal(firstInstallment.loanRemainingBalance, 100.01);
    assert.equal(firstInstallment.totalRepaymentAmount, 100.01);
    assert.equal(firstInstallment.installmentCount, 3);
    assert.equal(firstInstallment.status, 'Pending');
  } finally {
    Loan.find = originals.loanFind;
    RepaymentSchedule.find = originals.scheduleFind;
    Transaction.find = originals.transactionFind;
  }
});

test('repayment submission enforces strict cents, payment allowlist, pending cap, and idempotency', async () => {
  const originals = {
    loanFindOne: Loan.findOne,
    txFindOne: Transaction.findOne,
    txFind: Transaction.find,
    txCreate: Transaction.create,
  };
  const user = {
    _id: new mongoose.Types.ObjectId(),
    memberId: 'MEM-100',
    membershipStatus: 'Active',
  };
  const account = { memberId: 'MEM-100', accountStatus: 'Active' };
  const loanObjectId = new mongoose.Types.ObjectId();
  const activeLoan = {
    _id: loanObjectId,
    loanId: 'LOAN-ACTIVE-1',
    userId: user._id,
    memberId: 'MEM-100',
    releasedAmount: mongoose.Types.Decimal128.fromString('1000.00'),
    remainingBalance: mongoose.Types.Decimal128.fromString('500.00'),
    releaseDate: new Date('2026-01-01'),
    status: 'Active',
  };

  Loan.findOne = async () => activeLoan;
  Transaction.findOne = async () => null;
  Transaction.find = () => ({
    select() { return this; },
    lean: async () => [{ amount: mongoose.Types.Decimal128.fromString('300.00') }],
  });
  Transaction.create = async (payload) => payload;

  try {
    // Reject > 2 decimal places
    await assert.rejects(
      submitRepayment(user, account, {
        loanId: 'LOAN-ACTIVE-1',
        amount: '100.123',
        paymentMethod: 'Cash',
      }),
      (e) => e instanceof MemberApplicationError && e.statusCode === 400,
    );

    // Reject disallowed payment method
    await assert.rejects(
      submitRepayment(user, account, {
        loanId: 'LOAN-ACTIVE-1',
        amount: 100,
        paymentMethod: 'CryptoBypass',
      }),
      (e) => e instanceof MemberApplicationError && e.statusCode === 400,
    );

    // Reject exceeding remaining payable after pending repayments (500 - 300 = 200 max)
    await assert.rejects(
      submitRepayment(user, account, {
        loanId: 'LOAN-ACTIVE-1',
        amount: 250,
        paymentMethod: 'Cash',
        idempotencyKey: 'key_12345678',
      }),
      (e) => e instanceof MemberApplicationError && e.statusCode === 400,
    );

    // Accept valid amount <= remaining payable
    const ok = await submitRepayment(user, account, {
      loanId: 'LOAN-ACTIVE-1',
      amount: 200,
      paymentMethod: 'Bank Transfer',
      idempotencyKey: 'key_12345678',
    });
    assert.equal(ok.amount, 200);
    assert.equal(ok.status, 'Pending');

    // Replay with matching idempotencyKey returns existing transaction without creating duplicate
    Transaction.findOne = async () => ({
      transactionId: 'TXN-EXISTING',
      referenceNumber: 'RCP-EXISTING',
      relatedLoanId: loanObjectId,
      amount: mongoose.Types.Decimal128.fromString('200.00'),
      paymentMethod: 'Bank Transfer',
      status: 'Pending',
    });
    const replayed = await submitRepayment(user, account, {
      loanId: 'LOAN-ACTIVE-1',
      amount: 200,
      paymentMethod: 'Bank Transfer',
      idempotencyKey: 'key_12345678',
    });
    assert.equal(replayed.id, 'TXN-EXISTING');
    assert.equal(replayed.idempotentReplay, true);

    // Mismatched payload on same idempotencyKey returns 409 conflict
    await assert.rejects(
      submitRepayment(user, account, {
        loanId: 'LOAN-ACTIVE-1',
        amount: 100,
        paymentMethod: 'Bank Transfer',
        idempotencyKey: 'key_12345678',
      }),
      (e) => e instanceof MemberApplicationError && e.statusCode === 409,
    );
  } finally {
    Loan.findOne = originals.loanFindOne;
    Transaction.findOne = originals.txFindOne;
    Transaction.find = originals.txFind;
    Transaction.create = originals.txCreate;
  }
});

test('eligibility evaluates CLASECCO 2026 rules while preserving product requirements', async () => {
  const originalFind = LoanProduct.find;
  const originalLoanFindOne = Loan.findOne;
  LoanProduct.find = () => ({
    select() { return this; },
    sort() { return this; },
    lean: async () => [{
      name: 'Short Term Loan',
      eligibilityRequirements: ['Active membership', 'Savings >= ₱2,000.00'],
    }],
  });
  Loan.findOne = () => ({ select() { return this; }, lean: async () => null });
  try {
    const notEligible = await getEligibility(
      { _id: new mongoose.Types.ObjectId(), memberId: 'MEM-100', membershipStatus: 'Active' },
      {
        memberId: 'MEM-100',
        accountStatus: 'Active',
        shareCapital: mongoose.Types.Decimal128.fromString('500'),
        savingsBalance: mongoose.Types.Decimal128.fromString('1000'),
        outstandingLoanBalance: mongoose.Types.Decimal128.fromString('0'),
      },
    );
    assert.equal(notEligible.status, 'Not Eligible');
    assert.equal(notEligible.eligible, false);

    const eligible = await getEligibility(
      { _id: new mongoose.Types.ObjectId(), memberId: 'MEM-100', membershipStatus: 'Active' },
      {
        memberId: 'MEM-100',
        accountStatus: 'Active',
        shareCapital: mongoose.Types.Decimal128.fromString('5000'),
        savingsBalance: mongoose.Types.Decimal128.fromString('2500'),
        outstandingLoanBalance: mongoose.Types.Decimal128.fromString('0'),
      },
    );
    assert.equal(eligible.status, 'Eligible');
    assert.equal(eligible.eligible, true);
    assert.deepEqual(eligible.productRequirements, [{
      productName: 'Short Term Loan',
      requirements: ['Active membership', 'Savings >= ₱2,000.00'],
    }]);
  } finally {
    LoanProduct.find = originalFind;
    Loan.findOne = originalLoanFindOne;
  }
});
