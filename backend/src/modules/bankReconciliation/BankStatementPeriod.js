const mongoose = require('mongoose');

const bankStatementPeriodSchema = new mongoose.Schema({
  bankAccountId: {
    type: mongoose.Schema.Types.ObjectId,
    ref: 'BankAccount',
    required: true,
  },
  period: { type: String, required: true, match: /^\d{4}-(0[1-9]|1[0-2])$/ },
  currentStatementId: {
    type: mongoose.Schema.Types.ObjectId,
    ref: 'BankStatement',
    default: null,
  },
  pendingImportId: {
    type: mongoose.Schema.Types.ObjectId,
    ref: 'BankStatement',
    default: null,
  },
  leaseOwner: { type: String, default: '' },
  leaseExpiresAt: { type: Date, default: null },
  leaseVersion: { type: Number, default: 0 },
}, { timestamps: true });

bankStatementPeriodSchema.index({ bankAccountId: 1, period: 1 }, { unique: true });
bankStatementPeriodSchema.index({ leaseExpiresAt: 1 });

module.exports = mongoose.model('BankStatementPeriod', bankStatementPeriodSchema);
