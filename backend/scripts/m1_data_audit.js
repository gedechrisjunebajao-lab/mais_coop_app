/**
 * Read-only M1 data audit.
 *
 * Reports conditions that could block the new index, permission, or
 * transaction-integrity rules. It never writes, updates, or deletes records.
 *
 * Usage (from backend/):
 *   node scripts/m1_data_audit.js
 *
 * Requires MONGO_URI to be configured.
 */

require('dotenv').config();
const mongoose = require('mongoose');
const User = require('../src/modules/users/User');
const Loan = require('../src/modules/loans/Loan');
const Transaction = require('../src/modules/payments/Transaction');
const {
  ROLES,
} = require('../src/modules/auth/permissions');
const {
  STAFF_TRANSACTION_TYPES,
} = require('../src/modules/payments/transactionValidation');

async function duplicateGroups(model, keyFields, match = {}) {
  const rows = await model.aggregate([
    { $match: match },
    {
      $group: {
        _id: Object.fromEntries(keyFields.map((field) => [field, `$${field}`])),
        count: { $sum: 1 },
      },
    },
    { $match: { count: { $gt: 1 } } },
    { $sort: { count: -1 } },
    { $limit: 50 },
  ]);
  return rows.map((row) => ({
    keys: Object.fromEntries(
      keyFields.map((field) => [field, String(row._id[field] ?? '')]),
    ),
    count: row.count,
  }));
}

async function main() {
  if (!process.env.MONGO_URI) {
    throw new Error('MONGO_URI is required for the read-only M1 audit.');
  }

  await mongoose.connect(process.env.MONGO_URI);
  console.log(`Read-only audit database: ${mongoose.connection.name}`);

  const loanStatusCounts = await Loan.aggregate([
    { $group: { _id: '$status', count: { $sum: 1 } } },
    { $sort: { _id: 1 } },
  ]);
  console.log('\nLoan status counts:');
  for (const row of loanStatusCounts) {
    console.log(`  ${row._id}: ${row.count}`);
  }

  const unknownTypes = await Transaction.aggregate([
    {
      $match: {
        transactionType: {
          $nin: [...STAFF_TRANSACTION_TYPES, 'Loan Disbursement'],
        },
      },
    },
    { $group: { _id: '$transactionType', count: { $sum: 1 } } },
  ]);
  console.log('\nTransactions with unsupported transaction types:');
  if (unknownTypes.length === 0) {
    console.log('  none');
  } else {
    for (const row of unknownTypes) {
      console.log(`  ${row._id}: ${row.count}`);
    }
  }

  const repaymentsMissingLoan = await Transaction.countDocuments({
    transactionType: 'Loan Repayment',
    $or: [{ relatedLoanId: null }, { relatedLoanId: { $exists: false } }],
  });
  console.log(
    `\nLoan repayments missing a linked loan: ${repaymentsMissingLoan}`,
  );

  const repaymentsMissingUser = await Transaction.countDocuments({
    transactionType: {
      $in: ['Share Capital Contribution', 'Savings Deposit', 'Savings Withdrawal', 'Loan Repayment'],
    },
    userId: { $in: [null] },
  });
  console.log(`Financial transactions missing a member user: ${repaymentsMissingUser}`);

  const duplicateStaffKeys = await duplicateGroups(
    Transaction,
    ['createdBy', 'idempotencyKey'],
    { idempotencyKey: { $type: 'string' } },
  );
  const duplicateMemberKeys = await duplicateGroups(
    Transaction,
    ['userId', 'idempotencyKey'],
    { idempotencyKey: { $type: 'string' } },
  );
  console.log('\nDuplicate staff idempotency keys (createdBy, idempotencyKey):');
  if (duplicateStaffKeys.length === 0) console.log('  none');
  for (const group of duplicateStaffKeys) console.log(`  ${JSON.stringify(group)}`);
  console.log('\nDuplicate member idempotency keys (userId, idempotencyKey):');
  if (duplicateMemberKeys.length === 0) console.log('  none');
  for (const group of duplicateMemberKeys) console.log(`  ${JSON.stringify(group)}`);

  const duplicateReferences = await duplicateGroups(Transaction, ['referenceNumber']);
  console.log('\nDuplicate transaction reference numbers:');
  if (duplicateReferences.length === 0) console.log('  none');
  for (const group of duplicateReferences) console.log(`  ${JSON.stringify(group)}`);

  const unknownRoles = await User.aggregate([
    { $match: { role: { $nin: ROLES } } },
    { $group: { _id: '$role', count: { $sum: 1 } } },
  ]);
  console.log('\nUsers with roles outside the canonical role list:');
  if (unknownRoles.length === 0) console.log('  none');
  for (const row of unknownRoles) console.log(`  ${row._id}: ${row.count}`);

  const activeLoansWithoutSchedules = await Loan.aggregate([
    { $match: { status: { $in: ['Active', 'Overdue'] } } },
    {
      $lookup: {
        from: 'repaymentschedules',
        localField: '_id',
        foreignField: 'loanId',
        as: 'schedules',
      },
    },
    { $match: { schedules: { $size: 0 } } },
    { $project: { loanId: 1, status: 1 } },
    { $limit: 50 },
  ]);
  console.log('\nActive loans without a repayment schedule:');
  if (activeLoansWithoutSchedules.length === 0) {
    console.log('  none');
  } else {
    for (const loan of activeLoansWithoutSchedules) {
      console.log(`  ${loan.loanId}: ${loan.status}`);
    }
  }

  console.log('\nAudit complete. No records were modified.');
  await mongoose.disconnect();
}

main().catch(async (error) => {
  console.error(`M1 audit failed: ${error.message}`);
  try {
    await mongoose.disconnect();
  } catch (_disconnectError) {
    // Ignore disconnect failures while reporting the original error.
  }
  process.exitCode = 1;
});
