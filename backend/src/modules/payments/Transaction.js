const mongoose = require('mongoose');

const repaymentAllocationSchema = new mongoose.Schema({
  scheduleId: {
    type: mongoose.Schema.Types.ObjectId,
    ref: 'RepaymentSchedule',
    required: true,
  },
  dueDate: { type: Date, required: true },
  amountCents: { type: Number, required: true, min: 1 },
  previousPaidAmountCents: { type: Number, required: true, min: 0 },
  previousRemainingAmountCents: { type: Number, required: true, min: 0 },
  previousPaymentStatus: {
    type: String,
    enum: ['Pending', 'Paid', 'Overdue', 'Partial'],
    required: true,
  },
  resultingPaidAmountCents: { type: Number, required: true, min: 0 },
  resultingRemainingAmountCents: { type: Number, required: true, min: 0 },
  resultingPaymentStatus: {
    type: String,
    enum: ['Pending', 'Paid', 'Overdue', 'Partial'],
    required: true,
  },
});

const repaymentPostingSchema = new mongoose.Schema({
  postingId: { type: String, required: true },
  amountCents: { type: Number, required: true, min: 1 },
  allocations: { type: [repaymentAllocationSchema], required: true },
  loanBefore: {
    remainingBalanceCents: { type: Number, required: true, min: 0 },
    status: { type: String, required: true },
    nextDueDate: { type: Date, default: null },
  },
  loanAfter: {
    remainingBalanceCents: { type: Number, required: true, min: 0 },
    status: { type: String, required: true },
    nextDueDate: { type: Date, default: null },
  },
  accountBefore: {
    activeLoanBalanceCents: { type: Number, required: true, min: 0 },
    outstandingLoanBalanceCents: { type: Number, required: true, min: 0 },
    totalRepaymentsCents: { type: Number, required: true, min: 0 },
    lastTransactionAt: { type: Date, default: null },
  },
  accountAfter: {
    activeLoanBalanceCents: { type: Number, required: true, min: 0 },
    outstandingLoanBalanceCents: { type: Number, required: true, min: 0 },
    totalRepaymentsCents: { type: Number, required: true, min: 0 },
    lastTransactionAt: { type: Date, required: true },
  },
}, { _id: false });

const repaymentReversalSchema = new mongoose.Schema({
  status: {
    type: String,
    enum: ['None', 'Requested', 'Rejected', 'Approved'],
    default: 'None',
  },
  requestIdempotencyKey: { type: String, default: '' },
  requestReason: { type: String, default: '' },
  requestedBy: { type: mongoose.Schema.Types.ObjectId, ref: 'User', default: null },
  requestedAt: { type: Date, default: null },
  reviewReason: { type: String, default: '' },
  reviewedBy: { type: mongoose.Schema.Types.ObjectId, ref: 'User', default: null },
  reviewedAt: { type: Date, default: null },
  reversalReference: { type: String, default: '' },
});

const transactionSchema = new mongoose.Schema({
  transactionId: { type: String, required: true, unique: true, index: true },
  referenceNumber: { type: String, required: true, unique: true, index: true },
  userId: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true, index: true },
  memberId: { type: String, required: true, index: true },
  transactionType: { type: String, required: true },
  category: { type: String, default: '' },
  amount: { type: mongoose.Schema.Types.Decimal128, required: true },
  paymentMethod: { type: String, required: true },
  description: { type: String, default: '' },
  relatedLoanId: { type: mongoose.Schema.Types.ObjectId, ref: 'Loan', default: null },
  relatedAppointmentId: { type: mongoose.Schema.Types.ObjectId, default: null },
  createdBy: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true },
  createdByRole: { type: String, required: true },
  verifiedBy: { type: mongoose.Schema.Types.ObjectId, ref: 'User', default: null },
  postedBy: { type: mongoose.Schema.Types.ObjectId, ref: 'User', default: null },
  status: { type: String, enum: ['Pending', 'For Verification', 'Posted', 'Returned', 'Cancelled', 'Reversed'], default: 'Pending' },
  transactionDate: { type: Date, default: Date.now },
  postedAt: { type: Date, default: null },
  idempotencyKey: { type: String, default: undefined },
  repaymentPosting: { type: repaymentPostingSchema, default: null },
  repaymentReversal: { type: repaymentReversalSchema, default: () => ({}) },
  voucherType: { type: String, default: '' },
  checkNumber: { type: String, default: '' },
  drawerBank: { type: String, default: '' },
  clearingStatus: { type: String, enum: ['Recorded', 'Deposited', 'Clearing', 'Cleared', 'Returned', 'Bounced'], default: 'Recorded' },
}, { timestamps: true });

transactionSchema.index({ memberId: 1, status: 1, transactionDate: -1 });
transactionSchema.index({ transactionType: 1, status: 1 });
transactionSchema.index({ relatedLoanId: 1, 'repaymentPosting.allocations.scheduleId': 1 });
transactionSchema.index(
  { userId: 1, idempotencyKey: 1 },
  {
    unique: true,
    partialFilterExpression: {
      idempotencyKey: { $type: 'string' },
    },
  },
);
transactionSchema.index(
  { createdBy: 1, idempotencyKey: 1 },
  {
    unique: true,
    partialFilterExpression: {
      idempotencyKey: { $type: 'string' },
    },
  },
);
transactionSchema.index(
  { relatedLoanId: 1 },
  {
    unique: true,
    partialFilterExpression: {
      transactionType: 'Loan Disbursement',
      relatedLoanId: { $type: 'objectId' },
    },
  },
);

module.exports = mongoose.model('Transaction', transactionSchema);
