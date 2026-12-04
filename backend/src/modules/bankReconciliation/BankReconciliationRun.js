const mongoose = require('mongoose');

const lifecycleEventSchema = new mongoose.Schema({
  eventId: { type: String, required: true },
  action: { type: String, required: true },
  actorId: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true },
  actorRole: { type: String, required: true },
  occurredAt: { type: Date, required: true },
  reason: { type: String, default: '', maxlength: 1000 },
}, { _id: false });

const bankReconciliationRunSchema = new mongoose.Schema({
  caseId: {
    type: mongoose.Schema.Types.ObjectId,
    ref: 'BankReconciliationCase',
    required: true,
    index: true,
  },
  bankAccountId: {
    type: mongoose.Schema.Types.ObjectId,
    ref: 'BankAccount',
    required: true,
    index: true,
  },
  period: { type: String, required: true, match: /^\d{4}-(0[1-9]|1[0-2])$/ },
  revision: { type: Number, required: true, min: 1 },
  supersedesRunId: {
    type: mongoose.Schema.Types.ObjectId,
    ref: 'BankReconciliationRun',
    default: null,
  },
  priorPeriodRunId: {
    type: mongoose.Schema.Types.ObjectId,
    ref: 'BankReconciliationRun',
    default: null,
  },
  statementId: {
    type: mongoose.Schema.Types.ObjectId,
    ref: 'BankStatement',
    required: true,
  },
  statementFingerprint: { type: String, required: true, match: /^[a-f0-9]{64}$/ },
  status: {
    type: String,
    enum: [
      'Draft',
      'In Progress',
      'Initializing',
      'Submitting',
      'Submitted',
      'Finalizing',
      'Finalized',
      'Finalized with Discrepancy',
      'Returned',
      'Rejected',
      'Finalization Failed',
    ],
    default: 'Draft',
    required: true,
    index: true,
  },
  openingBalanceCents: { type: Number, required: true },
  openingBookBalanceCents: { type: Number, required: true },
  carriedForwardTimingCents: { type: Number, required: true, default: 0 },
  openingDifferenceCents: { type: Number, required: true },
  openingDifferenceEvidence: { type: String, default: '', maxlength: 1000 },
  closingBalanceCents: { type: Number, required: true },
  statementDebitsCents: { type: Number, required: true, min: 0 },
  statementCreditsCents: { type: Number, required: true, min: 0 },
  bookBalanceCents: { type: Number, default: null },
  depositsInTransitCents: { type: Number, default: 0, min: 0 },
  outstandingChecksCents: { type: Number, default: 0, min: 0 },
  adjustedBankBalanceCents: { type: Number, default: null },
  differenceCents: { type: Number, default: null },
  duplicateAcknowledgements: { type: mongoose.Schema.Types.Mixed, default: {} },
  preparerId: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true },
  submittedBy: { type: mongoose.Schema.Types.ObjectId, ref: 'User', default: null },
  approvedBy: { type: mongoose.Schema.Types.ObjectId, ref: 'User', default: null },
  submittedAt: { type: Date, default: null },
  approvedAt: { type: Date, default: null },
  discrepancyReason: { type: String, default: '', maxlength: 2000 },
  finalSequence: { type: Number, default: null },
  finalDigest: { type: String, default: '' },
  lifecycleEvents: { type: [lifecycleEventSchema], default: [] },
  auditOutbox: { type: [mongoose.Schema.Types.Mixed], default: [] },
}, { timestamps: true });

bankReconciliationRunSchema.index({ caseId: 1, revision: 1 }, { unique: true });
bankReconciliationRunSchema.index({ bankAccountId: 1, period: 1, status: 1 });

module.exports = mongoose.model('BankReconciliationRun', bankReconciliationRunSchema);
