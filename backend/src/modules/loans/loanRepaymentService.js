const mongoose = require('mongoose');
const { randomUUID } = require('node:crypto');
const User = require('../users/User');
const Account = require('../users/Account');
const Loan = require('./Loan');
const RepaymentSchedule = require('./RepaymentSchedule');
const Transaction = require('../payments/Transaction');
const AuditLog = require('../audit/AuditLog');
const { transactionSupport } = require('../bankReconciliation/common');
const {
  normalizeIdempotencyKey,
  transactionMatchesIdempotentRequest,
} = require('../payments/transactionValidation');
const { toCentsStrict } = require('../cooperative/loanComputationService');

const REPAYMENT_PENDING_STATUSES = Object.freeze(['Pending', 'For Verification']);
const REVERSIBLE_STATUSES = Object.freeze(['None', 'Rejected']);

class LoanRepaymentError extends Error {
  constructor(statusCode, message, details = null) {
    super(message);
    this.name = 'LoanRepaymentError';
    this.statusCode = statusCode;
    this.details = details;
  }
}

function getModels(dependencies = {}) {
  return {
    mongoose: dependencies.mongoose || mongoose,
    User: dependencies.User || User,
    Account: dependencies.Account || Account,
    Loan: dependencies.Loan || Loan,
    RepaymentSchedule: dependencies.RepaymentSchedule || RepaymentSchedule,
    Transaction: dependencies.Transaction || Transaction,
    AuditLog: dependencies.AuditLog || AuditLog,
    now: dependencies.now || (() => new Date()),
  };
}

function requireRole(actor, role) {
  if (!actor || actor.role !== role || !mongoose.isValidObjectId(actor.sub)) {
    throw new LoanRepaymentError(403, 'Insufficient permissions.');
  }
}

function requireTransactionId(value) {
  const id = String(value == null ? '' : value).trim();
  if (!id || id.length > 128) {
    throw new LoanRepaymentError(400, 'A valid transaction ID is required.');
  }
  return id;
}

function requireReason(value, label) {
  const reason = String(value == null ? '' : value).trim();
  if (!reason || reason.length > 1000) {
    throw new LoanRepaymentError(400, `${label} is required and must be at most 1000 characters.`);
  }
  return reason;
}

function cents(value, label, { zero = true } = {}) {
  const parsed = toCentsStrict(value == null ? '' : value.toString());
  if (parsed == null || (!zero && parsed === 0)) {
    throw new LoanRepaymentError(409, `${label} contains an invalid persisted money amount.`);
  }
  return parsed;
}

function safeSum(left, right, label) {
  const value = left + right;
  if (!Number.isSafeInteger(value)) {
    throw new LoanRepaymentError(409, `${label} exceeds the safe integer-cent range.`);
  }
  return value;
}

function decimalFromCents(value) {
  if (!Number.isSafeInteger(value) || value < 0) {
    throw new LoanRepaymentError(409, 'Calculated amount is outside the supported range.');
  }
  return mongoose.Types.Decimal128.fromString((value / 100).toFixed(2));
}

async function withRequiredTransaction(models, work) {
  if (!await transactionSupport({ mongoose: models.mongoose })) {
    throw new LoanRepaymentError(
      503,
      'M11 payment changes require MongoDB replica-set transaction support; no records were changed.',
    );
  }
  const session = await models.mongoose.startSession();
  try {
    let result;
    await session.withTransaction(async () => {
      result = await work(session);
    });
    return result;
  } finally {
    await session.endSession();
  }
}

function auditRecord(actor, action, transaction, reason, previousValue, newValue) {
  return {
    auditId: `AUD-${randomUUID()}`,
    userId: actor.sub,
    employeeName: actor.userId || actor.name || String(actor.sub),
    role: actor.role,
    action,
    module: 'M11',
    affectedMemberId: transaction.memberId,
    relatedRecordId: transaction.transactionId,
    previousValue,
    newValue,
    reason: String(reason || ''),
  };
}

