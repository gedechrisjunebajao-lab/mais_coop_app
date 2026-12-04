const express = require('express');
const mongoose = require('mongoose');
const { randomUUID } = require('crypto');
const User = require('../users/User');
const Account = require('../users/Account');
const Loan = require('../loans/Loan');
const LoanProduct = require('../loans/LoanProduct');
const RepaymentSchedule = require('../loans/RepaymentSchedule');
const Transaction = require('../payments/Transaction');
const Appointment = require('../appointments/Appointment');
const AuditLog = require('../audit/AuditLog');
const { authenticate, authorize } = require('../auth/middleware');
const { authorizeModule, hasPermission } = require('../auth/permissions');
const { AccountingError } = require('../accounting/accountingService');
const memberDataService = require('./memberDataService');
const { LoanReleaseError, releaseApprovedLoan } = require('./loanReleaseService');
const loanRepaymentService = require('../loans/loanRepaymentService');
const {
  LoanStatusError,
  updateLoanStatus,
} = require('../loans/loanStatusService');
const {
  computeAllowedActions,
  transitionLoanStatus,
  LoanStateError,
} = require('../loans/loanStateMachine');
const { LpatError, getLoanPortfolioAnalysis } = require('../loans/lpatService');
const {
  LadcError,
  addCollectionFollowUp,
  getLoanAgingReport,
} = require('../loans/ladcService');
const {
  LbcmError,
  generateLoanBillingStatement,
  getBillingAndCollectionMonitor,
  getLoanBillingDetail,
} = require('../loans/loanBillingAndCollectionMonitorService');
const mdexService = require('../reports/mdexService');
const aggregatorGlService = require('../reports/aggregatorGlService');
const subsidiaryLedgerService = require('../reports/subsidiaryLedgerService');
const dcaLpatService = require('../reports/dcaLpatService');
const loanMonitorService = require('../loans/loanMonitorService');
const bankStatementService = require('../bankReconciliation/bankStatementService');
const bankReconciliationService = require('../bankReconciliation/bankReconciliationService');
const { BankReconciliationError } = require('../bankReconciliation/common');
const {
  TransactionValidationError,
  assertPostableTransaction,
  parseStaffTransactionInput,
  transactionMatchesIdempotentRequest,
  validateLoanRepaymentTarget,
} = require('../payments/transactionValidation');
const {
  POLICY_CONSTANTS,
  centsToDecimalString,
} = require('./loanComputationService');

const router = express.Router();
router.use(authenticate);

// Requirement: System Requirement - Mais Coop.docx - IT Admin strict internal controls constraint
router.use((req, res, next) => {
  if (req.user && req.user.role === 'itAdmin') {
    const restrictedMethods = ['POST', 'PUT', 'PATCH', 'DELETE'];
    const path = req.path;
    if (restrictedMethods.includes(req.method) && (path.includes('transactions') || path.includes('loans') || path.includes('release'))) {
      return res.status(403).json({ message: 'IT Admin accounts are strictly restricted from financial transactions and loan approvals.' });
    }
  }
  next();
});

function decimalValue(value) {
  if (value == null) return 0;
  return Number(value.toString());
}

async function loadActiveMember(req, res) {
  const user = await User.findOne({
    _id: req.user.sub,
    role: 'member',
    accountStatus: 'Active',
    membershipStatus: 'Active',
  }).select('userId memberId firstName middleName lastName email phoneNumber membershipDate membershipStatus accountStatus profileCompletionStatus role');
  if (!user) {
    res.status(403).json({ message: 'An active member account is required.' });
    return null;
  }
  const account = await Account.findOne({
    userId: user._id,
    accountStatus: 'Active',
  });
  if (!account) {
    res.status(403).json({ message: 'An active member financial account is required.' });
    return null;
  }
  if (user.memberId && user.memberId !== account.memberId) {
    res.status(403).json({ message: 'Member and financial account identity does not match.' });
    return null;
  }
  return { user, account };
}

router.get('/capital', authorize('loanOfficer', 'accountingOfficer', 'bookkeepingOfficer', 'cashier', 'headAdmin'), async (req, res) => {
  const { search = '', status = '', sort = 'shareCapital', order = 'desc', page = '1', limit = '20' } = req.query;
  const users = await User.find({
    role: 'member',
    ...(status ? { membershipStatus: status } : {}),
  }).select('_id userId memberId firstName middleName lastName membershipStatus accountStatus');

  const accountMap = new Map();
  const accounts = await Account.find({
    userId: { $in: users.map((user) => user._id) },
  });
  for (const account of accounts) accountMap.set(account.userId.toString(), account);

  let records = users
    .filter((user) => {
      if (!search) return true;
      const name = `${user.firstName} ${user.middleName} ${user.lastName}`.toLowerCase();
      return name.includes(search.toLower()) ||
        user.userId.toLower().includes(search.toLower()) ||
        (user.memberId || '').toLower().includes(search.toLower());
    })
    .map((user) => {
      const account = accountMap.get(user._id.toString());
      return {
        memberId: user.memberId,
        memberName: `${user.firstName} ${user.lastName}`.trim(),
        membershipStatus: user.membershipStatus,
        accountStatus: user.accountStatus,
        shareCapital: decimalValue(account?.shareCapital),
        savingsBalance: decimalValue(account?.savingsBalance),
        totalContributions: decimalValue(account?.totalContributions),
        activeLoanBalance: decimalValue(account?.activeLoanBalance),
        outstandingLoanBalance: decimalValue(account?.outstandingLoanBalance),
        totalRepayments: decimalValue(account?.totalRepayments),
        lastTransactionAt: account?.lastTransactionAt || null,
      };
    });

  records.sort((a, b) => {
    const field = ['shareCapital', 'savingsBalance', 'activeLoanBalance'].includes(sort) ? sort : 'shareCapital';
    return (order === 'asc' ? 1 : -1) * (a[field] - b[field]);
  });
  const pageNumber = Math.max(Number(page) || 1, 1);
  const pageSize = Math.min(Math.max(Number(limit) || 20, 1), 100);
  const total = records.length;
  const start = (pageNumber - 1) * pageSize;
  res.json({
    records: records.slice(start, start + pageSize),
    pagination: { page: pageNumber, limit: pageSize, total, pages: Math.max(Math.ceil(total / pageSize), 1) },
  });
});

router.get('/dashboard', async (req, res) => {
  const employeeRoles = ['loanOfficer', 'accountingOfficer', 'bookkeepingOfficer', 'cashier', 'headAdmin'];
  if (req.user.role === 'member') {
    const user = await User.findById(req.user.sub);
    if (!user) return res.status(404).json({ message: 'Member not found.' });
    const account = await Account.findOne({ userId: user._id });
    if (!account) return res.status(404).json({ message: 'Financial account not found.' });
    const dashboard = await memberDataService.getDashboard(user, account);
    return res.json({ ...dashboard, memberId: dashboard.member.memberId });
  }
  if (!employeeRoles.includes(req.user.role)) {
    return res.status(403).json({ message: 'Insufficient permissions.' });
  }
  const [memberCount, activeMemberCount, accounts, pendingLoans, activeLoans, transactions] = await Promise.all([
    User.countDocuments({ role: 'member' }),
    User.countDocuments({ role: 'member', membershipStatus: 'Active' }),
    Account.find(),
    Loan.countDocuments({ status: { $in: ['Submitted', 'Pending Review', 'Under Evaluation', 'For Verification', 'For Pre-Audit', 'For Final Approval'] } }),
    Loan.countDocuments({ status: { $in: ['Active', 'Overdue', 'For Release'] } }),
    Transaction.find({ status: 'Posted' }),
  ]);
  const totalShareCapital = accounts.reduce((sum, item) => sum + decimalValue(item.shareCapital), 0);
  const totalSavings = accounts.reduce((sum, item) => sum + decimalValue(item.savingsBalance), 0);
  const outstandingLoans = accounts.reduce((sum, item) => sum + decimalValue(item.outstandingLoanBalance), 0);
  const totalRepayments = accounts.reduce((sum, item) => sum + decimalValue(item.totalRepayments), 0);
  res.json({
    totalMembers: memberCount,
    activeMembers: activeMemberCount,
    totalShareCapital,
    totalSavings,
    outstandingLoans,
    pendingApplications: pendingLoans,
    activeLoans,
    totalRepayments,
    postedTransactionCount: transactions.length,
  });
});

