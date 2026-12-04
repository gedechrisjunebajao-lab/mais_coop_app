const mongoose = require('mongoose');

const ledgerSchema = new mongoose.Schema({
  journalEntryId: { type: mongoose.Schema.Types.ObjectId, ref: 'JournalEntry', required: true, index: true },
  journalId: { type: String, required: true, index: true },
  lineIndex: { type: Number, required: true },
  lineKey: { type: String, required: true, unique: true, index: true },
  transactionId: { type: mongoose.Schema.Types.ObjectId, ref: 'Transaction', default: null, index: true },
  accountingPeriod: { type: String, required: true, index: true },
  accountCode: { type: String, required: true, index: true },
  accountName: { type: String, required: true },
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
  debitAmount: { type: mongoose.Schema.Types.Decimal128, required: true },
  creditAmount: { type: mongoose.Schema.Types.Decimal128, required: true },
  journalDate: { type: Date, required: true },
  postingDate: { type: Date, required: true, default: Date.now, index: true },
  description: { type: String, default: '' },
  preparedBy: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true },
  postedBy: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true },
  reconciledStatus: { type: String, enum: ['Pending', 'Reconciled', 'Discrepancy'], default: 'Pending' },
}, { timestamps: true });

ledgerSchema.index({ journalEntryId: 1, lineIndex: 1 }, { unique: true });
ledgerSchema.index({ accountCode: 1, postingDate: 1, createdAt: 1, _id: 1 });

module.exports = mongoose.model('GeneralLedger', ledgerSchema);