function scheduleMoney(schedule) {
  if (!(schedule.dueDate instanceof Date) || !Number.isFinite(schedule.dueDate.getTime())) {
    throw new LoanRepaymentError(409, 'An installment has an invalid due date.');
  }
  const principalCents = cents(schedule.principalAmount, 'Schedule principal');
  const interestCents = cents(schedule.interestAmount, 'Schedule interest');
  const totalCents = cents(schedule.totalAmortization, 'Schedule total');
  const paidCents = cents(schedule.paidAmount, 'Schedule paid amount');
  const remainingCents = cents(schedule.remainingAmount, 'Schedule remaining amount');
  if (
    safeSum(principalCents, interestCents, 'Schedule principal and interest') !== totalCents ||
    safeSum(paidCents, remainingCents, 'Schedule paid and remaining total') !== totalCents ||
    ((remainingCents === 0) !== (schedule.paymentStatus === 'Paid'))
  ) {
    throw new LoanRepaymentError(
      409,
      'Persisted installment amounts or status do not reconcile; posting was not applied.',
      { scheduleId: String(schedule._id) },
    );
  }
  return { principalCents, interestCents, totalCents, paidCents, remainingCents };
}

function accountSnapshot(account) {
  return {
    activeLoanBalanceCents: cents(account.activeLoanBalance, 'Account active loan balance'),
    outstandingLoanBalanceCents: cents(account.outstandingLoanBalance, 'Account outstanding loan balance'),
    totalRepaymentsCents: cents(account.totalRepayments, 'Account total repayments'),
    lastTransactionAt: account.lastTransactionAt || null,
  };
}

function sameStaffRequest(existing, input) {
  return transactionMatchesIdempotentRequest(existing, input) &&
    existing.referenceNumber === input.referenceNumber &&
    existing.category === (input.category || 'Loan') &&
    String(existing.description || '') === String(input.description || '');
}

function dateEqual(left, right) {
  if (left == null || right == null) return left == null && right == null;
  return new Date(left).getTime() === new Date(right).getTime();
}

function equalAccountSnapshot(account, snapshot) {
  const actual = accountSnapshot(account);
  return actual.activeLoanBalanceCents === snapshot.activeLoanBalanceCents &&
    actual.outstandingLoanBalanceCents === snapshot.outstandingLoanBalanceCents &&
    actual.totalRepaymentsCents === snapshot.totalRepaymentsCents &&
    dateEqual(actual.lastTransactionAt, snapshot.lastTransactionAt);
}