router.post('/transactions', authorizeModule('03', 'create'), async (req, res, next) => {
  try {
    const input = parseStaffTransactionInput(req.body);
    if (input.transactionType === 'Loan Repayment') {
      return res.status(409).json({ message: 'Loan repayments must be entered through M11.' });
    }

    const member = await User.findOne({
      memberId: input.memberId,
      role: 'member',
      accountStatus: 'Active',
    });
    if (!member) return res.status(404).json({ message: 'Active member not found.' });

    // Staff idempotency is scoped to the authenticated creator so that a
    // retried request cannot duplicate a financial effect.
    if (input.idempotencyKey) {
      const existing = await Transaction.findOne({
        createdBy: req.user.sub,
        idempotencyKey: input.idempotencyKey,
      });
      if (existing) {
        if (!transactionMatchesIdempotentRequest(existing, input)) {
          return res.status(409).json({
            message: 'Idempotency key was already used for a different transaction payload.',
          });
        }
        const payload = typeof existing.toObject === 'function'
          ? existing.toObject()
          : existing;
        return res.json({ ...payload, idempotentReplay: true });
      }
    }

    const existingReference = await Transaction.findOne({
      referenceNumber: input.referenceNumber,
    });
    if (existingReference) {
      return res.status(409).json({
        message: 'A transaction already uses this reference number.',
      });
    }

    let relatedLoan = null;
    if (input.transactionType === 'Loan Repayment') {
      relatedLoan = await Loan.findOne({
        _id: input.relatedLoanId,
        userId: member._id,
        memberId: input.memberId,
      });
      const pendingPayments = relatedLoan
        ? await Transaction.find({
          userId: member._id,
          relatedLoanId: relatedLoan._id,
          transactionType: 'Loan Repayment',
          status: { $in: ['Pending', 'For Verification'] },
        }).select('amount').lean()
        : [];
      const pendingCents = pendingPayments.reduce(
        (sum, item) => sum + Math.round(Number(item.amount.toString()) * 100),
        0,
      );
      validateLoanRepaymentTarget({
        loan: relatedLoan,
        memberUserId: member._id,
        memberId: input.memberId,
        amountCents: input.amountCents,
        pendingCents,
      });
    }

    if (input.transactionType === 'Savings Withdrawal') {
      const account = await Account.findOne({ memberId: input.memberId });
      if (!account) {
        return res.status(404).json({ message: 'Member account not found.' });
      }
      const savingsCents = Math.round(
        Number(account.savingsBalance.toString()) * 100,
      );
      if (savingsCents < input.amountCents) {
        return res.status(409).json({
          message: 'Insufficient savings balance for this withdrawal.',
        });
      }
    }

    const payload = {
      transactionId: `TXN-${randomUUID()}`,
      referenceNumber: input.referenceNumber,
      userId: member._id,
      memberId: input.memberId,
      transactionType: input.transactionType,
      category: input.category,
      amount: mongoose.Types.Decimal128.fromString(
        (input.amountCents / 100).toFixed(2),
      ),
      paymentMethod: input.paymentMethod,
      description: input.description,
      relatedLoanId: relatedLoan ? relatedLoan._id : null,
      createdBy: req.user.sub,
      createdByRole: req.user.role,
      status: 'Pending',
    };
    if (input.idempotencyKey) {
      payload.idempotencyKey = input.idempotencyKey;
    }

    let transaction;
    try {
      transaction = await Transaction.create(payload);
    } catch (error) {
      // A concurrent retry can win the unique idempotency index. Return the
      // original transaction when the payload matches.
      if (error?.code === 11000 && input.idempotencyKey) {
        const existing = await Transaction.findOne({
          createdBy: req.user.sub,
          idempotencyKey: input.idempotencyKey,
        });
        if (existing && transactionMatchesIdempotentRequest(existing, input)) {
          const existingPayload = typeof existing.toObject === 'function'
            ? existing.toObject()
            : existing;
          return res.json({ ...existingPayload, idempotentReplay: true });
        }
        return res.status(409).json({
          message: 'Idempotency key was already used for a different transaction payload.',
        });
      }
      if (error?.code === 11000) {
        return res.status(409).json({
          message: 'A transaction already uses this reference number.',
        });
      }
      throw error;
    }

    await AuditLog.create({
      auditId: `AUD-${randomUUID()}`,
      userId: req.user.sub,
      employeeName: req.user.userId,
      role: req.user.role,
      action: 'Created financial transaction',
      module: 'Transactions',
      affectedMemberId: input.memberId,
      relatedRecordId: transaction.transactionId,
      previousValue: null,
      newValue: 'Pending',
      reason: input.description,
    });
    return res.status(201).json(transaction);
  } catch (error) {
    if (error instanceof TransactionValidationError) {
      return res.status(error.statusCode).json({ message: error.message });
    }
    return next(error);
  }
});

