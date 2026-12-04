const mongoose = require('mongoose');
const decimal128 = { type: mongoose.Schema.Types.Decimal128, required: true, default: mongoose.Types.Decimal128.fromString('0') };

const accountSchema = new mongoose.Schema({
  userId: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true, unique: true, index: true },
  memberId: { type: String, required: true, unique: true, index: true },
  shareCapital: decimal128,
  savingsBalance: decimal128,
  availableBalance: decimal128,
  totalContributions: decimal128,
  activeLoanBalance: decimal128,
  outstandingLoanBalance: decimal128,
  totalRepayments: decimal128,
  accountStatus: { type: String, enum: ['Active', 'Inactive', 'Suspended'], default: 'Active' },
  lastTransactionAt: { type: Date, default: null },
}, { timestamps: true });

module.exports = mongoose.model('Account', accountSchema);