async function createPendingStaffRepayment(input, actor, dependencies = {}) {
  const models = getModels(dependencies);
  requireRole(actor, 'loanOfficer');
  if (input.transactionType !== 'Loan Repayment' || !input.relatedLoanId) {
    throw new LoanRepaymentError(400, 'M11 accepts linked loan repayments only.');
  }
  const idempotencyKey = normalizeIdempotencyKey(input.idempotencyKey);
  if (!idempotencyKey) {
    throw new LoanRepaymentError(400, 'An idempotency key is required for M11 repayment entry.');
  }

  try {
    return await withRequiredTransaction(models, async (session) => {
      const existing = await models.Transaction.findOne({
        createdBy: actor.sub,
        idempotencyKey,
      }).session(session);
      if (existing) {
        if (!sameStaffRequest(existing, input)) {
          throw new LoanRepaymentError(409, 'Idempotency key was already used for a different payment.');
        }
        return { transaction: existing, idempotentReplay: true };
      }

      const member = await models.User.findOne({
        memberId: input.memberId,
        role: 'member',
        accountStatus: 'Active',
        membershipStatus: 'Active',
      }).session(session);
      if (!member) throw new LoanRepaymentError(404, 'Active member not found.');
      const account = await models.Account.findOne({
        userId: member._id,
        memberId: input.memberId,
        accountStatus: 'Active',
      }).session(session);
      if (!account) throw new LoanRepaymentError(409, 'Active member financial account was not found.');

      const loan = await models.Loan.findOne({
        _id: input.relatedLoanId,
        userId: member._id,
        memberId: input.memberId,
        status: { $in: ['Active', 'Overdue'] },
      }).session(session);
      if (!loan || !loan.releaseDate || cents(loan.releasedAmount, 'Released loan amount', { zero: false }) <= 0) {
        throw new LoanRepaymentError(409, 'The repayment must reference this member’s active released loan.');
      }
      const amountCents = input.amountCents;
      const remainingCents = cents(loan.remainingBalance, 'Loan remaining balance', { zero: false });
      if (!Number.isSafeInteger(amountCents) || amountCents <= 0 || amountCents > remainingCents) {
        throw new LoanRepaymentError(409, 'Repayment amount exceeds the current loan balance.');
      }
      if (!Number.isSafeInteger(loan.repaymentRevision || 0)) {
        throw new LoanRepaymentError(409, 'Loan repayment concurrency marker is invalid.');
      }
      loan.repaymentRevision = (loan.repaymentRevision || 0) + 1;
      await loan.save({ session });
      const pending = await models.Transaction.find({
        userId: member._id,
        relatedLoanId: loan._id,
        transactionType: 'Loan Repayment',
        status: { $in: REPAYMENT_PENDING_STATUSES },
      }).select('amount').session(session).lean();
      const pendingCents = pending.reduce(
        (sum, payment) => safeSum(sum, cents(payment.amount, 'Pending repayment'), 'Pending repayment total'),
        0,
      );
      if (safeSum(pendingCents, amountCents, 'Pending repayment total') > remainingCents) {
        throw new LoanRepaymentError(409, 'Pending repayments plus this entry exceed the current loan balance.');
      }

      const now = models.now();
      const transaction = (await models.Transaction.create([{
        transactionId: `TXN-${randomUUID()}`,
        referenceNumber: input.referenceNumber,
        userId: member._id,
        memberId: input.memberId,
        transactionType: 'Loan Repayment',
        category: input.category || 'Loan',
        amount: decimalFromCents(amountCents),
        paymentMethod: input.paymentMethod,
        description: input.description || '',
        relatedLoanId: loan._id,
        createdBy: actor.sub,
        createdByRole: actor.role,
        status: 'Pending',
        idempotencyKey,
        transactionDate: now,
      }], { session }))[0];
      await models.AuditLog.create([auditRecord(
        actor,
        'Entered M11 loan repayment',
        transaction,
        input.description,
        null,
        { status: 'Pending', amountCents, relatedLoanId: String(loan._id) },
      )], { session });
      return { transaction, idempotentReplay: false };
    });
  } catch (error) {
    if (error?.code === 11000) {
      if (idempotencyKey) {
        const existing = await models.Transaction.findOne({
          createdBy: actor.sub,
          idempotencyKey,
        });
        if (existing && sameStaffRequest(existing, input)) {
          return { transaction: existing, idempotentReplay: true };
        }
      }
      if (error?.keyPattern?.referenceNumber) {
        throw new LoanRepaymentError(409, 'A transaction already uses this reference number.');
      }
      if (error?.keyPattern?.createdBy || error?.keyPattern?.userId) {
        throw new LoanRepaymentError(409, 'The idempotency key is already associated with another transaction.');
      }
      throw new LoanRepaymentError(409, 'A duplicate transaction record prevented repayment entry.');
    }
    throw error;
  }
}

async function listRepayments(query = {}, dependencies = {}) {
  const models = getModels(dependencies);
  const status = String(query.status || 'Pending').trim();
  if (!['Pending', 'For Verification', 'Posted', 'Reversed'].includes(status)) {
    throw new LoanRepaymentError(400, 'Unsupported repayment status filter.');
  }
  const limitValue = query.limit == null ? 50 : Number(query.limit);
  if (!Number.isInteger(limitValue) || limitValue < 1 || limitValue > 100) {
    throw new LoanRepaymentError(400, 'limit must be an integer between 1 and 100.');
  }
  const filter = { transactionType: 'Loan Repayment', status };
  if (query.relatedLoanId) {
    if (!mongoose.isValidObjectId(query.relatedLoanId)) {
      throw new LoanRepaymentError(400, 'relatedLoanId must be a valid record ID.');
    }
    filter.relatedLoanId = query.relatedLoanId;
  }
  return models.Transaction.find(filter)
    .select('transactionId referenceNumber memberId userId relatedLoanId amount paymentMethod description status transactionDate postedAt postedBy repaymentPosting repaymentReversal')
    .sort({ transactionDate: -1 })
    .limit(limitValue)
    .lean();
}

async function getLoanSchedule(loanId, dependencies = {}) {
  const models = getModels(dependencies);
  const loan = await models.Loan.findOne({ loanId: String(loanId || '').trim() })
    .select('_id loanId memberId status releasedAmount remainingBalance nextDueDate')
    .lean();
  if (!loan) throw new LoanRepaymentError(404, 'Loan not found.');
  const schedules = await models.RepaymentSchedule.find({ loanId: loan._id })
    .sort({ dueDate: 1, _id: 1 })
    .lean();
  return { loan, schedules };
}