router.post('/transactions/:transactionId/post', authorize('bookkeepingOfficer', 'headAdmin'), async (req, res) => {
  const existingTransaction = await Transaction.findOne({
    transactionId: req.params.transactionId,
  }).select('transactionType').lean();
  if (existingTransaction?.transactionType === 'Loan Repayment') {
    return res.status(409).json({ message: 'Loan repayments must be posted through M11.' });
  }
  let attempts = 0;
  const maxAttempts = 3;
  while (true) {
    attempts++;
    const session = await mongoose.startSession();
    session.startTransaction();
    try {
      const transaction = await Transaction.findOneAndUpdate(
        { transactionId: req.params.transactionId, status: 'Pending' },
        { $set: { status: 'Posted', postedBy: req.user.sub, postedAt: new Date() } },
        { new: true, session }
      );
      if (!transaction) {
        await session.abortTransaction();
        session.endSession();
        return res.status(409).json({ message: 'Transaction not found, already posted, or processed concurrently.' });
      }

      const account = await Account.findOne({ memberId: transaction.memberId }).session(session);
      if (!account) {
        await session.abortTransaction();
        session.endSession();
        return res.status(404).json({ message: 'Member account not found.' });
      }
      let amountCents;
      try {
        ({ amountCents } = assertPostableTransaction(transaction));
      } catch (error) {
        await session.abortTransaction();
        session.endSession();
        if (error instanceof TransactionValidationError) {
          return res.status(error.statusCode).json({ message: error.message });
        }
        throw error;
      }

      const shareCents = Math.round(decimalValue(account.shareCapital) * 100);
      const savingsCents = Math.round(decimalValue(account.savingsBalance) * 100);
      const activeLoanCents = Math.round(decimalValue(account.activeLoanBalance) * 100);
      const outstandingLoanCents = Math.round(decimalValue(account.outstandingLoanBalance) * 100);
      const totalRepaymentsCents = Math.round(decimalValue(account.totalRepayments) * 100);
      const totalContributionsCents = Math.round(decimalValue(account.totalContributions) * 100);

      if (transaction.transactionType === 'Share Capital Contribution') {
        account.shareCapital = mongoose.Types.Decimal128.fromString(centsToDecimalString(shareCents + amountCents));
      } else if (transaction.transactionType === 'Savings Deposit') {
        account.savingsBalance = mongoose.Types.Decimal128.fromString(centsToDecimalString(savingsCents + amountCents));
      } else if (transaction.transactionType === 'Loan Repayment') {
        const loan = await Loan.findOne({
          _id: transaction.relatedLoanId,
          memberId: transaction.memberId,
          status: { $in: ['Active', 'Overdue'] },
        }).session(session);
        if (!loan || decimalValue(loan.releasedAmount) <= 0 || !loan.releaseDate) {
          await session.abortTransaction();
          session.endSession();
          return res.status(409).json({ message: 'The repayment is not linked to an active released loan.' });
        }
        const loanBalanceCents = Math.round(decimalValue(loan.remainingBalance) * 100);
        if (amountCents > loanBalanceCents) {
          await session.abortTransaction();
          session.endSession();
          return res.status(409).json({ message: 'The posted repayment exceeds the loan outstanding balance.' });
        }
        const remainingLoanBalanceCents = Math.max(loanBalanceCents - amountCents, 0);
        loan.remainingBalance = mongoose.Types.Decimal128.fromString(centsToDecimalString(remainingLoanBalanceCents));
        if (remainingLoanBalanceCents === 0) {
          loan.status = 'Paid';
          loan.nextDueDate = null;
        }
        await loan.save({ session });

        let scheduleRemainingToApplyCents = amountCents;
        const schedules = await RepaymentSchedule.find({
          loanId: loan._id,
          paymentStatus: { $in: ['Pending', 'Partial', 'Overdue'] },
        }).sort({ dueDate: 1 }).session(session);
        for (const schedule of schedules) {
          if (scheduleRemainingToApplyCents <= 0) break;
          const scheduleRemCents = Math.round(decimalValue(schedule.remainingAmount) * 100);
          const appliedCents = Math.min(scheduleRemainingToApplyCents, scheduleRemCents);
          if (appliedCents <= 0) continue;
          const paidCents = Math.round(decimalValue(schedule.paidAmount) * 100) + appliedCents;
          const nextRemCents = Math.max(scheduleRemCents - appliedCents, 0);
          schedule.paidAmount = mongoose.Types.Decimal128.fromString(centsToDecimalString(paidCents));
          schedule.remainingAmount = mongoose.Types.Decimal128.fromString(centsToDecimalString(nextRemCents));
          schedule.paymentStatus = nextRemCents === 0 ? 'Paid' : 'Partial';
          await schedule.save({ session });
          scheduleRemainingToApplyCents -= appliedCents;
        }
        account.activeLoanBalance = mongoose.Types.Decimal128.fromString(centsToDecimalString(Math.max(activeLoanCents - amountCents, 0)));
        account.outstandingLoanBalance = mongoose.Types.Decimal128.fromString(centsToDecimalString(Math.max(outstandingLoanCents - amountCents, 0)));
        account.totalRepayments = mongoose.Types.Decimal128.fromString(centsToDecimalString(totalRepaymentsCents + amountCents));
      } else if (transaction.transactionType === 'Savings Withdrawal') {
        if (savingsCents < amountCents) {
          await session.abortTransaction();
          session.endSession();
          return res.status(409).json({ message: 'Insufficient savings balance.' });
        }
        account.savingsBalance = mongoose.Types.Decimal128.fromString(centsToDecimalString(savingsCents - amountCents));
      }
      account.totalContributions = mongoose.Types.Decimal128.fromString(
        centsToDecimalString(
          totalContributionsCents + (['Share Capital Contribution', 'Savings Deposit'].includes(transaction.transactionType) ? amountCents : 0),
        ),
      );
      account.lastTransactionAt = new Date();
      await account.save({ session });

      await AuditLog.create([
        {
          auditId: `AUD-${randomUUID()}`,
          userId: req.user.sub,
          employeeName: req.user.userId,
          role: req.user.role,
          action: 'Posted financial transaction',
          module: 'Transactions',
          affectedMemberId: transaction.memberId,
          relatedRecordId: transaction.transactionId,
          previousValue: 'Pending',
          newValue: 'Posted',
          reason: String(transaction.description || ''),
        }
      ], { session });

      await session.commitTransaction();
      session.endSession();
      return res.json({ success: true, transaction, account });
    } catch (error) {
      await session.abortTransaction();
      session.endSession();
      const isTransient = error.hasErrorLabel && error.hasErrorLabel('TransientTransactionError');
      if (isTransient && attempts < maxAttempts) {
        continue;
      }
      throw error;
    }
  }
});

router.get('/transactions', authorize('bookkeepingOfficer', 'cashier', 'headAdmin', 'accountingOfficer'), async (req, res) => {
  const filter = {};
  if (req.query.status) filter.status = req.query.status;
  if (req.query.memberId) filter.memberId = req.query.memberId;
  if (req.query.type) filter.transactionType = req.query.type;
  const transactions = await Transaction.find(filter).sort({ transactionDate: -1 }).limit(200);
  res.json(transactions);
});

// --- M3 Treasury: VTX (03) & COCIX (04) Routes ---

router.get('/vouchers', authorize('cashier', 'bookkeepingOfficer', 'accountingOfficer', 'headAdmin', 'itAdmin'), async (req, res) => {
  if (!authorizeModule('03', 'view')(req, res, () => {})) return;
  const filter = {};
  if (req.query.status) filter.status = req.query.status;
  if (req.query.voucherType) filter.voucherType = req.query.voucherType;
  if (req.query.memberId) filter.memberId = req.query.memberId;
  const vouchers = await Transaction.find(filter).sort({ transactionDate: -1 }).limit(200).lean();
  res.json(vouchers.map(v => ({
    id: v.transactionId,
    referenceNumber: v.referenceNumber,
    memberId: v.memberId,
    transactionType: v.transactionType,
    voucherType: v.voucherType || 'Receipt',
    amount: decimalValue(v.amount),
    paymentMethod: v.paymentMethod,
    description: v.description,
    status: v.status,
    transactionDate: v.transactionDate,
  })));
});

router.post('/vouchers', authorize('cashier', 'accountingOfficer', 'headAdmin'), async (req, res, next) => {
  if (!hasPermission(req.user.role, '03', 'create')) {
    return res.status(403).json({ message: 'Insufficient permissions.' });
  }
  try {
    const input = parseStaffTransactionInput(req.body);
    if (input.transactionType === 'Loan Repayment') {
      return res.status(409).json({ message: 'Loan repayments cannot be entered as treasury vouchers.' });
    }
    const user = await User.findOne({ memberId: input.memberId }) || await User.findOne({ userId: input.memberId });
    if (!user) {
      return res.status(404).json({ message: 'Member account not found.' });
    }

    const transaction = await Transaction.create({
      transactionId: `TXN-${randomUUID()}`,
      referenceNumber: input.referenceNumber,
      userId: user._id,
      memberId: input.memberId,
      transactionType: input.transactionType,
      voucherType: req.body.voucherType || 'Receipt',
      category: input.category || 'Voucher',
      amount: mongoose.Types.Decimal128.fromString((input.amountCents / 100).toFixed(2)),
      paymentMethod: input.paymentMethod,
      description: input.description,
      relatedLoanId: input.relatedLoanId || null,
      createdBy: req.user.sub,
      createdByRole: req.user.role,
      status: 'Pending',
      idempotencyKey: input.idempotencyKey || undefined,
    });

    await AuditLog.create({
      auditId: `AUD-${randomUUID()}`,
      userId: req.user.sub,
      employeeName: req.user.userId,
      role: req.user.role,
      action: 'Created treasury voucher transaction',
      module: 'VTX',
      affectedMemberId: input.memberId,
      relatedRecordId: transaction.transactionId,
      newValue: transaction.status,
    });

    res.status(201).json(transaction);
  } catch (error) {
    if (error instanceof TransactionValidationError) {
      return res.status(error.statusCode).json({ message: error.message });
    }
    return next(error);
  }
});

router.patch('/vouchers/:id/verify', authorize('bookkeepingOfficer', 'accountingOfficer', 'headAdmin'), async (req, res) => {
  if (!authorizeModule('03', 'verify')(req, res, () => {})) return;
  const transaction = await Transaction.findOne({ transactionId: req.params.id });
  if (!transaction) return res.status(404).json({ message: 'Voucher not found.' });
  if (transaction.status !== 'Pending') {
    return res.status(409).json({ message: 'Only pending vouchers can be verified.' });
  }
  transaction.status = 'For Verification';
  transaction.verifiedBy = req.user.sub;
  await transaction.save();
  res.json({ success: true, transaction });
});

