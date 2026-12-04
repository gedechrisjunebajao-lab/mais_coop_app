const mongoose = require('mongoose');

const repaymentScheduleSchema = new mongoose.Schema({
  loanId: { type: mongoose.Schema.Types.ObjectId, ref: 'Loan', required: true, index: true },
  memberId: { type: String, required: true, index: true },
  dueDate: { type: Date, required: true, index: true },
  principalAmount: { type: mongoose.Schema.Types.Decimal128, required: true },
  interestAmount: { type: mongoose.Schema.Types.Decimal128, required: true },
  totalAmortization: { type: mongoose.Schema.Types.Decimal128, required: true },
  paidAmount: { type: mongoose.Schema.Types.Decimal128, default: mongoose.Types.Decimal128.fromString('0') },
  remainingAmount: { type: mongoose.Schema.Types.Decimal128, required: true },
  paymentStatus: { type: String, enum: ['Pending', 'Paid', 'Overdue', 'Partial'], default: 'Pending' },
}, { timestamps: true });

repaymentScheduleSchema.index({ loanId: 1, dueDate: 1 }, { unique: true });

module.exports = mongoose.model('RepaymentSchedule', repaymentScheduleSchema);
