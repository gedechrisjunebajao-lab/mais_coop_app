const test = require('node:test');
const assert = require('node:assert/strict');
const mongoose = require('mongoose');
const {
  STAFF_TRANSACTION_TYPES,
  TransactionValidationError,
  assertPostableTransaction,
  normalizeIdempotencyKey,
  parseStaffTransactionInput,
  transactionMatchesIdempotentRequest,
  validateLoanRepaymentTarget,
} = require('../src/modules/payments/transactionValidation');
const {
  ALLOWED_PAYMENT_METHODS,
} = require('../src/modules/payments/paymentMethods');
const memberDataService = require('../src/modules/cooperative/memberDataService');

const LOAN_ID = '507f1f77bcf86cd799439011';
const MEMBER_USER_ID = '507f1f77bcf86cd799439012';

function baseBody(overrides = {}) {
  return {
    transactionType: 'Savings Deposit',
    amount: '100.00',
    referenceNumber: 'REF-100',
    memberId: 'MEM-001',
    paymentMethod: 'Cash',
    ...overrides,
  };
}

function loan(overrides = {}) {
  return {
    _id: LOAN_ID,
    userId: MEMBER_USER_ID,
    memberId: 'MEM-001',
    status: 'Active',
    releasedAmount: mongoose.Types.Decimal128.fromString('1000.00'),
    remainingBalance: mongoose.Types.Decimal128.fromString('500.00'),
    releaseDate: new Date('2026-01-01'),
    ...overrides,
  };
}

test('member and staff flows share one payment-method allowlist', () => {
  assert.deepEqual(memberDataService.ALLOWED_PAYMENT_METHODS, ALLOWED_PAYMENT_METHODS);
  assert.deepEqual([...ALLOWED_PAYMENT_METHODS], [
    'Cash',
    'Bank Transfer',
    'Cooperative Check',
    'Payroll Deduction',
  ]);
});

test('staff allowlist excludes system-generated loan disbursements', () => {
  assert.deepEqual([...STAFF_TRANSACTION_TYPES], [
    'Share Capital Contribution',
    'Savings Deposit',
    'Savings Withdrawal',
    'Loan Repayment',
  ]);
  assert.throws(
    () => parseStaffTransactionInput(baseBody({ transactionType: 'Loan Disbursement' })),
    (error) => error instanceof TransactionValidationError &&
      error.statusCode === 400 &&
      /Unsupported transaction type/.test(error.message),
  );
});

test('unknown transaction type is rejected with 400', () => {
  for (const type of ['', 'Cash Gift', 'loan repayment', 'Loan Disbursements']) {
    assert.throws(
      () => parseStaffTransactionInput(baseBody({ transactionType: type })),
      (error) => error.statusCode === 400,
      `type ${JSON.stringify(type)} should be rejected`,
    );
  }
  assert.equal(
    parseStaffTransactionInput(baseBody({
      transactionType: ' Loan Repayment ',
      relatedLoanId: LOAN_ID,
    })).transactionType,
    'Loan Repayment',
  );
});

test('amounts use strict cents and reject extra precision', () => {
  const parsed = parseStaffTransactionInput(baseBody({ amount: '150.25' }));
  assert.equal(parsed.amountCents, 15025);
  for (const amount of ['0', '-1', '10.001', '1,000', 'abc', null]) {
    assert.throws(
      () => parseStaffTransactionInput(baseBody({ amount })),
      (error) => error.statusCode === 400,
    );
  }
});

test('loan repayment requires a real linked loan id', () => {
  assert.throws(
    () => parseStaffTransactionInput(baseBody({ transactionType: 'Loan Repayment' })),
    (error) => error.statusCode === 400 && /linked loan/.test(error.message),
  );
  assert.throws(
    () => parseStaffTransactionInput(baseBody({
      transactionType: 'Loan Repayment',
      relatedLoanId: 'not-an-object-id',
    })),
    (error) => error.statusCode === 400,
  );
  const parsed = parseStaffTransactionInput(baseBody({
    transactionType: 'Loan Repayment',
    relatedLoanId: LOAN_ID,
  }));
  assert.equal(parsed.relatedLoanId, LOAN_ID);
});

test('non-repayment transaction cannot carry loan linkage', () => {
  assert.throws(
    () => parseStaffTransactionInput(baseBody({ relatedLoanId: LOAN_ID })),
    (error) => error.statusCode === 400 && /only allowed for loan repayments/.test(error.message),
  );
});