async function postLoanRepayment(transactionId, actor, dependencies = {}) {
  const models = getModels(dependencies);
  requireRole(actor, 'cashier');
  const id = requireTransactionId(transactionId);
  return withRequiredTransaction(models, async (session) => {
    const transaction = await models.Transaction.findOne({ transactionId: id }).session(session);
    if (!transaction) throw new LoanRepaymentError(404, 'Loan repayment was not found.');
    if (transaction.status === 'Posted' && transaction.repaymentPosting?.postingId) {
      return { transaction, idempotentReplay: true };
    }
    if (transaction.transactionType !== 'Loan Repayment' || transaction.status !== 'Pending') {
      throw new LoanRepaymentError(409, 'Only a pending loan repayment can be posted through M11.');
    }
    const amountCents = cents(transaction.amount, 'Repayment amount', { zero: false });
    const loan = await models.Loan.findOne({
      _id: transaction.relatedLoanId,
      memberId: transaction.memberId,
      userId: transaction.userId,
      status: { $in: ['Active', 'Overdue'] },
    }).session(session);
    if (!loan || !loan.releaseDate || cents(loan.releasedAmount, 'Released loan amount', { zero: false }) <= 0) {
      throw new LoanRepaymentError(409, 'The repayment is not linked to an active released loan.');
    }
    const account = await models.Account.findOne({
      userId: transaction.userId,
      memberId: transaction.memberId,
    }).session(session);
    if (!account) throw new LoanRepaymentError(409, 'Member financial account was not found.');

    const loanBeforeCents = cents(loan.remainingBalance, 'Loan remaining balance');
    const loanBeforeStatus = loan.status;
    const loanBeforeNextDueDate = loan.nextDueDate || null;
    const schedules = await models.RepaymentSchedule.find({ loanId: loan._id })
      .sort({ dueDate: 1, _id: 1 })
      .session(session);
    if (!schedules.length) {
      throw new LoanRepaymentError(409, 'No installment schedule exists for this loan.');
    }

    const scheduleValues = schedules.map((schedule) => ({
      schedule,
      values: scheduleMoney(schedule),
    }));
    const totalRemainingCents = scheduleValues.reduce(
      (sum, item) => safeSum(sum, item.values.remainingCents, 'Total schedule remaining balance'),
      0,
    );
    if (totalRemainingCents !== loanBeforeCents) {
      throw new LoanRepaymentError(
        409,
        'Loan remaining balance does not equal the sum of installment remaining amounts; posting was not applied.',
        { loanRemainingCents: loanBeforeCents, scheduleRemainingCents: totalRemainingCents },
      );
    }
    if (amountCents > loanBeforeCents) {
      throw new LoanRepaymentError(409, 'Repayment amount exceeds the current loan balance.');
    }
    const reversalInProgress = await models.Transaction.findOne({
      relatedLoanId: loan._id,
      transactionType: 'Loan Repayment',
      status: 'Posted',
      'repaymentReversal.status': 'Requested',
      _id: { $ne: transaction._id },
    }).select('_id').session(session).lean();
    if (reversalInProgress) {
      throw new LoanRepaymentError(409, 'A repayment reversal is in progress for this loan.');
    }

    const allocations = [];
    let unallocatedCents = amountCents;
    for (const { schedule, values } of scheduleValues) {
      if (unallocatedCents <= 0) break;
      if (values.remainingCents === 0) continue;
      const amount = Math.min(unallocatedCents, values.remainingCents);
      const resultingPaid = safeSum(values.paidCents, amount, 'Installment paid amount');
      const resultingRemaining = values.remainingCents - amount;
      const resultingStatus = resultingRemaining === 0 ? 'Paid' : 'Partial';
      allocations.push({
        schedule,
        evidence: {
          scheduleId: schedule._id,
          dueDate: schedule.dueDate,
          amountCents: amount,
          previousPaidAmountCents: values.paidCents,
          previousRemainingAmountCents: values.remainingCents,
          previousPaymentStatus: schedule.paymentStatus,
          resultingPaidAmountCents: resultingPaid,
          resultingRemainingAmountCents: resultingRemaining,
          resultingPaymentStatus: resultingStatus,
        },
      });
      unallocatedCents -= amount;
    }
    if (unallocatedCents !== 0 ||
      allocations.reduce((sum, item) => safeSum(sum, item.evidence.amountCents, 'Allocation total'), 0) !== amountCents) {
      throw new LoanRepaymentError(409, 'Repayment cannot be fully allocated to remaining installments.');
    }

    const accountBefore = accountSnapshot(account);
    if (
      accountBefore.activeLoanBalanceCents < amountCents ||
      accountBefore.outstandingLoanBalanceCents < amountCents
    ) {
      throw new LoanRepaymentError(409, 'Member account loan balances cannot cover this repayment.');
    }
    const accountAfter = {
      activeLoanBalanceCents: accountBefore.activeLoanBalanceCents - amountCents,
      outstandingLoanBalanceCents: accountBefore.outstandingLoanBalanceCents - amountCents,
      totalRepaymentsCents: safeSum(accountBefore.totalRepaymentsCents, amountCents, 'Account total repayments'),
      lastTransactionAt: models.now(),
    };
    const loanAfterCents = loanBeforeCents - amountCents;
    const remainingSchedules = scheduleValues
      .map(({ schedule, values }) => ({
        schedule,
        remaining: values.remainingCents -
          (allocations.find((item) => String(item.schedule._id) === String(schedule._id))?.evidence.amountCents || 0),
      }))
      .filter((item) => item.remaining > 0);
    const loanAfterStatus = loanAfterCents === 0 ? 'Paid' : loanBeforeStatus;
    const loanAfterNextDueDate = loanAfterCents === 0
      ? null
      : remainingSchedules[0]?.schedule.dueDate || null;
    const postingId = randomUUID();
    const previousValue = {
      status: transaction.status,
      amountCents,
      loanRemainingBalanceCents: loanBeforeCents,
      scheduleRemainingCents: totalRemainingCents,
    };

    for (const { schedule, evidence } of allocations) {
      schedule.paidAmount = decimalFromCents(evidence.resultingPaidAmountCents);
      schedule.remainingAmount = decimalFromCents(evidence.resultingRemainingAmountCents);
      schedule.paymentStatus = evidence.resultingPaymentStatus;
      await schedule.save({ session });
    }
    loan.remainingBalance = decimalFromCents(loanAfterCents);
    loan.status = loanAfterStatus;
    loan.nextDueDate = loanAfterNextDueDate;
    loan.repaymentRevision = (loan.repaymentRevision || 0) + 1;
    await loan.save({ session });
    account.activeLoanBalance = decimalFromCents(accountAfter.activeLoanBalanceCents);
    account.outstandingLoanBalance = decimalFromCents(accountAfter.outstandingLoanBalanceCents);
    account.totalRepayments = decimalFromCents(accountAfter.totalRepaymentsCents);
    account.lastTransactionAt = accountAfter.lastTransactionAt;
    await account.save({ session });

    transaction.status = 'Posted';
    transaction.postedBy = actor.sub;
    transaction.postedAt = accountAfter.lastTransactionAt;
    transaction.repaymentPosting = {
      postingId,
      amountCents,
      allocations: allocations.map((item) => item.evidence),
      loanBefore: {
        remainingBalanceCents: loanBeforeCents,
        status: loanBeforeStatus,
        nextDueDate: loanBeforeNextDueDate,
      },
      loanAfter: {
        remainingBalanceCents: loanAfterCents,
        status: loanAfterStatus,
        nextDueDate: loanAfterNextDueDate,
      },
      accountBefore,
      accountAfter,
    };
    await transaction.save({ session });
    await models.AuditLog.create([auditRecord(
      actor,
      'Posted M11 loan repayment',
      transaction,
      '',
      previousValue,
      {
        status: 'Posted',
        postingId,
        amountCents,
        allocationCount: allocations.length,
        allocationScheduleIds: allocations.map((item) => String(item.schedule._id)),
        loanRemainingBalanceCents: loanAfterCents,
      },
    )], { session });
    return { transaction, idempotentReplay: false };
  });
}

