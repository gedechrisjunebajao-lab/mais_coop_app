const test = require('node:test');
const assert = require('node:assert/strict');
const {
  BankReconciliationValidationError,
  parseStatementCsv,
} = require('../src/modules/bankReconciliation/bankReconciliationValidation');

const HEADER = 'transaction_date,description,debit,credit,reference,check_number,external_transaction_id';

test('CSV import preserves identical legitimate rows for explicit duplicate review', () => {
  const csv = Buffer.from(
    `${HEADER}\n` +
    '2025-01-03,Deposit,,10.00,REF-1,,\n' +
    '2025-01-03,Deposit,,10.00,REF-1,,\n',
    'utf8',
  );
  const parsed = parseStatementCsv(csv, {
    period: '2025-01',
    openingBalance: '0.00',
    closingBalance: '20.00',
  });
  assert.equal(parsed.lines.length, 2);
  assert.equal(parsed.lines[0].duplicateReviewGroup, parsed.lines[1].duplicateReviewGroup);
});

test('CSV import rejects invalid dates and statement arithmetic', () => {
  const invalidDate = Buffer.from(`${HEADER}\n2025-02-30,Deposit,,10.00,REF-1,,\n`, 'utf8');
  assert.throws(
    () => parseStatementCsv(invalidDate, {
      period: '2025-01',
      openingBalance: '0.00',
      closingBalance: '10.00',
    }),
    BankReconciliationValidationError,
  );

  const mismatchedBalance = Buffer.from(`${HEADER}\n2025-01-03,Deposit,,10.00,REF-1,,\n`, 'utf8');
  assert.throws(
    () => parseStatementCsv(mismatchedBalance, {
      period: '2025-01',
      openingBalance: '0.00',
      closingBalance: '9.99',
    }),
    /opening balance plus credits minus debits must equal closing balance/,
  );
});

test('CSV import rejects duplicate external transaction identities', () => {
  const csv = Buffer.from(
    `${HEADER}\n` +
    '2025-01-03,Deposit,,10.00,REF-1,,EXT-1\n' +
    '2025-01-04,Deposit,,5.00,REF-2,,EXT-1\n',
    'utf8',
  );
  assert.throws(
    () => parseStatementCsv(csv, {
      period: '2025-01',
      openingBalance: '0.00',
      closingBalance: '15.00',
    }),
    /external_transaction_id is duplicated/,
  );
});