test('idempotency keys are optional but must be well formed', () => {
  assert.equal(normalizeIdempotencyKey(''), '');
  assert.equal(normalizeIdempotencyKey('  '), '');
  assert.equal(normalizeIdempotencyKey('abc12345'), 'abc12345');
  for (const key of ['short', 'bad key!', 'x'.repeat(129)]) {
    assert.throws(
      () => normalizeIdempotencyKey(key),
      (error) => error.statusCode === 400 && /idempotency key/.test(error.message),
    );
  }
  assert.equal(
    parseStaffTransactionInput(baseBody({ idempotencyKey: 'key-12345678' })).idempotencyKey,
    'key-12345678',
  );
});

test('loan repayment target enforces ownership, state, release, and balance', () => {
  const amountCents = 10000;
  assert.doesNotThrow(() => validateLoanRepaymentTarget({
    loan: loan(),
    memberUserId: MEMBER_USER_ID,
    memberId: 'MEM-001',
    amountCents,
  }));

  const cases = [
    [{ loan: null }, 404],
    [{ loan: loan({ userId: '507f1f77bcf86cd799439099' }) }, 409],
    [{ loan: loan({ memberId: 'MEM-999' }) }, 409],
    [{ loan: loan({ status: 'Pending Review' }) }, 409],
    [{ loan: loan({ releaseDate: null }) }, 409],
    [{ loan: loan({ remainingBalance: mongoose.Types.Decimal128.fromString('0.00') }) }, 409],
    [{ amountCents: 60000 }, 400],
  ];
  for (const [overrides, statusCode] of cases) {
    assert.throws(
      () => validateLoanRepaymentTarget({
        loan: loan(),
        memberUserId: MEMBER_USER_ID,
        memberId: 'MEM-001',
        amountCents,
        ...overrides,
      }),
      (error) => error.statusCode === statusCode,
    );
  }

  assert.throws(
    () => validateLoanRepaymentTarget({
      loan: loan(),
      memberUserId: MEMBER_USER_ID,
      memberId: 'MEM-001',
      amountCents: 40000,
      pendingCents: 20000,
    }),
    (error) => error.statusCode === 400 && /pending/.test(error.message),
  );
});

test('idempotent replay only matches an identical payload', () => {
  const input = parseStaffTransactionInput(baseBody());
  const existing = {
    transactionType: 'Savings Deposit',
    memberId: 'MEM-001',
    amount: mongoose.Types.Decimal128.fromString('100.00'),
    paymentMethod: 'Cash',
    relatedLoanId: null,
  };
  assert.equal(transactionMatchesIdempotentRequest(existing, input), true);
  assert.equal(
    transactionMatchesIdempotentRequest(
      { ...existing, amount: mongoose.Types.Decimal128.fromString('100.01') },
      input,
    ),
    false,
  );
  assert.equal(
    transactionMatchesIdempotentRequest({ ...existing, paymentMethod: 'Bank Transfer' }, input),
    false,
  );
  assert.equal(
    transactionMatchesIdempotentRequest({ ...existing, transactionType: 'Savings Withdrawal' }, input),
    false,
  );
});

test('posting rejects unsupported types, invalid amounts, and unlinked repayments', () => {
  assert.throws(
    () => assertPostableTransaction({
      transactionType: 'Cash Gift',
      amount: mongoose.Types.Decimal128.fromString('10.00'),
    }),
    (error) => error.statusCode === 409 && /cannot be posted/.test(error.message),
  );
  assert.throws(
    () => assertPostableTransaction({
      transactionType: 'Savings Deposit',
      amount: mongoose.Types.Decimal128.fromString('0.00'),
    }),
    (error) => error.statusCode === 409,
  );
  assert.throws(
    () => assertPostableTransaction({
      transactionType: 'Loan Repayment',
      amount: mongoose.Types.Decimal128.fromString('10.00'),
      relatedLoanId: null,
    }),
    (error) => error.statusCode === 409 && /linked to an active released loan/.test(error.message),
  );
  const accepted = assertPostableTransaction({
    transactionType: 'Loan Repayment',
    amount: mongoose.Types.Decimal128.fromString('10.00'),
    relatedLoanId: LOAN_ID,
  });
  assert.deepEqual(accepted, { amountCents: 1000 });
});
