const mongoose = require('mongoose');
const { randomUUID } = require('crypto');
const Loan = require('../loans/Loan');
const LoanProduct = require('../loans/LoanProduct');
const RepaymentSchedule = require('../loans/RepaymentSchedule');
const Transaction = require('../payments/Transaction');
const { ALLOWED_PAYMENT_METHODS } = require('../payments/paymentMethods');
const {
  POLICY_CONSTANTS,
  centsToDecimalString,
  centsToNumber,
  computeClaseccoLoan,
  toCentsStrict,
} = require('./loanComputationService');

function decimalValue(value) {
  const parsed = Number(value == null ? 0 : value.toString());
  return Number.isFinite(parsed) ? parsed : 0;
}

function isModelQueryAvailable(model, methodName) {
  return (
    mongoose.connection?.readyState === 1 ||
    (model && model[methodName] !== mongoose.Model[methodName])
  );
}

function serializeLoan(loan) {
  return {
    id: loan.loanId,
    productName: loan.loanProductId?.name || 'Loan application',
    requestedAmount: decimalValue(loan.requestedAmount),
    approvedAmount: decimalValue(loan.approvedAmount),
    releasedAmount: decimalValue(loan.releasedAmount),
    interestAmount: decimalValue(loan.interestAmount),
    monthlyAmortization: decimalValue(loan.monthlyAmortization),
    remainingBalance: decimalValue(loan.remainingBalance),
    loanTerm: loan.loanTerm,
    loanPurpose: loan.loanPurpose || '',
    applicationDetails: loan.applicationDetails || {},
    supportingDocuments: loan.supportingDocuments || {},
    applicationDate: loan.applicationDate,
    nextDueDate: loan.nextDueDate,
    releaseDate: loan.releaseDate,
    status: loan.status,
  };
}

async function getDashboard(user, account) {
  const [transactions, loans] = await Promise.all([
    Transaction.find({ userId: user._id })
      .select('transactionId referenceNumber transactionType amount paymentMethod description status transactionDate relatedLoanId')
      .sort({ transactionDate: -1 })
      .limit(10)
      .lean(),
    Loan.find({ userId: user._id })
      .select('loanId loanProductId requestedAmount approvedAmount releasedAmount interestAmount monthlyAmortization remainingBalance loanTerm status applicationDate nextDueDate releaseDate')
      .populate('loanProductId', 'name')
      .sort({ applicationDate: -1 })
      .limit(10)
      .lean(),
  ]);
  return {
    member: {
      id: user.userId,
      memberId: user.memberId || account.memberId,
      name: [user.firstName, user.middleName, user.lastName].filter(Boolean).join(' ').trim(),
      email: user.email,
      phoneNumber: user.phoneNumber || '',
      membershipDate: user.membershipDate,
      membershipStatus: user.membershipStatus,
      accountStatus: account.accountStatus,
      profileCompletionStatus: user.profileCompletionStatus,
    },
    shareCapital: decimalValue(account.shareCapital),
    savingsBalance: decimalValue(account.savingsBalance),
    availableBalance: decimalValue(account.availableBalance),
    activeLoanBalance: decimalValue(account.activeLoanBalance),
    outstandingLoanBalance: decimalValue(account.outstandingLoanBalance),
    totalRepayments: decimalValue(account.totalRepayments),
    recentTransactions: transactions.map((transaction) => ({
      id: transaction.transactionId,
      referenceNumber: transaction.referenceNumber,
      transactionType: transaction.transactionType,
      amount: decimalValue(transaction.amount),
      paymentMethod: transaction.paymentMethod,
      description: transaction.description,
      status: transaction.status,
      transactionDate: transaction.transactionDate,
    })),
    loans: loans.map(serializeLoan),
  };
}

async function getApplications(userId) {
  const loans = await Loan.find({ userId })
    .select('loanId loanProductId requestedAmount approvedAmount releasedAmount interestAmount monthlyAmortization remainingBalance loanTerm loanPurpose applicationDetails supportingDocuments applicationDate nextDueDate releaseDate status')
    .populate('loanProductId', 'name')
    .sort({ applicationDate: -1 })
    .lean();
  return { records: loans.map(serializeLoan) };
}

