const mongoose = require('mongoose');

const bankReconciliationCaseSchema = new mongoose.Schema({
  bankAccountId: {
    type: mongoose.Schema.Types.ObjectId,
    ref: 'BankAccount',
    required: true,
  },
  period: { type: String, required: true, match: /^\d{4}-(0[1-9]|1[0-2])$/ },
  currentRunId: {
    type: mongoose.Schema.Types.ObjectId,
    ref: 'BankReconciliationRun',
    default: null,
  },
  revision: { type: Number, default: 0, min: 0 },
  committedSequence: { type: Number, default: 0, min: 0 },
  leaseOwner: { type: String, default: '' },
  leaseExpiresAt: { type: Date, default: null },
  leaseVersion: { type: Number, default: 0 },
}, { timestamps: true });

bankReconciliationCaseSchema.index({ bankAccountId: 1, period: 1 }, { unique: true });
bankReconciliationCaseSchema.index({ leaseExpiresAt: 1 });

module.exports = mongoose.model('BankReconciliationCase', bankReconciliationCaseSchema);