router.patch('/vouchers/:id/post', authorize('accountingOfficer', 'headAdmin'), async (req, res, next) => {
  if (!hasPermission(req.user.role, '03', 'post')) {
    return res.status(403).json({ message: 'Insufficient permissions.' });
  }
  const session = await mongoose.startSession();
  let attempts = 0;
  const maxAttempts = 3;

  while (attempts < maxAttempts) {
    attempts++;
    session.startTransaction();
    try {
      const transaction = await Transaction.findOne({ transactionId: req.params.id }).session(session);
      if (!transaction) {
        await session.abortTransaction();
        session.endSession();
        return res.status(404).json({ message: 'Voucher not found.' });
      }
      if (transaction.transactionType === 'Loan Repayment') {
        await session.abortTransaction();
        session.endSession();
        return res.status(409).json({ message: 'Loan repayments cannot be posted through treasury vouchers.' });
      }
      if (transaction.status !== 'For Verification') {
        await session.abortTransaction();
        session.endSession();
        return res.status(409).json({ message: 'Voucher must be verified by a bookkeeper before posting.' });
      }

      transaction.status = 'Posted';
      transaction.postedBy = req.user.sub;
      transaction.postedAt = new Date();
      await transaction.save({ session });

      await AuditLog.create([{
        auditId: `AUD-${randomUUID()}`,
        userId: req.user.sub,
        employeeName: req.user.userId,
        role: req.user.role,
        action: 'Posted verified treasury voucher transaction',
        module: 'VTX',
        affectedMemberId: transaction.memberId,
        relatedRecordId: transaction.transactionId,
        previousValue: 'For Verification',
        newValue: 'Posted',
      }], { session });

      await session.commitTransaction();
      session.endSession();
      return res.json({ success: true, transaction });
    } catch (error) {
      await session.abortTransaction();
      session.endSession();
      const isTransient = error.hasErrorLabel && error.hasErrorLabel('TransientTransactionError');
      if (isTransient && attempts < maxAttempts) {
        continue;
      }
      return next(error);
    }
  }
});

router.get('/checks', authorize('cashier', 'bookkeepingOfficer', 'accountingOfficer', 'headAdmin', 'itAdmin'), async (req, res) => {
  if (!authorizeModule('04', 'view')(req, res, () => {})) return;
  const filter = { checkNumber: { $ne: '' } };
  if (req.query.clearingStatus) filter.clearingStatus = req.query.clearingStatus;
  const checks = await Transaction.find(filter).sort({ transactionDate: -1 }).limit(200).lean();
  res.json(checks.map(c => ({
    id: c.transactionId,
    checkNumber: c.checkNumber,
    drawerBank: c.drawerBank,
    clearingStatus: c.clearingStatus || 'Recorded',
    amount: decimalValue(c.amount),
    memberId: c.memberId,
    description: c.description,
    transactionDate: c.transactionDate,
  })));
});

router.post('/checks', authorize('cashier', 'accountingOfficer', 'headAdmin'), async (req, res, next) => {
  if (!authorizeModule('04', 'create')(req, res, () => {})) return;
  try {
    const checkNumber = String(req.body.checkNumber || '').trim();
    const drawerBank = String(req.body.drawerBank || '').trim();
    const amountCents = toCentsStrict(req.body.amount);
    const memberId = String(req.body.memberId || '').trim();
    if (!checkNumber || !drawerBank || amountCents == null || amountCents <= 0 || !memberId) {
      return res.status(400).json({ message: 'Check number, drawer bank, valid amount, and member are required.' });
    }

    const user = await User.findOne({ memberId }) || await User.findOne({ userId: memberId });
    if (!user) return res.status(404).json({ message: 'Member account not found.' });

    const transaction = await Transaction.create({
      transactionId: `CHK-${randomUUID()}`,
      referenceNumber: `REF-CHK-${checkNumber}`,
      userId: user._id,
      memberId,
      transactionType: 'Check Item',
      category: 'COCIX',
      checkNumber,
      drawerBank,
      clearingStatus: 'Recorded',
      amount: mongoose.Types.Decimal128.fromString((amountCents / 100).toFixed(2)),
      paymentMethod: 'Cooperative Check',
      description: req.body.description || `Check #${checkNumber} drawn on ${drawerBank}`,
      createdBy: req.user.sub,
      createdByRole: req.user.role,
      status: 'Pending',
    });

    res.status(201).json(transaction);
  } catch (error) {
    return next(error);
  }
});

router.patch('/checks/:id/status', authorize('bookkeepingOfficer', 'accountingOfficer', 'headAdmin'), async (req, res) => {
  if (!authorizeModule('04', 'edit')(req, res, () => {})) return;
  const clearingStatus = String(req.body.clearingStatus || '').trim();
  const allowedClearing = ['Recorded', 'Deposited', 'Clearing', 'Cleared', 'Returned', 'Bounced'];
  if (!allowedClearing.includes(clearingStatus)) {
    return res.status(400).json({ message: 'Invalid clearing status.' });
  }

  const check = await Transaction.findOne({ transactionId: req.params.id });
  if (!check) return res.status(404).json({ message: 'Check record not found.' });
  check.clearingStatus = clearingStatus;
  if (clearingStatus === 'Cleared') {
    check.status = 'Posted';
    check.postedAt = new Date();
    check.postedBy = req.user.sub;
  }
  await check.save();
  res.json({ success: true, check });
});

router.get('/appointments', authorize('member', 'loanOfficer', 'headAdmin'), async (req, res) => {
  const filter = req.user.role === 'member' ? { userId: req.user.sub } : {};
  res.json(await Appointment.find(filter).sort({ appointmentDate: 1 }).limit(200));
});

router.get('/loans', authorize('member', 'loanOfficer', 'accountingOfficer', 'bookkeepingOfficer', 'cashier', 'headAdmin', 'itAdmin'), async (req, res) => {
  const filter = req.user.role === 'member' ? { userId: req.user.sub } : {};
  const loans = await Loan.find(filter)
    .populate('userId', 'userId memberId firstName middleName lastName')
    .populate('loanProductId', 'name')
    .sort({ applicationDate: -1 })
    .limit(200)
    .lean();
  res.json(loans.map((loan) => ({
    loanId: loan.loanId,
    memberId: loan.memberId,
    userId: loan.userId,
    loanProductId: loan.loanProductId,
    requestedAmount: decimalValue(loan.requestedAmount),
    approvedAmount: decimalValue(loan.approvedAmount),
    releasedAmount: decimalValue(loan.releasedAmount),
    remainingBalance: decimalValue(loan.remainingBalance),
    loanTerm: loan.loanTerm,
    loanPurpose: loan.loanPurpose || '',
    applicationDetails: loan.applicationDetails || {},
    supportingDocuments: loan.supportingDocuments || {},
    applicationDate: loan.applicationDate,
    releaseDate: loan.releaseDate,
    nextDueDate: loan.nextDueDate,
    status: loan.status,
    returnReason: loan.returnReason || '',
  })));
});

router.get('/loans/:loanId', authorize('member', 'loanOfficer', 'accountingOfficer', 'bookkeepingOfficer', 'cashier', 'headAdmin', 'itAdmin'), async (req, res) => {
  const loan = await Loan.findOne({ loanId: req.params.loanId })
    .populate('userId', 'userId memberId firstName middleName lastName email phoneNumber role')
    .populate('loanProductId', 'name interestRate maximumTermMonths')
    .lean();
  if (!loan) {
    return res.status(404).json({ message: 'Loan not found.' });
  }
  if (req.user.role === 'member' && loan.userId?._id?.toString() !== req.user.sub && loan.userId?.toString() !== req.user.sub) {
    return res.status(403).json({ message: 'Access denied to loan.' });
  }

  const allowedActions = computeAllowedActions(loan, req.user.role);
  res.json({
    ...serializeLoan(loan),
    allowedActions,
    stageHistory: loan.stageHistory || [],
  });
});