async function getRepayments(userId) {
  const loans = await Loan.find({
    userId,
    status: { $in: ['Active', 'Overdue', 'Paid'] },
    releasedAmount: { $gt: mongoose.Types.Decimal128.fromString('0') },
    releaseDate: { $ne: null },
  }).select('_id loanId releasedAmount remainingBalance loanTerm').lean();
  const loanObjectIds = loans.map((loan) => loan._id);
  const loanByObjectId = new Map(
    loans.map((loan) => [loan._id.toString(), loan]),
  );
  const [schedules, payments] = await Promise.all([
    loanObjectIds.length
      ? RepaymentSchedule.find({ loanId: { $in: loanObjectIds } })
          .select('loanId dueDate principalAmount interestAmount totalAmortization paidAmount remainingAmount paymentStatus')
          .sort({ dueDate: 1 })
          .lean()
      : [],
    Transaction.find({ userId, transactionType: 'Loan Repayment' })
      .select('transactionId referenceNumber amount paymentMethod status transactionDate relatedLoanId')
      .sort({ transactionDate: -1 })
      .lean(),
  ]);

  const schedulesByLoan = new Map();
  for (const schedule of schedules) {
    const loanObjectId = schedule.loanId.toString();
    const loanSchedules = schedulesByLoan.get(loanObjectId) || [];
    loanSchedules.push(schedule);
    schedulesByLoan.set(loanObjectId, loanSchedules);
  }

  const scheduleRecords = [];
  for (const [loanObjectId, loanSchedules] of schedulesByLoan) {
    const loan = loanByObjectId.get(loanObjectId);
    if (!loan) continue;
    const totalRepaymentCents = loanSchedules.reduce(
      (sum, schedule) =>
        sum + Math.round(decimalValue(schedule.totalAmortization) * 100),
      0,
    );
    const totalRepaymentAmount = totalRepaymentCents / 100;
    loanSchedules.forEach((schedule, index) => {
      scheduleRecords.push({
        id: `schedule-${schedule._id}`,
        type: 'schedule',
        loanId: loan.loanId,
        date: schedule.dueDate,
        principalAmount: decimalValue(schedule.principalAmount),
        interestAmount: decimalValue(schedule.interestAmount),
        amount: decimalValue(schedule.totalAmortization),
        paidAmount: decimalValue(schedule.paidAmount),
        remainingAmount: decimalValue(schedule.remainingAmount),
        originalLoanAmount: decimalValue(loan.releasedAmount),
        loanRemainingBalance: decimalValue(loan.remainingBalance),
        totalRepaymentAmount,
        installmentNumber: index + 1,
        installmentCount: loan.loanTerm,
        status: schedule.paymentStatus,
        referenceNumber: '',
        paymentMethod: '',
      });
    });
  }

  const records = [
    ...scheduleRecords,
    ...payments.map((payment) => ({
      id: payment.transactionId,
      type: 'payment',
      loanId: payment.relatedLoanId
        ? loanByObjectId.get(payment.relatedLoanId.toString())?.loanId || ''
        : '',
      date: payment.transactionDate,
      principalAmount: 0,
      interestAmount: 0,
      amount: decimalValue(payment.amount),
      paidAmount: decimalValue(payment.amount),
      remainingAmount: null,
      status: payment.status,
      referenceNumber: payment.referenceNumber,
      paymentMethod: payment.paymentMethod,
    })),
  ].sort((a, b) => new Date(b.date).getTime() - new Date(a.date).getTime());
  return { records };
}

async function getLoanProducts() {
  const products = await LoanProduct.find({ status: 'Active' })
    .select('name minimumAmount maximumAmount interestRate maximumTermMonths shareCapitalMultiplier eligibilityRequirements')
    .sort({ name: 1 })
    .lean();

  const uniqueMap = new Map();
  for (const product of products) {
    const key = product.name.toLowerCase().replace(/-/g, ' ').replace(/\s+/g, ' ').trim();
    if (!uniqueMap.has(key)) {
      uniqueMap.set(key, product);
    }
  }

  return Array.from(uniqueMap.values()).map((product) => ({
    id: product._id.toString(),
    name: product.name,
    minimumAmount: decimalValue(product.minimumAmount),
    maximumAmount: decimalValue(product.maximumAmount),
    interestRate: decimalValue(product.interestRate),
    maximumTermMonths: product.maximumTermMonths,
    shareCapitalMultiplier: decimalValue(product.shareCapitalMultiplier),
    eligibilityRequirements: product.eligibilityRequirements || [],
  }));
}

