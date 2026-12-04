const { randomUUID } = require('crypto');
const mongoose = require('mongoose');
const Account = require('../users/Account');
const AuditLog = require('../audit/AuditLog');
const Loan = require('../loans/Loan');
const RepaymentSchedule = require('../loans/RepaymentSchedule');
const Transaction = require('../payments/Transaction');

class LoanReleaseError extends Error {
  constructor(statusCode, message) {
    super(message);
    this.statusCode = statusCode;
  }
}

function toCents(value, label, { positive = false, statusCode = 400 } = {}) {
  const parsed = Number(value == null ? NaN : value.toString());
  const scaled = parsed * 100;
  const cents = Math.round(scaled);
  if (
    !Number.isFinite(parsed) ||
    !Number.isSafeInteger(cents) ||
    Math.abs(scaled - cents) > 1e-6 ||
    (positive && cents <= 0)
  ) {
    throw new LoanReleaseError(statusCode, `${label} must be a valid amount to two decimal places.`);
  }
  return cents;
}

function decimalFromCents(cents) {
  return mongoose.Types.Decimal128.fromString((cents / 100).toFixed(2));
}

function addCalendarMonths(anchorDate, months) {
  const monthIndex = anchorDate.getUTCFullYear() * 12 + anchorDate.getUTCMonth() + months;
  const year = Math.floor(monthIndex / 12);
  const month = monthIndex % 12;
  const lastDay = new Date(Date.UTC(year, month + 1, 0)).getUTCDate();
  return new Date(Date.UTC(
    year,
    month,
    Math.min(anchorDate.getUTCDate(), lastDay),
    anchorDate.getUTCHours(),
    anchorDate.getUTCMinutes(),
    anchorDate.getUTCSeconds(),
    anchorDate.getUTCMilliseconds(),
  ));
}

function createInstallments({
  loanId,
  memberId,
  principalCents,
  interestCents = 0,
  count,
  firstDueDate,
}) {
  if (!Number.isSafeInteger(count) || count <= 0) {
    throw new LoanReleaseError(409, 'The approved loan installment count is invalid.');
  }
  if (!Number.isSafeInteger(principalCents) || principalCents <= 0) {
    throw new LoanReleaseError(409, 'The released loan principal is invalid.');
  }
  if (!Number.isSafeInteger(interestCents) || interestCents < 0) {
    throw new LoanReleaseError(409, 'The loan interest amount is invalid.');
  }
  if (!(firstDueDate instanceof Date) || Number.isNaN(firstDueDate.getTime())) {
    throw new LoanReleaseError(400, 'A valid first repayment due date is required.');
  }

  const regularInstallmentCents = Math.floor(principalCents / count);
  const finalInstallmentCents = principalCents - regularInstallmentCents * (count - 1);
  if (regularInstallmentCents <= 0 || finalInstallmentCents <= 0) {
    throw new LoanReleaseError(409, 'The released principal is too small for the approved installment count.');
  }

  const regularInterestCents = Math.floor(interestCents / count);
  const finalInterestCents = interestCents - regularInterestCents * (count - 1);

  return Array.from({ length: count }, (_value, index) => {
    const principalAmount = index === count - 1
      ? finalInstallmentCents
      : regularInstallmentCents;
    const interestAmount = index === count - 1
      ? finalInterestCents
      : regularInterestCents;
    const totalAmortization = principalAmount + interestAmount;
    const dueDate = addCalendarMonths(firstDueDate, index);
    if (Number.isNaN(dueDate.getTime())) {
      throw new LoanReleaseError(409, 'The repayment schedule contains an invalid due date.');
    }
    return {
      loanId,
      memberId,
      dueDate,
      principalAmount: decimalFromCents(principalAmount),
      interestAmount: decimalFromCents(interestAmount),
      totalAmortization: decimalFromCents(totalAmortization),
      paidAmount: decimalFromCents(0),
      remainingAmount: decimalFromCents(totalAmortization),
      paymentStatus: 'Pending',
    };
  });
}

function isTransientTransactionError(error) {
  return Boolean(
    error &&
    typeof error.hasErrorLabel === 'function' &&
    error.hasErrorLabel('TransientTransactionError'),
  );
}

