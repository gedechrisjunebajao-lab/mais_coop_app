const mongoose = require('mongoose');

const bankReconciliationOperationSchema = new mongoose.Schema({
  operationId: { type: String, required: true, unique: true, index: true },
  caseId: {
    type: mongoose.Schema.Types.ObjectId,
    ref: 'BankReconciliationCase',
    required: true,
    index: true,
  },
  runId: {
    type: mongoose.Schema.Types.ObjectId,
    ref: 'BankReconciliationRun',
    required: true,
    index: true,
  },
  sequence: { type: Number, required: true, min: 1 },
  idempotencyKey: { type: String, required: true, maxlength: 128 },
  type: {
    type: String,
    enum: [
      'Match',
      'Unmatch',
      'Classify',
      'AcknowledgeDuplicate',
      'OpeningDifference',
      'ResolveOpeningDifference',
    ],
    required: true,
  },
  statementLineId: {
    type: mongoose.Schema.Types.ObjectId,
    ref: 'BankStatementLine',
    default: null,
  },
  generalLedgerId: {
    type: mongoose.Schema.Types.ObjectId,
    ref: 'GeneralLedger',
    default: null,
  },
  targetOperationId: { type: String, default: '' },
  sourceRunId: {
    type: mongoose.Schema.Types.ObjectId,
    ref: 'BankReconciliationRun',
    default: null,
  },
  originOperationId: { type: String, default: '' },
  classification: {
    type: String,
    enum: [
      '',
      'DepositsInTransit',
      'OutstandingCheck',
      'UnmatchedBankItem',
      'OpeningDepositInTransit',
      'OpeningOutstandingCheck',
      'UnmatchedBookItem',
    ],
    default: '',
  },
  amountCents: { type: Number, default: null },
  evidenceReference: { type: String, default: '', maxlength: 240 },
  reason: { type: String, default: '', maxlength: 1000 },
  duplicateReviewGroup: { type: String, default: '', maxlength: 64 },
  actorId: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true },
  actorRole: { type: String, required: true },
  actorName: { type: String, required: true },
  leaseVersion: { type: Number, required: true },
  status: { type: String, enum: ['Pending', 'Committed', 'Aborted'], default: 'Pending', index: true },
  auditProjectedAt: { type: Date, default: null },
}, { timestamps: true });

bankReconciliationOperationSchema.index(
  { runId: 1, sequence: 1 },
  {
    unique: true,
    partialFilterExpression: { status: { $in: ['Pending', 'Committed'] } },
  },
);
bankReconciliationOperationSchema.index({ runId: 1, idempotencyKey: 1 }, { unique: true });
bankReconciliationOperationSchema.index({ runId: 1, status: 1, sequence: 1 });

module.exports = mongoose.model('BankReconciliationOperation', bankReconciliationOperationSchema);
