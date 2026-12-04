const mongoose = require('mongoose');

const bankStatementLineSchema = new mongoose.Schema({
  bankAccountId: {
    type: mongoose.Schema.Types.ObjectId,
    ref: 'BankAccount',
    required: true,
    index: true,
  },
  statementId: {
    type: mongoose.Schema.Types.ObjectId,
    ref: 'BankStatement',
    required: true,
    index: true,
  },
  importLeaseVersion: { type: Number, required: true, min: 1 },
  lineIndex: { type: Number, required: true, min: 1 },
  transactionDate: { type: Date, required: true },
  description: { type: String, required: true, maxlength: 500 },
  reference: { type: String, default: '', maxlength: 160 },
  checkNumber: { type: String, default: '', maxlength: 80 },
  externalTransactionId: { type: String, default: '', maxlength: 160 },
  direction: { type: String, enum: ['Debit', 'Credit'], required: true },
  amountCents: { type: Number, required: true, min: 1 },
  signedAmountCents: { type: Number, required: true },
  fingerprint: { type: String, required: true, match: /^[a-f0-9]{64}$/ },
  duplicateReviewGroup: { type: String, default: '', maxlength: 64 },
}, { timestamps: true });

bankStatementLineSchema.index({ statementId: 1, lineIndex: 1 }, { unique: true });
bankStatementLineSchema.index({ statementId: 1, fingerprint: 1 });
bankStatementLineSchema.index({ bankAccountId: 1, externalTransactionId: 1 });

module.exports = mongoose.model('BankStatementLine', bankStatementLineSchema);