router.get('/loans/:loanId/schedule', authorize('member', 'loanOfficer', 'accountingOfficer', 'bookkeepingOfficer', 'cashier', 'headAdmin', 'itAdmin'), async (req, res) => {
  const loan = await Loan.findOne({ loanId: req.params.loanId }).lean();
  if (!loan) {
    return res.status(404).json({ message: 'Loan not found.' });
  }
  if (req.user.role === 'member' && loan.userId.toString() !== req.user.sub) {
    return res.status(403).json({ message: 'Access denied to loan schedule.' });
  }
  const schedules = await RepaymentSchedule.find({ loanId: loan._id })
    .sort({ dueDate: 1 })
    .lean();
  res.json({
    loanId: loan.loanId,
    schedules: schedules.map((s) => ({
      id: s._id.toString(),
      installmentNumber: s.installmentNumber || 1,
      dueDate: s.dueDate,
      principalAmount: decimalValue(s.principalAmount),
      interestAmount: decimalValue(s.interestAmount),
      totalAmortization: decimalValue(s.totalAmortization),
      paidAmount: decimalValue(s.paidAmount),
      remainingAmount: decimalValue(s.remainingAmount),
      paymentStatus: s.paymentStatus,
    })),
  });
});

router.get('/members', authorize('loanOfficer', 'accountingOfficer', 'bookkeepingOfficer', 'cashier', 'headAdmin', 'itAdmin'), async (req, res) => {
  const search = String(req.query.search || '').trim();
  const page = Math.max(1, parseInt(req.query.page, 10) || 1);
  const limit = Math.min(200, Math.max(1, parseInt(req.query.limit, 10) || 50));
  const skip = (page - 1) * limit;

  const query = { role: 'member' };
  if (search) {
    const regex = new RegExp(search, 'i');
    query.$or = [
      { firstName: regex },
      { lastName: regex },
      { email: regex },
      { memberId: regex },
      { userId: regex },
    ];
  }

  const [users, total] = await Promise.all([
    User.find(query).sort({ lastName: 1, firstName: 1 }).skip(skip).limit(limit).lean(),
    User.countDocuments(query),
  ]);

  const userIds = users.map((u) => u._id);
  const accounts = await Account.find({ userId: { $in: userIds } }).lean();
  const accountMap = new Map(accounts.map((a) => [a.userId.toString(), a]));

  const records = users.map((u) => {
    const acc = accountMap.get(u._id.toString());
    return {
      id: u._id.toString(),
      userId: u.userId,
      memberId: u.memberId || acc?.memberId || '',
      fullName: [u.firstName, u.middleName, u.lastName].filter(Boolean).join(' ').trim(),
      email: u.email,
      phoneNumber: u.phoneNumber || '',
      membershipStatus: u.membershipStatus,
      accountStatus: acc?.accountStatus || u.accountStatus,
      shareCapital: decimalValue(acc?.shareCapital),
      savingsBalance: decimalValue(acc?.savingsBalance),
      outstandingLoanBalance: decimalValue(acc?.outstandingLoanBalance),
    };
  });

  res.json({
    records,
    pagination: {
      total,
      page,
      limit,
      pages: Math.ceil(total / limit) || 1,
    },
  });
});

router.get('/members/:memberId', authorize('loanOfficer', 'accountingOfficer', 'bookkeepingOfficer', 'cashier', 'headAdmin', 'itAdmin'), async (req, res) => {
  const memberIdParam = req.params.memberId;
  const user = await User.findOne({
    $or: [{ memberId: memberIdParam }, { userId: memberIdParam }, { email: memberIdParam }],
  }).lean();

  if (!user) {
    return res.status(404).json({ message: 'Member not found.' });
  }

  const [account, loans, transactions] = await Promise.all([
    Account.findOne({ userId: user._id }).lean(),
    Loan.find({ userId: user._id })
      .populate('loanProductId', 'name')
      .sort({ applicationDate: -1 })
      .limit(50)
      .lean(),
    Transaction.find({ userId: user._id })
      .sort({ transactionDate: -1 })
      .limit(20)
      .lean(),
  ]);

  res.json({
    member: {
      id: user.userId,
      memberId: user.memberId || account?.memberId || '',
      fullName: [user.firstName, user.middleName, user.lastName].filter(Boolean).join(' ').trim(),
      email: user.email,
      phoneNumber: user.phoneNumber || '',
      membershipDate: user.membershipDate,
      membershipStatus: user.membershipStatus,
      accountStatus: account?.accountStatus || user.accountStatus,
      address: user.address || '',
    },
    account: {
      shareCapital: decimalValue(account?.shareCapital),
      savingsBalance: decimalValue(account?.savingsBalance),
      availableBalance: decimalValue(account?.availableBalance),
      activeLoanBalance: decimalValue(account?.activeLoanBalance),
      outstandingLoanBalance: decimalValue(account?.outstandingLoanBalance),
    },
    loans: loans.map(serializeLoan),
    transactions: transactions.map((t) => ({
      id: t.transactionId,
      referenceNumber: t.referenceNumber,
      transactionType: t.transactionType,
      amount: decimalValue(t.amount),
      status: t.status,
      transactionDate: t.transactionDate,
    })),
  });
});

router.patch('/loans/:loanId/status', authorize('member', 'loanOfficer', 'accountingOfficer', 'bookkeepingOfficer', 'cashier', 'headAdmin'), async (req, res, next) => {
  try {
    const result = await transitionLoanStatus({
      loanId: req.params.loanId,
      targetStatus: req.body.status,
      remarks: req.body.remarks,
      approvedAmount: req.body.approvedAmount,
      actorId: req.user.sub,
      actorUserId: req.user.userId,
      actorRole: req.user.role,
    });
    return res.json(result);
  } catch (error) {
    if (error instanceof LoanStateError) {
      return res.status(error.statusCode).json({ message: error.message });
    }
    return next(error);
  }
});

router.post('/loans/:loanId/release', authorize('accountingOfficer', 'cashier', 'headAdmin'), async (req, res, next) => {
  try {
    const result = await releaseApprovedLoan({
      loanId: req.params.loanId,
      releasedAmount: req.body.releasedAmount,
      nextDueDate: req.body.nextDueDate,
      releasedBy: req.user.sub,
      employeeName: req.user.userId,
      role: req.user.role,
      auditIdPrefix: 'AUD',
    });
    return res.json(result);
  } catch (error) {
    if (error instanceof LoanReleaseError) {
      return res.status(error.statusCode).json({ message: error.message });
    }
    return next(error);
  }
});

router.get('/loan-products', authorize('member', 'loanOfficer', 'accountingOfficer', 'bookkeepingOfficer', 'cashier', 'headAdmin'), async (req, res) => {
  if (req.user.role === 'member') {
    return res.json(await memberDataService.getLoanProducts());
  }
  return res.json(await LoanProduct.find({ status: 'Active' }).sort({ name: 1 }));
});

router.get('/member/applications', authorize('member'), async (req, res) => {
  try {
    const member = await loadActiveMember(req, res);
    if (!member) return;
    return res.json(await memberDataService.getApplications(member.user._id));
  } catch (error) {
    console.error('Member applications retrieval failed:', error.message);
    return res.status(503).json({ message: 'Member applications are temporarily unavailable.' });
  }
});

router.get('/member/repayments', authorize('member'), async (req, res) => {
  try {
    const member = await loadActiveMember(req, res);
    if (!member) return;
    return res.json(await memberDataService.getRepayments(member.user._id));
  } catch (error) {
    console.error('Member repayment retrieval failed:', error.message);
    return res.status(503).json({ message: 'Member repayment data is temporarily unavailable.' });
  }
});

