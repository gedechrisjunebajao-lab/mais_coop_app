const mongoose = require('mongoose');

const bankAccountSchema = new mongoose.Schema({
  bankAccountId: { type: String, required: true, unique: true, index: true },
  displayName: { type: String, required: true, trim: true, maxlength: 120 },
  institution: { type: String, required: true, trim: true, maxlength: 120 },
  maskedAccountNumber: {
    type: String,
    required: true,
    match: /^\*{4}\d{4}$/,
  },
  currency: { type: String, required: true, enum: ['PHP'] },
  accountCode: { type: String, required: true, trim: true, uppercase: true },
  isActive: { type: Boolean, default: true, index: true },
  createdBy: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true },
  updatedBy: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true },
  auditHistory: { type: [mongoose.Schema.Types.Mixed], default: [] },
  auditOutbox: { type: [mongoose.Schema.Types.Mixed], default: [] },
}, { timestamps: true });

bankAccountSchema.index({ accountCode: 1 }, { unique: true });

module.exports = mongoose.model('BankAccount', bankAccountSchema);