async function getEligibility(user, account) {
  const products = await LoanProduct.find({ status: 'Active' })
    .select('name eligibilityRequirements')
    .sort({ name: 1 })
    .lean();
  const shareCapital = decimalValue(account.shareCapital);
  const savingsBalance = decimalValue(account.savingsBalance);
  const outstanding = decimalValue(account.outstandingLoanBalance);

  let hasOverdueLoan = false;
  if (user._id && isModelQueryAvailable(Loan, 'findOne')) {
    const overdue = await Loan.findOne({ userId: user._id, status: 'Overdue' })
      .select('_id')
      .lean();
    hasOverdueLoan = Boolean(overdue);
  }

  const reasons = [];
  if (user.membershipStatus !== 'Active') {
    reasons.push('Active membership is required.');
  }
  if (account.accountStatus !== 'Active') {
    reasons.push('Active financial account status is required.');
  }
  if (savingsBalance < POLICY_CONSTANTS.MIN_SAVINGS_BALANCE) {
    reasons.push(
      `Maintaining savings balance of at least ₱${POLICY_CONSTANTS.MIN_SAVINGS_BALANCE.toFixed(2)} is required.`,
    );
  }
  if (shareCapital < POLICY_CONSTANTS.INITIAL_SHARE_CAPITAL) {
    reasons.push(
      `Initial share capital of at least ₱${POLICY_CONSTANTS.INITIAL_SHARE_CAPITAL.toFixed(2)} is required.`,
    );
  }
  if (hasOverdueLoan) {
    reasons.push('Past-due loan account must be settled before applying for a new loan.');
  }

  const eligible = reasons.length === 0;
  return {
    status: eligible ? 'Eligible' : 'Not Eligible',
    eligible,
    memberId: user.memberId || account.memberId,
    membershipStatus: user.membershipStatus,
    accountStatus: account.accountStatus,
    shareCapital,
    savingsBalance,
    outstandingLoanBalance: outstanding,
    productRequirements: products.map((product) => ({
      productName: product.name,
      requirements: product.eligibilityRequirements || [],
    })),
    message: eligible
      ? 'Member meets CLASECCO 2026 baseline requirements (Active standing, ₱2,000+ maintaining savings, share capital, and no overdue balance).'
      : reasons.join(' '),
  };
}

class MemberApplicationError extends Error {
  constructor(statusCode, message) {
    super(message);
    this.statusCode = statusCode;
  }
}