router.get('/member/eligibility', authorize('member'), async (req, res) => {
  try {
    const member = await loadActiveMember(req, res);
    if (!member) return;
    return res.json(
      await memberDataService.getEligibility(member.user, member.account),
    );
  } catch (error) {
    console.error('Member eligibility retrieval failed:', error.message);
    return res.status(503).json({ message: 'Member eligibility data is temporarily unavailable.' });
  }
});

router.post('/member/applications', authorize('member'), async (req, res) => {
  try {
    const member = await loadActiveMember(req, res);
    if (!member) return;
    const application = await memberDataService.submitApplication(
      member.user,
      member.account,
      req.body,
    );
    return res.status(201).json(application);
  } catch (error) {
    if (error instanceof memberDataService.MemberApplicationError) {
      return res.status(error.statusCode).json({ message: error.message });
    }
    console.error('Member loan application failed:', error.message);
    return res.status(503).json({ message: 'Loan application could not be submitted.' });
  }
});

router.post('/member/repayments', authorize('member'), async (req, res) => {
  try {
    const member = await loadActiveMember(req, res);
    if (!member) return;
    const repayment = await memberDataService.submitRepayment(
      member.user,
      member.account,
      req.body,
    );
    return res.status(201).json(repayment);
  } catch (error) {
    if (error instanceof memberDataService.MemberApplicationError) {
      return res.status(error.statusCode).json({ message: error.message });
    }
    console.error('Member repayment submission failed:', error.message);
    return res.status(503).json({ message: 'Repayment could not be submitted.' });
  }
});

router.post('/loans', authorize('member'), async (req, res) => {
  try {
    const member = await loadActiveMember(req, res);
    if (!member) return;
    const application = await memberDataService.submitApplication(
      member.user,
      member.account,
      req.body,
    );
    return res.status(201).json(application);
  } catch (error) {
    if (error instanceof memberDataService.MemberApplicationError) {
      return res.status(error.statusCode).json({ message: error.message });
    }
    console.error('Member loan submission failed:', error.message);
    return res.status(503).json({ message: 'Loan application could not be submitted.' });
  }
});

router.post('/appointments', authorize('member'), async (req, res) => {
  const user = await User.findOne({ _id: req.user.sub, role: 'member' });
  if (!user?.memberId) return res.status(404).json({ message: 'Member account not found.' });
  const account = await Account.findOne({ userId: user._id });
  if (!account) return res.status(404).json({ message: 'Financial account not found.' });
  const appointmentDate = new Date(req.body.appointmentDate);
  if (Number.isNaN(appointmentDate.getTime())) {
    return res.status(400).json({ message: 'A valid appointment date is required.' });
  }
  const startTime = String(req.body.startTime || '').trim();
  const endTime = String(req.body.endTime || '').trim();
  if (!startTime || !endTime) {
    return res.status(400).json({ message: 'Appointment start and end times are required.' });
  }
  const requestedLoanAmount = Number(req.body.requestedLoanAmount || 0);
  const shareCapital = decimalValue(account.shareCapital);
  const savings = decimalValue(account.savingsBalance);
  const outstanding = decimalValue(account.outstandingLoanBalance);
  const overdueLoan = await Loan.findOne({ userId: user._id, status: 'Overdue' }).select('_id').lean();
  const available = Math.max(shareCapital * 3 - outstanding, 0);
  const requirements = [];
  if (user.membershipStatus !== 'Active') requirements.push('Active membership is required.');
  if (account.accountStatus !== 'Active') requirements.push('Active financial account is required.');
  if (savings < POLICY_CONSTANTS.MIN_SAVINGS_BALANCE) {
    requirements.push(`Maintaining savings of at least ₱${POLICY_CONSTANTS.MIN_SAVINGS_BALANCE.toFixed(2)} is required.`);
  }
  if (shareCapital < POLICY_CONSTANTS.INITIAL_SHARE_CAPITAL) {
    requirements.push(`Initial share capital of at least ₱${POLICY_CONSTANTS.INITIAL_SHARE_CAPITAL.toFixed(2)} is required.`);
  }
  if (overdueLoan) requirements.push('Past-due loan balance must be settled first.');
  const eligibilityResult = {
    eligible: requirements.length === 0,
    amount: available,
    requirements,
  };
  if (!eligibilityResult.eligible) {
    return res.status(422).json({ message: 'Member is not eligible for a loan appointment.', eligibilityResult });
  }
  const appointment = await Appointment.create({
    appointmentId: `APT-${Date.now()}`,
    userId: user._id,
    memberId: user.memberId,
    appointmentDate,
    startTime,
    endTime,
    appointmentType: 'Loan Consultation',
    eligibilityResult,
    eligibilitySnapshot: {
      shareCapital,
      savings,
      outstandingLoanBalance: outstanding,
      membershipStatus: user.membershipStatus,
    },
    requestedLoanAmount: mongoose.Types.Decimal128.fromString(
      (Number.isFinite(requestedLoanAmount) ? requestedLoanAmount : 0).toFixed(2),
    ),
    notes: String(req.body.notes || '').trim(),
  });
  res.status(201).json(appointment);
});

router.get('/employees', authorize('headAdmin'), async (req, res) => {
  const employees = await User.find({
    role: { $ne: 'member' },
  }).select('userId firstName middleName lastName email role accountStatus membershipStatus');
  res.json(employees);
});

router.get(
  '/mdex/summary',
  authorize('accountingOfficer', 'headAdmin'),
  authorizeModule('09', 'view'),
  async (req, res, next) => {
    try {
      return res.json(await mdexService.getMdexSummary(req.query));
    } catch (error) {
      if (
        error instanceof mdexService.MdexError ||
        error instanceof AccountingError ||
        error instanceof LpatError ||
        error instanceof LadcError ||
        error instanceof LbcmError
      ) {
        return res.status(error.statusCode).json({ message: error.message });
      }
      return next(error);
    }
  },
);

router.get(
  '/m12/summary',
  authorize('accountingOfficer', 'headAdmin'),
  authorizeModule('12', 'view'),
  async (req, res, next) => {
    try {
      return res.json(await aggregatorGlService.getAggregatorGlSummary(req.query));
    } catch (error) {
      if (
        error instanceof aggregatorGlService.AggregatorGlError ||
        error instanceof AccountingError
      ) {
        return res.status(error.statusCode).json({ message: error.message });
      }
      return next(error);
    }
  },
);

router.get(
  '/m12/trial-balance',
  authorize('accountingOfficer'),
  authorizeModule('12', 'generate'),
  async (req, res, next) => {
    try {
      return res.json(await aggregatorGlService.buildAggregatorGlReport(req.query));
    } catch (error) {
      if (
        error instanceof aggregatorGlService.AggregatorGlError ||
        error instanceof AccountingError
      ) {
        return res.status(error.statusCode).json({ message: error.message });
      }
      return next(error);
    }
  },
);

router.get(
  '/m12/trial-balance/export',
  authorize('accountingOfficer'),
  authorizeModule('12', 'export'),
  async (req, res, next) => {
    try {
      const report = await aggregatorGlService.buildAggregatorGlReport(req.query);
      return res
        .set('Content-Type', 'text/csv; charset=utf-8')
        .set('Content-Disposition', 'attachment; filename="m12-trial-balance.csv"')
        .send(aggregatorGlService.toTrialBalanceCsv(report));
    } catch (error) {
      if (
        error instanceof aggregatorGlService.AggregatorGlError ||
        error instanceof AccountingError
      ) {
        return res.status(error.statusCode).json({ message: error.message });
      }
      return next(error);
    }
  },
);

router.get(
  '/m13/subsidiary-ledger/summary',
  authorize('bookkeepingOfficer', 'accountingOfficer', 'headAdmin'),
  authorizeModule('13', 'view'),
  async (req, res, next) => {
    try {
      return res.json(await subsidiaryLedgerService.getSubsidiaryLedgerSummary(req.query));
    } catch (error) {
      if (
        error instanceof subsidiaryLedgerService.SubsidiaryLedgerError ||
        error instanceof AccountingError
      ) {
        return res.status(error.statusCode).json({ message: error.message });
      }
      return next(error);
    }
  },
);