async function releaseApprovedLoan({
  loanId,
  releasedAmount,
  nextDueDate,
  releasedBy,
  employeeName,
  role,
  auditIdPrefix,
}, dependencies = {}) {
  const db = dependencies.mongoose || mongoose;
  const models = {
    Account: dependencies.Account || Account,
    AuditLog: dependencies.AuditLog || AuditLog,
    Loan: dependencies.Loan || Loan,
    RepaymentSchedule: dependencies.RepaymentSchedule || RepaymentSchedule,
    Transaction: dependencies.Transaction || Transaction,
  };
  const principalCents = toCents(releasedAmount, 'Released amount', { positive: true });
  let firstDueOverride = null;
  if (nextDueDate != null) {
    firstDueOverride = nextDueDate instanceof Date ? nextDueDate : new Date(nextDueDate);
    if (Number.isNaN(firstDueOverride.getTime())) {
      throw new LoanReleaseError(400, 'A valid next due date is required.');
    }
  }

  for (let attempt = 1; attempt <= 3; attempt += 1) {
    const session = await db.startSession();
    try {
      session.startTransaction();
      const loan = await models.Loan.findOne({ loanId }).session(session);
      if (!loan) {
        throw new LoanReleaseError(404, 'Loan application not found.');
      }

      if (loan.status === 'Active') {
        const existingTransaction = await models.Transaction.findOne({
          relatedLoanId: loan._id,
          transactionType: 'Loan Disbursement',
        }).session(session);
        const expectedCount = Number(loan.loanTerm);
        const scheduleCount = await models.RepaymentSchedule.countDocuments({
          loanId: loan._id,
        }).session(session);
        if (
          existingTransaction &&
          existingTransaction.status === 'Posted' &&
          toCents(existingTransaction.amount, 'Recorded release amount', { positive: true }) === principalCents &&
          toCents(loan.releasedAmount, 'Recorded released amount', { positive: true }) === principalCents &&
          Number.isSafeInteger(expectedCount) &&
          expectedCount > 0 &&
          scheduleCount === expectedCount
        ) {
          await session.commitTransaction();
          return {
            success: true,
            loan,
            transaction: existingTransaction,
          };
        }
        throw new LoanReleaseError(
          409,
          'The loan has already been released or has incomplete release records.',
        );
      }
      if (loan.status === 'Paid') {
        throw new LoanReleaseError(409, 'The loan has already been released.');
      }
      if (!['Approved', 'For Release'].includes(loan.status)) {
        throw new LoanReleaseError(409, 'The loan is not approved and ready for release.');
      }

      const approvedCents = toCents(loan.approvedAmount, 'Approved amount', {
        statusCode: 409,
      });
      if (approvedCents <= 0) {
        throw new LoanReleaseError(409, 'The loan has no valid approved amount.');
      }
      if (principalCents > approvedCents) {
        throw new LoanReleaseError(400, 'Released amount exceeds the approved amount.');
      }
      if (!Number.isSafeInteger(loan.loanTerm) || loan.loanTerm <= 0) {
        throw new LoanReleaseError(409, 'The approved loan installment count is invalid.');
      }

      const existingScheduleCount = await models.RepaymentSchedule.countDocuments({
        loanId: loan._id,
      }).session(session);
      if (existingScheduleCount !== 0) {
        throw new LoanReleaseError(409, 'Repayment schedules already exist for this unreleased loan.');
      }

      const account = await models.Account.findOne({ userId: loan.userId }).session(session);
      if (!account || account.memberId !== loan.memberId) {
        throw new LoanReleaseError(
          409,
          'The matching member financial account was not found; loan release was not completed.',
        );
      }

      const accountActiveCents = toCents(account.activeLoanBalance, 'Account active loan balance', {
        statusCode: 409,
      });
      const accountOutstandingCents = toCents(
        account.outstandingLoanBalance,
        'Account outstanding loan balance',
        { statusCode: 409 },
      );
      if (accountActiveCents < 0 || accountOutstandingCents < 0) {
        throw new LoanReleaseError(409, 'The member account contains an invalid loan balance.');
      }
      if (
        !Number.isSafeInteger(accountActiveCents + principalCents) ||
        !Number.isSafeInteger(accountOutstandingCents + principalCents)
      ) {
        throw new LoanReleaseError(409, 'The member account loan balance exceeds supported precision.');
      }
      const releaseDate = new Date();
      if (Number.isNaN(releaseDate.getTime())) {
        throw new LoanReleaseError(500, 'The loan release date could not be recorded.');
      }
      const firstDueDate = firstDueOverride || addCalendarMonths(releaseDate, 1);
      if (firstDueDate <= releaseDate) {
        throw new LoanReleaseError(400, 'The first repayment due date must be after the release date.');
      }

      const rawInterestCents = loan.interestAmount != null
        ? toCents(loan.interestAmount, 'Interest amount', { statusCode: 409 })
        : 0;
      const isUpfrontInterest = Boolean(loan.applicationDetails?.computation?.upfrontInterest);
      const requestedCents = loan.requestedAmount != null
        ? toCents(loan.requestedAmount, 'Requested amount', { statusCode: 409 })
        : principalCents;
      // Scale amortized interest proportionally if approved/released amount differs from requested
      const interestCents = isUpfrontInterest || rawInterestCents <= 0
        ? 0
        : requestedCents > 0 && principalCents !== requestedCents
          ? Math.round((rawInterestCents * principalCents) / requestedCents)
          : rawInterestCents;
      const totalPayableCents = principalCents + interestCents;

      const schedules = createInstallments({
        loanId: loan._id,
        memberId: loan.memberId,
        principalCents,
        interestCents,
        count: loan.loanTerm,
        firstDueDate,
      });

      const updatedLoan = await models.Loan.findOneAndUpdate(
        { _id: loan._id, status: { $in: ['Approved', 'For Release'] } },
        {
          $set: {
            releasedAmount: decimalFromCents(principalCents),
            remainingBalance: decimalFromCents(totalPayableCents),
            interestAmount: decimalFromCents(interestCents),
            monthlyAmortization: schedules[0].totalAmortization,
            releaseDate,
            releasedBy,
            nextDueDate: firstDueDate,
            status: 'Active',
          },
        },
        { new: true, session },
      );
      if (!updatedLoan) {
        throw new LoanReleaseError(
          409,
          'The loan is no longer eligible for release or was released concurrently.',
        );
      }

      account.activeLoanBalance = decimalFromCents(accountActiveCents + totalPayableCents);
      account.outstandingLoanBalance = decimalFromCents(accountOutstandingCents + totalPayableCents);
      account.lastTransactionAt = releaseDate;
      await account.save({ session });

      const [transaction] = await models.Transaction.create([{
        transactionId: `TXN-${randomUUID()}`,
        referenceNumber: `DISB-${randomUUID()}`,
        userId: loan.userId,
        memberId: loan.memberId,
        transactionType: 'Loan Disbursement',
        category: 'Loan Release',
        amount: decimalFromCents(principalCents),
        paymentMethod: 'Cooperative Check',
        description: `Official cooperative check release for ${loan.loanId}`,
        relatedLoanId: loan._id,
        createdBy: releasedBy,
        createdByRole: role,
        postedBy: releasedBy,
        status: 'Posted',
        transactionDate: releaseDate,
        postedAt: releaseDate,
      }], { session });

      await models.RepaymentSchedule.insertMany(schedules, { session });
      await models.AuditLog.create([{
        auditId: `${auditIdPrefix}-${randomUUID()}`,
        userId: releasedBy,
        employeeName,
        role,
        action: 'Released approved loan',
        module: 'Loans',
        affectedMemberId: loan.memberId,
        relatedRecordId: loan.loanId,
        previousValue: loan.status,
        newValue: 'Active',
        reason: 'Loan release completed.',
      }], { session });

      await session.commitTransaction();
      return { success: true, loan: updatedLoan, transaction };
    } catch (error) {
      await session.abortTransaction();
      if (isTransientTransactionError(error) && attempt < 3) {
        continue;
      }
      throw error;
    } finally {
      await session.endSession();
    }
  }
  throw new LoanReleaseError(503, 'Loan release could not be completed.');
}

module.exports = {
  LoanReleaseError,
  addCalendarMonths,
  createInstallments,
  releaseApprovedLoan,
};
