const mongoose = require('mongoose');

const bankStatementSchema = new mongoose.Schema({
  bankAccountId: {
    type: mongoose.Schema.Types.ObjectId,
    ref: 'BankAccount',
    required: true,
    index: true,
  },
  period: { type: String, required: true, match: /^\d{4}-(0[1-9]|1[0-2])$/ },
  revision: { type: Number, required: true, min: 1 },
  supersedesStatementId: {
    type: mongoose.Schema.Types.ObjectId,
    ref: 'BankStatement',
    default: null,
  },
  status: {
    type: String,
    enum: ['Staging', 'ReadyToCommit', 'Accepted', 'Failed'],
    required: true,
    default: 'Staging',
    index: true,
  },
  fileName: { type: String, required: true, maxlength: 180 },
  idempotencyKey: { type: String, required: true, maxlength: 128 },
  importLeaseVersion: { type: Number, required: true, min: 1 },
  fileSha256: { type: String, required: true, match: /^[a-f0-9]{64}$/ },
  canonicalFingerprint: { type: String, required: true, match: /^[a-f0-9]{64}$/ },
  lineCount: { type: Number, required: true, min: 1 },
  openingBalanceCents: { type: Number, required: true },
  closingBalanceCents: { type: Number, required: true },
  totalDebitsCents: { type: Number, required: true, min: 0 },
  totalCreditsCents: { type: Number, required: true, min: 0 },
  uploadedBy: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true },
  supersededBy: {
    type: mongoose.Schema.Types.ObjectId,
    ref: 'BankStatement',
    default: null,
  },
  correctionReason: { type: String, default: '', maxlength: 1000 },
  failureReason: { type: String, default: '', maxlength: 1000 },
  committedAt: { type: Date, default: null },
  auditHistory: { type: [mongoose.Schema.Types.Mixed], default: [] },
  auditOutbox: { type: [mongoose.Schema.Types.Mixed], default: [] },
  cleanedAt: { type: Date, default: null },
}, { timestamps: true });

bankStatementSchema.index({ bankAccountId: 1, period: 1, revision: 1 }, { unique: true });
bankStatementSchema.index({ bankAccountId: 1, idempotencyKey: 1 }, { unique: true });
bankStatementSchema.index({ bankAccountId: 1, canonicalFingerprint: 1 });
bankStatementSchema.index({ status: 1, updatedAt: 1 });

module.exports = mongoose.model('BankStatement', bankStatementSchema);
