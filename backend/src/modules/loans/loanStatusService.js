/**
 * Shared loan status transition service.
 *
 * Both the normal cooperative API and the staging API must use this service so
 * that status rules, approval amounts, and audit records cannot drift between
 * environments. Staging remains isolated by its own authentication; only the
 * business logic is shared.
 *
 * M1 preserves the existing transition policy. The strict state machine and
 * separation-of-duties checks are added in M2.
 */

const { randomUUID } = require('crypto');
const mongoose = require('mongoose');
const Loan = require('./Loan');
const AuditLog = require('../audit/AuditLog');

class LoanStatusError extends Error {
  constructor(statusCode, message) {
    super(message);
    this.name = 'LoanStatusError';
    this.statusCode = statusCode;
  }
}

const ROLE_TARGET_STATUSES = Object.freeze({
  loanOfficer: Object.freeze([
    'Under Evaluation',
    'Returned for Correction',
    'Endorsed',
  ]),
  bookkeepingOfficer: Object.freeze(['For Pre-Audit', 'Returned for Correction']),
  accountingOfficer: Object.freeze([
    'For Verification',
    'Returned for Correction',
  ]),
  headAdmin: Object.freeze([
    'For Final Approval',
    'Approved',
    'Declined',
    'Returned for Correction',
  ]),
});

const FINAL_DECISION_STATUSES = Object.freeze([
  'Approved',
  'For Release',
  'Active',
  'Overdue',
  'Paid',
  'Declined',
  'Cancelled',
]);

function decimalValue(value) {
  if (value == null) return 0;
  const parsed = Number(value.toString());
  return Number.isFinite(parsed) ? parsed : 0;
}

/**
 * Applies a loan status change and writes the matching audit entry.
 *
 * @param {object} options
 * @param {string} options.loanId
 * @param {string} options.status
 * @param {string} [options.remarks]
 * @param {number|string} [options.approvedAmount]
 * @param {string|object} options.actorId authenticated user id
 * @param {string} options.actorUserId human-readable actor id
 * @param {string} options.actorRole authenticated role
 * @param {string} [options.auditIdPrefix]
 * @param {{Loan?: object, AuditLog?: object}} [options.models]
 */
async function updateLoanStatus({
  loanId,
  status,
  remarks,
  approvedAmount,
  actorId,
  actorUserId,
  actorRole,
  auditIdPrefix = 'AUD',
  models = {},
}) {
  const LoanModel = models.Loan || Loan;
  const AuditLogModel = models.AuditLog || AuditLog;

  const requestedStatus = String(status || '').trim();
  const remarkText = String(remarks || '').trim();

  if (!ROLE_TARGET_STATUSES[actorRole]?.includes(requestedStatus)) {
    throw new LoanStatusError(
      403,
      'This role cannot set the requested loan status.',
    );
  }

  const loan = await LoanModel.findOne({ loanId });
  if (!loan) {
    throw new LoanStatusError(404, 'Loan application not found.');
  }

  if (
    requestedStatus === 'Approved' &&
    FINAL_DECISION_STATUSES.includes(loan.status)
  ) {
    throw new LoanStatusError(
      409,
      'This loan has already reached a final decision.',
    );
  }

  let nextApprovedAmount = null;
  if (requestedStatus === 'Approved') {
    nextApprovedAmount =
      approvedAmount === undefined
        ? decimalValue(loan.requestedAmount)
        : Number(approvedAmount);
    if (
      !Number.isFinite(nextApprovedAmount) ||
      nextApprovedAmount <= 0 ||
      nextApprovedAmount > decimalValue(loan.requestedAmount)
    ) {
      throw new LoanStatusError(
        400,
        'Approved amount must be positive and cannot exceed the requested amount.',
      );
    }
  }

  const previousStatus = loan.status;
  loan.status = requestedStatus;
  loan.returnReason =
    requestedStatus === 'Returned for Correction' ? remarkText : loan.returnReason;
  loan.declineReason =
    requestedStatus === 'Declined' ? remarkText : loan.declineReason;
  if (requestedStatus === 'Approved') {
    loan.approvedBy = actorId;
    loan.approvedAmount = mongoose.Types.Decimal128.fromString(
      nextApprovedAmount.toFixed(2),
    );
    loan.approvalDate = new Date();
  }
  await loan.save();

  await AuditLogModel.create({
    auditId: `${auditIdPrefix}-${randomUUID()}`,
    userId: actorId,
    employeeName: actorUserId,
    role: actorRole,
    action: 'Updated loan application status',
    module: 'Loans',
    affectedMemberId: loan.memberId,
    relatedRecordId: loan.loanId,
    previousValue: previousStatus,
    newValue: requestedStatus,
    reason: remarkText,
  });

  return { success: true, loan };
}

module.exports = {
  FINAL_DECISION_STATUSES,
  ROLE_TARGET_STATUSES,
  LoanStatusError,
  updateLoanStatus,
};