async function submitRepayment(user, account, body) {
  const loanId = String(body.loanId || '').trim();
  const amountCents = toCentsStrict(body.amount);
  const paymentMethod = String(body.paymentMethod || '').trim();
  const rawIdempotencyKey = body.idempotencyKey == null ? '' : String(body.idempotencyKey).trim();

  if (!loanId || amountCents == null || amountCents <= 0 || !paymentMethod) {
    throw new MemberApplicationError(
      400,
      'A valid active loan, positive amount (up to 2 decimal places), and payment method are required.',
    );
  }
  if (!ALLOWED_PAYMENT_METHODS.includes(paymentMethod)) {
    throw new MemberApplicationError(400, 'Selected payment method is not permitted.');
  }
  if (rawIdempotencyKey && !/^[A-Za-z0-9_-]{8,128}$/.test(rawIdempotencyKey)) {
    throw new MemberApplicationError(400, 'Invalid repayment idempotency key.');
  }
  if (user.membershipStatus && user.membershipStatus !== 'Active') {
    throw new MemberApplicationError(403, 'An active membership is required to submit repayments.');
  }
  if (account.accountStatus && account.accountStatus !== 'Active') {
    throw new MemberApplicationError(403, 'An active financial account is required to submit repayments.');
  }

  const verifiedMemberId = user.memberId || account.memberId;
  const loan = await Loan.findOne({
    loanId,
    userId: user._id,
    memberId: verifiedMemberId,
    status: { $in: ['Active', 'Overdue'] },
  });
  if (!loan) {
    throw new MemberApplicationError(404, 'The selected loan is not an active released loan.');
  }
  if (decimalValue(loan.releasedAmount) <= 0 || !loan.releaseDate) {
    throw new MemberApplicationError(409, 'The loan has not been released.');
  }

  const outstandingCents = Math.round(decimalValue(loan.remainingBalance) * 100);
  if (outstandingCents <= 0) {
    throw new MemberApplicationError(409, 'The loan has no outstanding balance.');
  }

  // Idempotency replay protection
  if (rawIdempotencyKey && isModelQueryAvailable(Transaction, 'findOne')) {
    const existing = await Transaction.findOne({
      userId: user._id,
      idempotencyKey: rawIdempotencyKey,
    });
    if (existing) {
      const existingCents = Math.round(decimalValue(existing.amount) * 100);
      if (
        String(existing.relatedLoanId) !== String(loan._id) ||
        existingCents !== amountCents ||
        existing.paymentMethod !== paymentMethod
      ) {
        throw new MemberApplicationError(
          409,
          'Idempotency key was already used for a different repayment payload.',
        );
      }
      return {
        id: existing.transactionId,
        referenceNumber: existing.referenceNumber,
        loanId: loan.loanId,
        amount: centsToNumber(existingCents),
        paymentMethod: existing.paymentMethod,
        status: existing.status,
        idempotentReplay: true,
      };
    }
  }

  // Pending repayment exposure check to prevent over-queuing or double-spend races
  let pendingCents = 0;
  if (isModelQueryAvailable(Transaction, 'find')) {
    const pendingPayments = await Transaction.find({
      userId: user._id,
      relatedLoanId: loan._id,
      transactionType: 'Loan Repayment',
      status: { $in: ['Pending', 'For Verification'] },
    }).select('amount').lean();
    pendingCents = pendingPayments.reduce(
      (sum, item) => sum + Math.round(decimalValue(item.amount) * 100),
      0,
    );
  }

  if (amountCents > outstandingCents) {
    throw new MemberApplicationError(400, 'The payment amount exceeds the outstanding balance.');
  }
  if (pendingCents + amountCents > outstandingCents) {
    const availableCents = Math.max(outstandingCents - pendingCents, 0);
    throw new MemberApplicationError(
      400,
      `Pending repayments total ₱${centsToDecimalString(pendingCents)}. Maximum additional repayment allowed is ₱${centsToDecimalString(availableCents)}.`,
    );
  }

  const referenceNumber = `RCP-${randomUUID()}`;
  const payload = {
    transactionId: `TXN-${randomUUID()}`,
    referenceNumber,
    userId: user._id,
    memberId: verifiedMemberId,
    transactionType: 'Loan Repayment',
    category: 'Loan',
    amount: mongoose.Types.Decimal128.fromString(centsToDecimalString(amountCents)),
    paymentMethod,
    description: String(body.description || 'Member loan repayment submission').trim().slice(0, 200),
    relatedLoanId: loan._id,
    createdBy: user._id,
    createdByRole: 'member',
    status: 'Pending',
  };
  if (rawIdempotencyKey) {
    payload.idempotencyKey = rawIdempotencyKey;
  }

  const transaction = await Transaction.create(payload);
  return {
    id: transaction.transactionId,
    referenceNumber: transaction.referenceNumber,
    loanId: loan.loanId,
    amount: centsToNumber(amountCents),
    paymentMethod,
    status: transaction.status,
  };
}

