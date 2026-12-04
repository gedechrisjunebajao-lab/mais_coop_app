const mongoose = require('mongoose');

const loanProductSchema = new mongoose.Schema({
  name: { type: String, required: true, unique: true },
  minimumAmount: { type: mongoose.Schema.Types.Decimal128, required: true },
  maximumAmount: { type: mongoose.Schema.Types.Decimal128, required: true },
  interestRate: { type: mongoose.Schema.Types.Decimal128, required: true },
  maximumTermMonths: { type: Number, required: true },
  shareCapitalMultiplier: { type: mongoose.Schema.Types.Decimal128, default: mongoose.Types.Decimal128.fromString('3') },
  eligibilityRequirements: { type: [String], default: [] },
  status: { type: String, enum: ['Active', 'Inactive'], default: 'Active' },
}, { timestamps: true });

module.exports = mongoose.model('LoanProduct', loanProductSchema);