async function requestRepaymentReversal({
  transactionId,
  idempotencyKey,
  reason,
  actor,
}, dependencies = {}) {
  const models = getModels(dependencies);
  requireRole(actor, 'cashier');
  const id = requireTransactionId(transactionId);
  const key = normalizeIdempotencyKey(idempotencyKey);
  if (!key) throw new LoanRepaymentError(400, 'An idempotency key is required for a reversal request.');
  const explanation = requireReason(reason, 'Reversal reason');

  return withRequiredTransaction(models, async (session) => {
    const transaction = await models.Transaction.findOne({ transactionId: id }).session(session);
    if (!transaction) throw new LoanRepaymentError(404, 'Loan repayment was not found.');
    const reversal = transaction.repaymentReversal?.toObject
      ? transaction.repaymentReversal.toObject()
      : (transaction.repaymentReversal || {});
    if (reversal.status === 'Requested' && reversal.requestIdempotencyKey === key) {
      return { transaction, idempotentReplay: true };
    }
    if (transaction.status !== 'Posted' || !transaction.repaymentPosting?.postingId) {
      throw new LoanRepaymentError(409, 'Only an M11-posted repayment can be reversed.');
    }
    if (!REVERSIBLE_STATUSES.includes(reversal.status || 'None')) {
      throw new LoanRepaymentError(409, 'A reversal request already exists or was approved.');
    }
    const loan = await models.Loan.findById(transaction.relatedLoanId).session(session);
    if (!loan || !Number.isSafeInteger(loan.repaymentRevision || 0)) {
      throw new LoanRepaymentError(409, 'Loan is unavailable for a concurrency-safe reversal request.');
    }
    loan.repaymentRevision = (loan.repaymentRevision || 0) + 1;
    await loan.save({ session });
    transaction.repaymentReversal = {
      ...reversal,
      status: 'Requested',
      requestIdempotencyKey: key,
      requestReason: explanation,
      requestedBy: actor.sub,
      requestedAt: models.now(),
      reviewReason: '',
      reviewedBy: null,
      reviewedAt: null,
      reversalReference: '',
    };
    await transaction.save({ session });
    await models.AuditLog.create([auditRecord(
      actor,
      'Requested M11 loan repayment reversal',
      transaction,
      explanation,
      { status: 'Posted' },
      { reversalStatus: 'Requested', requestIdempotencyKey: key },
    )], { session });
    return { transaction, idempotentReplay: false };
  });
}