router.get(
  '/m13/subsidiary-ledger/entries',
  authorize('bookkeepingOfficer', 'accountingOfficer', 'headAdmin'),
  authorizeModule('13', 'view'),
  async (req, res, next) => {
    try {
      return res.json(await subsidiaryLedgerService.listSubsidiaryLedgerEntries(req.query));
    } catch (error) {
      if (
        error instanceof subsidiaryLedgerService.SubsidiaryLedgerError ||
        error instanceof AccountingError
      ) {
        return res.status(error.statusCode).json({ message: error.message });
      }
      return next(error);
    }
  },
);

router.get(
  '/lpat/portfolio',
  authorize('loanOfficer', 'accountingOfficer', 'headAdmin'),
  authorizeModule('06', 'view'),
  async (req, res, next) => {
    try {
      const result = await getLoanPortfolioAnalysis(req.query);
      return res.json(result);
    } catch (error) {
      if (error instanceof LpatError) {
        return res.status(error.statusCode).json({ message: error.message });
      }
      return next(error);
    }
  },
);

router.get(
  '/m14/lpat/summary',
  authorize('accountingOfficer', 'headAdmin'),
  authorizeModule('14', 'view'),
  async (req, res, next) => {
    try {
      return res.json(await dcaLpatService.getCurrentPortfolioSummary(req.query));
    } catch (error) {
      if (
        error instanceof dcaLpatService.DcaLpatError ||
        error instanceof LpatError
      ) {
        return res.status(error.statusCode).json({ message: error.message });
      }
      return next(error);
    }
  },
);

router.get(
  '/m14/lpat/collections',
  authorize('accountingOfficer'),
  authorizeModule('14', 'generate'),
  async (req, res, next) => {
    try {
      return res.json(await dcaLpatService.getCollectionActivity(req.query));
    } catch (error) {
      if (error instanceof dcaLpatService.DcaLpatError) {
        return res.status(error.statusCode).json({ message: error.message });
      }
      return next(error);
    }
  },
);

router.get(
  '/m14/lpat/verification',
  authorize('accountingOfficer'),
  authorizeModule('14', 'verify'),
  async (req, res, next) => {
    try {
      return res.json(await dcaLpatService.getVerificationSummary(req.query));
    } catch (error) {
      if (error instanceof dcaLpatService.DcaLpatError) {
        return res.status(error.statusCode).json({ message: error.message });
      }
      return next(error);
    }
  },
);

router.get(
  '/m15/loan-monitor/loans',
  authorize('loanOfficer', 'headAdmin'),
  authorizeModule('15', 'view'),
  async (req, res, next) => {
    try {
      return res.json(await loanMonitorService.getLoanMonitorLoans(req.query));
    } catch (error) {
      if (error instanceof loanMonitorService.LoanMonitorError) {
        return res.status(error.statusCode).json({ message: error.message });
      }
      return next(error);
    }
  },
);

router.get(
  '/m15/loan-monitor/loans/:loanId/timeline',
  authorize('loanOfficer', 'headAdmin'),
  authorizeModule('15', 'view'),
  async (req, res, next) => {
    try {
      return res.json(await loanMonitorService.getLoanTimeline(req.params.loanId, req.query));
    } catch (error) {
      if (error instanceof loanMonitorService.LoanMonitorError) {
        return res.status(error.statusCode).json({ message: error.message });
      }
      return next(error);
    }
  },
);

router.get(
  '/ladc/aging',
  authorize('loanOfficer', 'headAdmin'),
  authorizeModule('07', 'view'),
  async (req, res, next) => {
    try {
      const result = await getLoanAgingReport(req.query);
      return res.json(result);
    } catch (error) {
      if (error instanceof LadcError) {
        return res.status(error.statusCode).json({ message: error.message });
      }
      return next(error);
    }
  },
);

router.post(
  '/ladc/loans/:loanId/follow-ups',
  authorize('loanOfficer'),
  authorizeModule('07', 'edit'),
  async (req, res, next) => {
    try {
      const result = await addCollectionFollowUp({
        loanId: req.params.loanId,
        note: req.body.note,
        outcome: req.body.outcome,
        actor: req.user,
      });
      return res.status(201).json(result);
    } catch (error) {
      if (error instanceof LadcError) {
        return res.status(error.statusCode).json({ message: error.message });
      }
      return next(error);
    }
  },
);

router.get(
  '/lbcm/monitor',
  authorize('loanOfficer'),
  authorizeModule('08', 'view'),
  async (req, res, next) => {
    try {
      const result = await getBillingAndCollectionMonitor(req.query);
      return res.json(result);
    } catch (error) {
      if (error instanceof LbcmError) {
        return res.status(error.statusCode).json({ message: error.message });
      }
      return next(error);
    }
  },
);

router.get(
  '/lbcm/loans/:loanId',
  authorize('loanOfficer'),
  authorizeModule('08', 'view'),
  async (req, res, next) => {
    try {
      const result = await getLoanBillingDetail(req.params.loanId);
      return res.json(result);
    } catch (error) {
      if (error instanceof LbcmError) {
        return res.status(error.statusCode).json({ message: error.message });
      }
      return next(error);
    }
  },
);

router.post(
  '/lbcm/loans/:loanId/billing-statement',
  authorize('loanOfficer'),
  authorizeModule('08', 'generate'),
  async (req, res, next) => {
    try {
      const result = await generateLoanBillingStatement({
        loanId: req.params.loanId,
        asOf: req.body?.asOf,
        actor: req.user,
      });
      return res.status(201).json(result);
    } catch (error) {
      if (error instanceof LbcmError) {
        return res.status(error.statusCode).json({ message: error.message });
      }
      return next(error);
    }
  },
);

router.get(
  '/m11/repayments',
  authorize('loanOfficer', 'cashier', 'accountingOfficer'),
  authorizeModule('11', 'view'),
  async (req, res, next) => {
    try {
      return res.json(await loanRepaymentService.listRepayments(req.query));
    } catch (error) {
      if (error instanceof loanRepaymentService.LoanRepaymentError) {
        return res.status(error.statusCode).json({ message: error.message, details: error.details });
      }
      return next(error);
    }
  },
);

router.get(
  '/m11/loans/:loanId/schedule',
  authorize('loanOfficer', 'cashier', 'accountingOfficer'),
  authorizeModule('11', 'view'),
  async (req, res, next) => {
    try {
      return res.json(await loanRepaymentService.getLoanSchedule(req.params.loanId));
    } catch (error) {
      if (error instanceof loanRepaymentService.LoanRepaymentError) {
        return res.status(error.statusCode).json({ message: error.message, details: error.details });
      }
      return next(error);
    }
  },
);

router.post(
  '/m11/repayments',
  authorize('loanOfficer'),
  authorizeModule('11', 'create'),
  async (req, res, next) => {
    try {
      const input = parseStaffTransactionInput({
        ...req.body,
        idempotencyKey: req.get('Idempotency-Key') || req.body?.idempotencyKey,
      });
      const result = await loanRepaymentService.createPendingStaffRepayment(input, req.user);
      return res.status(result.idempotentReplay ? 200 : 201).json(result);
    } catch (error) {
      if (error instanceof TransactionValidationError) {
        return res.status(error.statusCode).json({ message: error.message });
      }
      if (error instanceof loanRepaymentService.LoanRepaymentError) {
        return res.status(error.statusCode).json({ message: error.message, details: error.details });
      }
      return next(error);
    }
  },
);

router.post(
  '/m11/repayments/:transactionId/post',
  authorize('cashier'),
  authorizeModule('11', 'post'),
  async (req, res, next) => {
    try {
      const result = await loanRepaymentService.postLoanRepayment(
        req.params.transactionId,
        req.user,
      );
      return res.json(result);
    } catch (error) {
      if (error instanceof loanRepaymentService.LoanRepaymentError) {
        return res.status(error.statusCode).json({ message: error.message, details: error.details });
      }
      return next(error);
    }
  },
);

