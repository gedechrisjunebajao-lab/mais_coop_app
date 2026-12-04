const mongoose = require('mongoose');

const money = {
  type: mongoose.Schema.Types.Decimal128,
  required: true,
  default: mongoose.Types.Decimal128.fromString('0.00'),
};

const journalLineSchema = new mongoose.Schema({
  lineIndex: { type: Number, required: true },
  accountCode: { type: String, required: true, trim: true, uppercase: true },
  accountName: { type: String, required: true, trim: true },
  accountType: {
    type: String,
    enum: ['Asset', 'Liability', 'Equity', 'Income', 'Expense'],
    required: true,
  },
  normalBalance: {
    type: String,
    enum: ['Debit', 'Credit'],
    required: true,
  },
  debitAmount: money,
  creditAmount: money,
});

const stageHistorySchema = new mongoose.Schema({
  status: { type: String, required: true },
  actorId: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true },
  role: { type: String, required: true },
  at: { type: Date, default: Date.now },
  remarks: { type: String, default: '' },
});

const journalEntrySchema = new mongoose.Schema({
  journalNumber: { type: String, required: true, unique: true, index: true },
  journalDate: { type: Date, required: true, default: Date.now },
  accountingPeriod: { type: String, required: true, index: true }, // e.g., '2026-03'
  description: { type: String, required: true, trim: true },
  sourceTransactionId: { type: mongoose.Schema.Types.ObjectId, ref: 'Transaction', default: null, index: true },
  idempotencyKey: { type: String, default: undefined },
  postIdempotencyKey: { type: String, default: undefined },
  status: {
    type: String,
    enum: ['Draft', 'For Verification', 'Verified', 'For Approval', 'Approved', 'Posted', 'Reversed'],
    default: 'Draft',
    index: true,
  },
  lines: [journalLineSchema],
  totalDebit: money,
  totalCredit: money,
  preparedBy: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true },
  verifiedBy: { type: mongoose.Schema.Types.ObjectId, ref: 'User', default: null },
  approvedBy: { type: mongoose.Schema.Types.ObjectId, ref: 'User', default: null },
  postedBy: { type: mongoose.Schema.Types.ObjectId, ref: 'User', default: null },
  postedAt: { type: Date, default: null },
  stageHistory: [stageHistorySchema],
}, { timestamps: true });

journalEntrySchema.index({ accountingPeriod: 1, status: 1 });
journalEntrySchema.index(
  { preparedBy: 1, idempotencyKey: 1 },
  {
    unique: true,
    partialFilterExpression: {
      idempotencyKey: { $type: 'string' },
    },
  },
);

module.exports = mongoose.model('JournalEntry', journalEntrySchema);
