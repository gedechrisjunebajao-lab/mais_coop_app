const mongoose = require('mongoose');

const chartOfAccountSchema = new mongoose.Schema({
  accountCode: { type: String, required: true, unique: true, index: true, trim: true, uppercase: true },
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
  isActive: { type: Boolean, default: true },
  description: { type: String, default: '', trim: true },
  createdBy: { type: mongoose.Schema.Types.ObjectId, ref: 'User', default: null },
  updatedBy: { type: mongoose.Schema.Types.ObjectId, ref: 'User', default: null },
}, { timestamps: true });

module.exports = mongoose.model('ChartOfAccount', chartOfAccountSchema);