async function reviewRepaymentReversal({
  transactionId,
  action,
  reason,
  actor,
}, dependencies = {}) {
  const models = getModels(dependencies);
  requireRole(actor, 'accountingOfficer');
  const id = requireTransactionId(transactionId);
  if (!['approve', 'reject'].includes(action)) {
    throw new LoanRepaymentError(400, 'Reversal review action must be approve or reject.');
  }
  const explanation = requireReason(reason, 'Reversal review reason');

  return withRequiredTransaction(models, async (session) => {
    const transaction = await models.Transaction.findOne({ transactionId: id }).session(session);
    if (!transaction) throw new LoanRepaymentError(404, 'Loan repayment was not found.');
    const reversal = transaction.repaymentReversal?.toObject
      ? transaction.repaymentReversal.toObject()
      : (transaction.repaymentReversal || {});
    if (
      action === 'approve' &&
      transaction.status === 'Reversed' &&
      reversal.status === 'Approved'
    ) {
      return { transaction, idempotentReplay: true };
    }
    if (transaction.status !== 'Posted' || reversal.status !== 'Requested') {
      throw new LoanRepaymentError(409, 'A posted repayment with a pending reversal request is required.');
    }
    if (
      String(transaction.postedBy) === String(actor.sub) ||
      String(reversal.requestedBy) === String(actor.sub)
    ) {
      throw new LoanRepaymentError(403, 'The payment poster or reversal requester cannot approve its reversal.');
    }

    if (action === 'reject') {
      transaction.repaymentReversal = {
        ...reversal,
        status: 'Rejected',
        reviewReason: explanation,
        reviewedBy: actor.sub,
        reviewedAt: models.now(),
      };
      await transaction.save({ session });
      await models.AuditLog.create([auditRecord(
        actor,
        'Rejected M11 loan repayment reversal',
        transaction,
        explanation,
        { reversalStatus: 'Requested' },
        { reversalStatus: 'Rejected' },
      )], { session });
      return { transaction, idempotentReplay: false };
    }

    const posting = transaction.repaymentPosting;
    const loan = await models.Loan.findOne({
      _id: transaction.relatedLoanId,
      userId: transaction.userId,
      memberId: transaction.memberId,
    }).session(session);
    const account = await models.Account.findOne({
      userId: transaction.userId,
      memberId: transaction.memberId,
    }).session(session);
    if (!loan || !account) throw new LoanRepaymentError(409, 'Loan or member account is missing; reversal was not applied.');
    if (
      cents(loan.remainingBalance, 'Loan remaining balance') !== posting.loanAfter.remainingBalanceCents ||
      loan.status !== posting.loanAfter.status ||
      !dateEqual(loan.nextDueDate, posting.loanAfter.nextDueDate) ||
      !equalAccountSnapshot(account, posting.accountAfter)
    ) {
      throw new LoanRepaymentError(
        409,
        'Loan or account changed after this payment; reversal would overwrite later activity.',
      );
    }
    const laterRepayment = await models.Transaction.findOne({
      relatedLoanId: loan._id,
      transactionType: 'Loan Repayment',
      status: 'Posted',
      postedAt: { $gt: transaction.postedAt },
      _id: { $ne: transaction._id },
    }).select('_id').session(session).lean();
    if (laterRepayment) {
      throw new LoanRepaymentError(409, 'A later posted repayment prevents safe reversal.');
    }

    const schedules = await models.RepaymentSchedule.find({
      _id: { $in: posting.allocations.map((allocation) => allocation.scheduleId) },
      loanId: loan._id,
    }).session(session);
    const scheduleById = new Map(schedules.map((schedule) => [String(schedule._id), schedule]));
    for (const allocation of posting.allocations) {
      const schedule = scheduleById.get(String(allocation.scheduleId));
      if (
        !schedule ||
        cents(schedule.paidAmount, 'Schedule paid amount') !== allocation.resultingPaidAmountCents ||
        cents(schedule.remainingAmount, 'Schedule remaining amount') !== allocation.resultingRemainingAmountCents ||
        schedule.paymentStatus !== allocation.resultingPaymentStatus
      ) {
        throw new LoanRepaymentError(409, 'An installment changed after posting; reversal was not applied.');
      }
    }

    for (const allocation of posting.allocations) {
      const schedule = scheduleById.get(String(allocation.scheduleId));
      schedule.paidAmount = decimalFromCents(allocation.previousPaidAmountCents);
      schedule.remainingAmount = decimalFromCents(allocation.previousRemainingAmountCents);
      schedule.paymentStatus = allocation.previousPaymentStatus;
      await schedule.save({ session });
    }
    loan.remainingBalance = decimalFromCents(posting.loanBefore.remainingBalanceCents);
    loan.status = posting.loanBefore.status;
    loan.nextDueDate = posting.loanBefore.nextDueDate;
    loan.repaymentRevision = (loan.repaymentRevision || 0) + 1;
    await loan.save({ session });
    account.activeLoanBalance = decimalFromCents(posting.accountBefore.activeLoanBalanceCents);
    account.outstandingLoanBalance = decimalFromCents(posting.accountBefore.outstandingLoanBalanceCents);
    account.totalRepayments = decimalFromCents(posting.accountBefore.totalRepaymentsCents);
    account.lastTransactionAt = posting.accountBefore.lastTransactionAt;
    await account.save({ session });

    const reversalReference = `REV-${transaction.transactionId}-${randomUUID()}`;
    transaction.status = 'Reversed';
    transaction.repaymentReversal = {
      ...reversal,
      status: 'Approved',
      reviewReason: explanation,
      reviewedBy: actor.sub,
      reviewedAt: models.now(),
      reversalReference,
    };
    await transaction.save({ session });
    await models.AuditLog.create([auditRecord(
      actor,
      'Approved M11 loan repayment reversal',
      transaction,
      explanation,
      {
        status: 'Posted',
        postingId: posting.postingId,
        amountCents: posting.amountCents,
      },
      {
        status: 'Reversed',
        reversalReference,
        amountCents: posting.amountCents,
      },
    )], { session });
    return { transaction, idempotentReplay: false };
  });
}

module.exports = {
  LoanRepaymentError,
  createPendingStaffRepayment,
  getLoanSchedule,
  listRepayments,
  postLoanRepayment,
  requestRepaymentReversal,
  reviewRepaymentReversal,
};