router.post(
  '/m11/repayments/:transactionId/reversal-request',
  authorize('cashier'),
  authorizeModule('11', 'edit'),
  async (req, res, next) => {
    try {
      const result = await loanRepaymentService.requestRepaymentReversal({
        transactionId: req.params.transactionId,
        idempotencyKey: req.get('Idempotency-Key'),
        reason: req.body?.reason,
        actor: req.user,
      });
      return res.status(result.idempotentReplay ? 200 : 202).json(result);
    } catch (error) {
      if (error instanceof loanRepaymentService.LoanRepaymentError) {
        return res.status(error.statusCode).json({ message: error.message, details: error.details });
      }
      return next(error);
    }
  },
);

router.post(
  '/m11/repayments/:transactionId/reversal-review',
  authorize('accountingOfficer'),
  authorizeModule('11', 'approve'),
  async (req, res, next) => {
    try {
      return res.json(await loanRepaymentService.reviewRepaymentReversal({
        transactionId: req.params.transactionId,
        action: req.body?.action,
        reason: req.body?.reason,
        actor: req.user,
      }));
    } catch (error) {
      if (error instanceof loanRepaymentService.LoanRepaymentError) {
        return res.status(error.statusCode).json({ message: error.message, details: error.details });
      }
      return next(error);
    }
  },
);

router.get(
  '/bank-reconciliation/accounts',
  authorizeModule('10', 'view'),
  async (req, res, next) => {
    try {
      return res.json(await bankReconciliationService.listBankAccounts());
    } catch (error) {
      if (error instanceof BankReconciliationError) {
        return res.status(error.statusCode).json({ message: error.message, details: error.details });
      }
      return next(error);
    }
  },
);

router.post(
  '/bank-reconciliation/accounts',
  authorize('accountingOfficer'),
  authorizeModule('05', 'administer'),
  async (req, res, next) => {
    try {
      return res.status(201).json(await bankReconciliationService.createBankAccount(req.body, req.user));
    } catch (error) {
      if (error instanceof BankReconciliationError) {
        return res.status(error.statusCode).json({ message: error.message, details: error.details });
      }
      return next(error);
    }
  },
);

router.patch(
  '/bank-reconciliation/accounts/:accountId',
  authorize('accountingOfficer'),
  authorizeModule('05', 'administer'),
  async (req, res, next) => {
    try {
      return res.json(await bankReconciliationService.updateBankAccount(
        req.params.accountId,
        req.body,
        req.user,
      ));
    } catch (error) {
      if (error instanceof BankReconciliationError) {
        return res.status(error.statusCode).json({ message: error.message, details: error.details });
      }
      return next(error);
    }
  },
);

router.post(
  '/bank-reconciliation/statements',
  express.raw({ type: ['text/csv', 'application/csv'], limit: '10mb' }),
  async (req, res, next) => {
    if (
      !hasPermission(req.user?.role, '10', 'reconcile') &&
      !hasPermission(req.user?.role, '10', 'approve')
    ) {
      return res.status(403).json({ message: 'Insufficient permissions.' });
    }
    try {
      const result = await bankStatementService.importStatement({
        bankAccountId: req.query.bankAccountId,
        period: req.query.period,
        openingBalance: req.query.openingBalance,
        closingBalance: req.query.closingBalance,
        fileName: req.query.fileName,
        idempotencyKey: req.get('Idempotency-Key'),
        supersedesStatementId: req.query.supersedesStatementId,
        correctionReason: req.query.correctionReason,
        csvBuffer: req.body,
        actor: req.user,
      });
      return res.status(result.duplicate ? 200 : 201).json(result);
    } catch (error) {
      if (
        error instanceof BankReconciliationError ||
        error.name === 'BankReconciliationValidationError'
      ) {
        return res.status(error.statusCode || 400).json({ message: error.message, details: error.details });
      }
      return next(error);
    }
  },
);

router.get(
  '/bank-reconciliation/statements',
  authorizeModule('10', 'view'),
  async (req, res, next) => {
    try {
      return res.json(await bankStatementService.listStatements(req.query));
    } catch (error) {
      if (error instanceof BankReconciliationError || error.name === 'BankReconciliationValidationError') {
        return res.status(error.statusCode || 400).json({ message: error.message, details: error.details });
      }
      return next(error);
    }
  },
);

router.get(
  '/bank-reconciliation/reconciliations',
  authorizeModule('10', 'view'),
  async (req, res, next) => {
    try {
      return res.json(await bankReconciliationService.listReconciliations(req.query));
    } catch (error) {
      if (error instanceof BankReconciliationError) {
        return res.status(error.statusCode).json({ message: error.message, details: error.details });
      }
      return next(error);
    }
  },
);

router.post(
  '/bank-reconciliation/reconciliations',
  authorizeModule('10', 'reconcile'),
  async (req, res, next) => {
    try {
      return res.status(201).json(await bankReconciliationService.createReconciliation({
        ...req.body,
        actor: req.user,
      }));
    } catch (error) {
      if (error instanceof BankReconciliationError || error.name === 'AccountingError') {
        return res.status(error.statusCode || 500).json({ message: error.message, details: error.details });
      }
      return next(error);
    }
  },
);

router.get(
  '/bank-reconciliation/reconciliations/:runId',
  authorizeModule('10', 'view'),
  async (req, res, next) => {
    try {
      return res.json(await bankReconciliationService.getReconciliation(req.params.runId));
    } catch (error) {
      if (error instanceof BankReconciliationError || error.name === 'AccountingError') {
        return res.status(error.statusCode || 500).json({ message: error.message, details: error.details });
      }
      return next(error);
    }
  },
);

router.post(
  '/bank-reconciliation/reconciliations/:runId/operations',
  authorizeModule('10', 'reconcile'),
  async (req, res, next) => {
    try {
      return res.status(201).json(await bankReconciliationService.applyOperation({
        ...req.body,
        runId: req.params.runId,
        idempotencyKey: req.get('Idempotency-Key') || req.body?.idempotencyKey,
        actor: req.user,
      }));
    } catch (error) {
      if (error instanceof BankReconciliationError || error.name === 'AccountingError') {
        return res.status(error.statusCode || 500).json({ message: error.message, details: error.details });
      }
      return next(error);
    }
  },
);

router.post(
  '/bank-reconciliation/reconciliations/:runId/submit',
  authorizeModule('10', 'verify'),
  async (req, res, next) => {
    try {
      return res.json(await bankReconciliationService.submitReconciliation({
        runId: req.params.runId,
        actor: req.user,
      }));
    } catch (error) {
      if (error instanceof BankReconciliationError || error.name === 'AccountingError') {
        return res.status(error.statusCode || 500).json({ message: error.message, details: error.details });
      }
      return next(error);
    }
  },
);

router.post(
  '/bank-reconciliation/reconciliations/:runId/review',
  authorizeModule('10', 'approve'),
  async (req, res, next) => {
    try {
      return res.json(await bankReconciliationService.reviewReconciliation({
        runId: req.params.runId,
        action: req.body?.action,
        reason: req.body?.reason,
        actor: req.user,
      }));
    } catch (error) {
      if (error instanceof BankReconciliationError || error.name === 'AccountingError') {
        return res.status(error.statusCode || 500).json({ message: error.message, details: error.details });
      }
      return next(error);
    }
  },
);

router.post(
  '/bank-reconciliation/reconciliations/:runId/reopen',
  authorizeModule('10', 'approve'),
  async (req, res, next) => {
    try {
      return res.status(201).json(await bankReconciliationService.reopenReconciliation({
        ...req.body,
        runId: req.params.runId,
        actor: req.user,
      }));
    } catch (error) {
      if (error instanceof BankReconciliationError || error.name === 'AccountingError') {
        return res.status(error.statusCode || 500).json({ message: error.message, details: error.details });
      }
      return next(error);
    }
  },
);

module.exports = router;