async function submitApplication(user, account, body) {
  const productId = String(body.loanProductId || '').trim();
  const amountCents = toCentsStrict(body.requestedAmount);
  const loanTerm = Number(body.loanTerm);
  const loanPurpose = String(body.loanPurpose || '').trim();
  const rawDetails =
    body.applicationDetails && typeof body.applicationDetails === 'object'
      ? body.applicationDetails
      : {};
  const supportingDocuments =
    body.supportingDocuments && typeof body.supportingDocuments === 'object'
      ? body.supportingDocuments
      : {};

  if (!mongoose.isValidObjectId(productId)) {
    throw new MemberApplicationError(400, 'Select a valid active loan product.');
  }
  if (
    amountCents == null ||
    amountCents <= 0 ||
    !Number.isInteger(loanTerm) ||
    loanTerm <= 0 ||
    !loanPurpose
  ) {
    throw new MemberApplicationError(
      400,
      'A valid amount (up to 2 decimal places), loan term, and purpose are required.',
    );
  }

  if (user.membershipStatus && user.membershipStatus !== 'Active') {
    throw new MemberApplicationError(403, 'An active membership is required to apply for a loan.');
  }
  if (account.accountStatus && account.accountStatus !== 'Active') {
    throw new MemberApplicationError(403, 'An active financial account is required to apply for a loan.');
  }

  if (user._id && isModelQueryAvailable(Loan, 'findOne')) {
    const overdueLoan = await Loan.findOne({
      userId: user._id,
      status: 'Overdue',
    }).select('loanId').lean();
    if (overdueLoan) {
      throw new MemberApplicationError(
        409,
        `Loan applications are placed on hold while past-due loan ${overdueLoan.loanId} remains unpaid.`,
      );
    }
  }

  const product = await LoanProduct.findOne({ _id: productId, status: 'Active' });
  if (!product) {
    throw new MemberApplicationError(404, 'The selected loan product is not available.');
  }
  const minCents = Math.round(decimalValue(product.minimumAmount) * 100);
  const maxCents = Math.round(decimalValue(product.maximumAmount) * 100);
  if (amountCents < minCents || amountCents > maxCents) {
    throw new MemberApplicationError(400, "Requested amount is outside this product's configured range.");
  }
  if (loanTerm > product.maximumTermMonths) {
    throw new MemberApplicationError(400, "Loan term exceeds this product's configured maximum.");
  }

  const requestedAmount = centsToNumber(amountCents);
  const computation = computeClaseccoLoan({
    productName: product.name,
    loanAmount: requestedAmount,
    termMonths: loanTerm,
    interestRate: decimalValue(product.interestRate),
  });

  // Never trust client-supplied capital, savings, computation, or approval fields
  const {
    totalShareCapital: _ignoredShare,
    totalSavings: _ignoredSavings,
    computation: _ignoredComputation,
    status: _ignoredStatus,
    approvedAmount: _ignoredApproved,
    releasedAmount: _ignoredReleased,
    ...safeClientDetails
  } = rawDetails;

  const verifiedShareCapital = decimalValue(account.shareCapital);
  const verifiedSavings = decimalValue(account.savingsBalance);
  const sanitizedDetails = {
    ...safeClientDetails,
    loanPurpose,
    totalShareCapital: verifiedShareCapital.toFixed(2),
    totalSavings: verifiedSavings.toFixed(2),
    computation: {
      policyKey: computation.policyKey,
      upfrontInterest: computation.upfrontInterest,
      notarialFee: computation.notarialFee,
      serviceFee: computation.serviceFee,
      shareDeduction: computation.shareDeduction,
      savingsDeduction: computation.savingsDeduction,
      lpfDeduction: computation.lpfDeduction,
      totalDeduction: computation.totalDeduction,
      netProceeds: computation.netAmount,
      totalInterest: computation.totalInterest,
      amortizedInterest: computation.amortizedInterest,
      totalPayableAmount: computation.totalPayableAmount,
      principalPerMonth: computation.principalPerMonth,
      interestPerMonth: computation.interestPerMonth,
      monthlyShare: computation.share,
      monthlySavings: computation.savings,
      loanOnlyPerMonth: computation.loanOnlyPerMonth,
      totalPayablePerMonth: computation.totalPayablePerMonth,
      totalPayablePerQuincena: computation.totalPayablePerQuincena,
      requiredShareCapital: computation.requiredShareCapital,
      requiredSavings: computation.requiredSavings,
      requiredCoMakers: computation.requiredCoMakers,
    },
  };

  const loan = await Loan.create({
    loanId: `LOAN-${randomUUID()}`,
    userId: user._id,
    memberId: user.memberId || account.memberId,
    loanProductId: product._id,
    requestedAmount: mongoose.Types.Decimal128.fromString(centsToDecimalString(amountCents)),
    approvedAmount: mongoose.Types.Decimal128.fromString('0'),
    releasedAmount: mongoose.Types.Decimal128.fromString('0'),
    interestRate: product.interestRate,
    interestAmount: mongoose.Types.Decimal128.fromString(computation.amortizedInterest),
    penaltyAmount: mongoose.Types.Decimal128.fromString('0'),
    remainingBalance: mongoose.Types.Decimal128.fromString('0'),
    monthlyAmortization: mongoose.Types.Decimal128.fromString(computation.loanOnlyPerMonth),
    loanTerm,
    loanPurpose,
    applicationDetails: sanitizedDetails,
    supportingDocuments,
    applicationDate: new Date(),
    status: 'Submitted',
  });
  return serializeLoan({
    ...loan.toObject(),
    loanProductId: { name: product.name },
  });
}

module.exports = {
  ALLOWED_PAYMENT_METHODS,
  MemberApplicationError,
  getApplications,
  getDashboard,
  getEligibility,
  getLoanProducts,
  getRepayments,
  submitApplication,
  submitRepayment,
};
