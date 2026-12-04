const express = require('express');
const jwt = require('jsonwebtoken');
const User = require('../users/User');
const Account = require('../users/Account');
const AuditLog = require('../audit/AuditLog');
const Loan = require('../loans/Loan');
const Transaction = require('../payments/Transaction');
const {
  getAllowedStagingEmails,
  requireStagingAccess,
} = require('./stagingConfig');
const { LoanReleaseError, releaseApprovedLoan } = require('../cooperative/loanReleaseService');
const { buildEffectivePermissions, hasPermission } = require('../auth/permissions');
const { AccountingError } = require('../accounting/accountingService');
const { LoanStatusError, updateLoanStatus } = require('../loans/loanStatusService');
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
const loanRepaymentService = require('../loans/loanRepaymentService');
const {
  TransactionValidationError,
  parseStaffTransactionInput,
} = require('../payments/transactionValidation');

const router = express.Router();

router.use(requireStagingAccess);

const ALLOWED_ROLES = ['member', 'loanOfficer', 'accountingOfficer', 'bookkeepingOfficer', 'cashier', 'headAdmin'];

function decimalValue(value) {
  if (value == null) return 0;
  const parsed = Number(value.toString());
  return Number.isFinite(parsed) ? parsed : 0;
}

async function authenticateStagingEmployee(req, res, next) {
  const authorization = req.headers.authorization;
  if (!authorization?.startsWith('Bearer ')) {
    return res.status(401).json({ message: 'Staging authentication required.' });
  }
  try {
    const payload = jwt.verify(
      authorization.slice(7),
      process.env.JWT_SECRET || 'development-only-change-me',
      {
        issuer: 'mais-coop',
        audience: 'mais-coop-staging',
      },
    );
    if (!ALLOWED_ROLES.includes(payload.role)) {
      return res.status(403).json({ message: 'Insufficient staging permissions.' });
    }
    const user = await User.findById(payload.sub);
    if (!user || user.accountStatus !== 'Active') {
      return res.status(403).json({ message: 'Staging account is inactive.' });
    }
    if (!getAllowedStagingEmails().includes(String(user.email || '').trim().toLowerCase())) {
      return res.status(403).json({ message: 'Staging account is not allowlisted.' });
    }
    req.stagingUser = user;
    next();
  } catch (_error) {
    return res.status(401).json({ message: 'Staging session expired or invalid.' });
  }
}

function designatedAccountFilter() {
  const allowedEmails = getAllowedStagingEmails();
  return { email: { $in: allowedEmails } };
}

function isEligibleStagingUser(user) {
  const allowedEmails = getAllowedStagingEmails();
  const email = String(user.email || '').trim().toLowerCase();
  return allowedEmails.includes(email);
}

function stagingEligibility(user) {
  if (user.accountStatus !== 'Active') {
    return { eligible: false, reason: 'inactive_account' };
  }
  if (user.role === 'member' && user.membershipStatus !== 'Active') {
    return { eligible: false, reason: 'inactive_membership' };
  }
  if (!isEligibleStagingUser(user)) {
    return { eligible: false, reason: 'not_allowlisted' };
  }
  return { eligible: true, reason: null };
}

function createAccessToken(user) {
  return jwt.sign(
    {
      sub: user._id.toString(),
      userId: user.userId,
      memberId: user.memberId || '',
      role: user.role,
      staging: true,
      tokenPurpose: 'staging',
    },
    process.env.JWT_SECRET || 'development-only-change-me',
    {
      expiresIn: process.env.STAGING_JWT_EXPIRES_IN || '2h',
      issuer: 'mais-coop',
      audience: 'mais-coop-staging',
    },
  );
}

function serializeUser(user) {
  return {
    id: user.userId,
    memberId: user.memberId || '',
    name: [user.firstName, user.middleName, user.lastName].filter(Boolean).join(' ').trim(),
    email: user.email || '',
    role: user.role,
    membershipStatus: user.membershipStatus || 'Active',
    accountStatus: user.accountStatus || 'Active',
  };
}

router.get('/accounts', async (req, res) => {
  try {
    const { search = '', role = '', status = '', page = '1', limit = '20' } = req.query;
    const pageNumber = Number.isInteger(Number(page)) ? Math.max(Number(page), 1) : 1;
    const pageSize = Number.isInteger(Number(limit)) ? Math.min(Math.max(Number(limit), 1), 100) : 20;

    const filter = designatedAccountFilter();
    if (role && role !== 'all') {
      if (!ALLOWED_ROLES.includes(role)) {
        return res.status(400).json({ message: 'Invalid role filter.' });
      }
      filter.role = role;
    }
    if (status && status !== 'all') {
      if (!['Active', 'Inactive', 'Suspended'].includes(status)) {
        return res.status(400).json({ message: 'Invalid status filter.' });
      }
      filter.$or = [
        { membershipStatus: status },
        { accountStatus: status },
      ];
    }
    if (String(search).trim()) {
      const escaped = String(search).trim().replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
      const searchRegex = new RegExp(escaped, 'i');
      filter.$and = [{
        $or: [
          { firstName: searchRegex },
          { middleName: searchRegex },
          { lastName: searchRegex },
          { userId: searchRegex },
          { memberId: searchRegex },
          { email: searchRegex },
          { role: searchRegex },
        ],
      }];
    }

    const total = await User.countDocuments(filter);
    const users = await User.find(filter)
      .select('userId memberId firstName middleName lastName email role membershipStatus accountStatus lastLoginAt')
      .sort({ role: 1, firstName: 1 })
      .skip((pageNumber - 1) * pageSize)
      .limit(pageSize);

    const accounts = await Account.find({ userId: { $in: users.map((user) => user._id) } })
      .select('userId accountStatus');
    const accountStatusByUser = new Map(
      accounts.map((account) => [account.userId.toString(), account.accountStatus]),
    );

    const records = users.map((user) => {
      const effectiveAccountStatus =
        accountStatusByUser.get(user._id.toString()) || user.accountStatus || 'Active';
      const eligibility = stagingEligibility({
        ...user.toObject(),
        accountStatus: effectiveAccountStatus,
      });
      return {
        id: user.userId,
        memberId: user.memberId || '',
        name: [user.firstName, user.middleName, user.lastName].filter(Boolean).join(' ').trim(),
        email: user.email || '',
        role: user.role,
        membershipStatus: user.membershipStatus || 'Active',
        accountStatus: effectiveAccountStatus,
        stagingEligible: eligibility.eligible,
        stagingEligibilityReason: eligibility.reason,
        lastLoginAt: user.lastLoginAt || null,
      };
    });

    res.json({
      records,
      pagination: {
        page: pageNumber,
        limit: pageSize,
        total,
        pages: Math.max(Math.ceil(total / pageSize), 1),
      },
    });
  } catch (error) {
    console.error('Staging accounts retrieval failed:', error.message);
    res.status(500).json({ message: 'Failed to retrieve staging accounts.' });
  }
});

router.post('/access', async (req, res) => {
  try {
    const identifier = String(req.body.identifier || req.body.userId || req.body.memberId || req.body.email || '').trim();
    const requestedRole = String(req.body.role || '').trim();
    if (!identifier && !requestedRole) {
      return res.status(400).json({ message: 'Account identifier or role is required.' });
    }
    if (requestedRole && !ALLOWED_ROLES.includes(requestedRole)) {
      return res.status(400).json({ message: 'Invalid staging role.' });
    }

    const allowlist = getAllowedStagingEmails();
    let user;
    if (identifier) {
      user = await User.findOne({
        email: { $in: allowlist },
        $or: [
          { userId: identifier },
          { memberId: identifier },
          { email: identifier.toLowerCase() },
        ],
      });
    } else {
      user = await User.findOne({
        email: { $in: allowlist },
        role: requestedRole,
        ...(requestedRole === 'member'
          ? { membershipStatus: 'Active' }
          : {}),
      }).sort({ userId: 1 });
    }

    if (!user) {
      return res.status(404).json({ message: 'Designated staging test account not found.' });
    }
    const account = await Account.findOne({ userId: user._id }).select('accountStatus');
    const effectiveAccountStatus = account?.accountStatus || user.accountStatus;
    const eligibility = stagingEligibility({
      ...user.toObject(),
      accountStatus: effectiveAccountStatus,
    });
    if (!eligibility.eligible) {
      const messages = {
        inactive_account: 'Selected staging account is inactive or suspended.',
        inactive_membership: 'Selected member has inactive or suspended membership.',
        not_allowlisted: 'Selected account is not eligible for staging access.',
      };
      return res.status(403).json({ message: messages[eligibility.reason] });
    }

    await User.updateOne({ _id: user._id }, { $set: { lastLoginAt: new Date() } });
    await AuditLog.create({
      auditId: `AUD-STAGING-${Date.now()}`,
      userId: user._id,
      employeeName: user.userId,
      role: user.role,
      action: 'Staging Easy Access Portal login',
      module: 'Staging Portal',
      affectedMemberId: user.memberId || user.userId,
      relatedRecordId: user._id.toString(),
      previousValue: null,
      newValue: `Accessed ${user.role} workspace via Staging Portal`,
      reason: 'Authorized testing and staging access',
    });

    res.json({
      accessToken: createAccessToken(user),
      user: serializeUser(user),
    });
  } catch (error) {
    console.error('Staging account access failed:', error.message);
    res.status(500).json({ message: 'Staging account access failed.' });
  }
});

router.get('/permissions', authenticateStagingEmployee, (req, res) => {
  res.json(buildEffectivePermissions(req.stagingUser));
});

router.get('/mdex/summary', authenticateStagingEmployee, async (req, res, next) => {
  if (!hasPermission(req.stagingUser.role, '09', 'view')) {
    return res.status(403).json({ message: 'Insufficient permissions.' });
  }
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
});

router.get('/m12/summary', authenticateStagingEmployee, async (req, res, next) => {
  if (
    !['accountingOfficer', 'headAdmin'].includes(req.stagingUser.role) ||
    !hasPermission(req.stagingUser.role, '12', 'view')
  ) {
    return res.status(403).json({ message: 'Insufficient permissions.' });
  }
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
});

router.get('/m12/trial-balance', authenticateStagingEmployee, async (req, res, next) => {
  if (
    req.stagingUser.role !== 'accountingOfficer' ||
    !hasPermission(req.stagingUser.role, '12', 'generate')
  ) {
    return res.status(403).json({ message: 'Insufficient permissions.' });
  }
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
});

router.get('/m12/trial-balance/export', authenticateStagingEmployee, async (req, res, next) => {
  if (
    req.stagingUser.role !== 'accountingOfficer' ||
    !hasPermission(req.stagingUser.role, '12', 'export')
  ) {
    return res.status(403).json({ message: 'Insufficient permissions.' });
  }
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
});

router.get('/m13/subsidiary-ledger/summary', authenticateStagingEmployee, async (req, res, next) => {
  if (
    !['bookkeepingOfficer', 'accountingOfficer', 'headAdmin'].includes(req.stagingUser.role) ||
    !hasPermission(req.stagingUser.role, '13', 'view')
  ) {
    return res.status(403).json({ message: 'Insufficient permissions.' });
  }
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
});

router.get('/m13/subsidiary-ledger/entries', authenticateStagingEmployee, async (req, res, next) => {
  if (
    !['bookkeepingOfficer', 'accountingOfficer', 'headAdmin'].includes(req.stagingUser.role) ||
    !hasPermission(req.stagingUser.role, '13', 'view')
  ) {
    return res.status(403).json({ message: 'Insufficient permissions.' });
  }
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
});

router.get('/m14/lpat/summary', authenticateStagingEmployee, async (req, res, next) => {
  if (!hasPermission(req.stagingUser.role, '14', 'view')) {
    return res.status(403).json({ message: 'Insufficient permissions.' });
  }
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
});

router.get('/m14/lpat/collections', authenticateStagingEmployee, async (req, res, next) => {
  if (!hasPermission(req.stagingUser.role, '14', 'generate')) {
    return res.status(403).json({ message: 'Insufficient permissions.' });
  }
  try {
    return res.json(await dcaLpatService.getCollectionActivity(req.query));
  } catch (error) {
    if (error instanceof dcaLpatService.DcaLpatError) {
      return res.status(error.statusCode).json({ message: error.message });
    }
    return next(error);
  }
});

router.get('/m14/lpat/verification', authenticateStagingEmployee, async (req, res, next) => {
  if (!hasPermission(req.stagingUser.role, '14', 'verify')) {
    return res.status(403).json({ message: 'Insufficient permissions.' });
  }
  try {
    return res.json(await dcaLpatService.getVerificationSummary(req.query));
  } catch (error) {
    if (error instanceof dcaLpatService.DcaLpatError) {
      return res.status(error.statusCode).json({ message: error.message });
    }
    return next(error);
  }
});

router.get('/m15/loan-monitor/loans', authenticateStagingEmployee, async (req, res, next) => {
  if (!hasPermission(req.stagingUser.role, '15', 'view')) {
    return res.status(403).json({ message: 'Insufficient permissions.' });
  }
  try {
    return res.json(await loanMonitorService.getLoanMonitorLoans(req.query));
  } catch (error) {
    if (error instanceof loanMonitorService.LoanMonitorError) {
      return res.status(error.statusCode).json({ message: error.message });
    }
    return next(error);
  }
});

router.get('/m15/loan-monitor/loans/:loanId/timeline', authenticateStagingEmployee, async (req, res, next) => {
  if (!hasPermission(req.stagingUser.role, '15', 'view')) {
    return res.status(403).json({ message: 'Insufficient permissions.' });
  }
  try {
    return res.json(await loanMonitorService.getLoanTimeline(req.params.loanId, req.query));
  } catch (error) {
    if (error instanceof loanMonitorService.LoanMonitorError) {
      return res.status(error.statusCode).json({ message: error.message });
    }
    return next(error);
  }
});

function stagingM10Actor(user) {
  return {
    ...user.toObject(),
    sub: String(user._id),
    userId: user.userId,
    role: user.role,
  };
}

function sendM10Error(error, res, next) {
  if (
    error instanceof BankReconciliationError ||
    error instanceof AccountingError ||
    error.name === 'BankReconciliationValidationError'
  ) {
    return res.status(error.statusCode || 400).json({
      message: error.message,
      details: error.details,
    });
  }
  return next(error);
}

router.get('/bank-reconciliation/accounts', authenticateStagingEmployee, async (req, res, next) => {
  if (!hasPermission(req.stagingUser.role, '10', 'view')) {
    return res.status(403).json({ message: 'Insufficient permissions.' });
  }
  try {
    return res.json(await bankReconciliationService.listBankAccounts());
  } catch (error) {
    return sendM10Error(error, res, next);
  }
});

router.post('/bank-reconciliation/accounts', authenticateStagingEmployee, async (req, res, next) => {
  if (
    req.stagingUser.role !== 'accountingOfficer' ||
    !hasPermission(req.stagingUser.role, '05', 'administer')
  ) {
    return res.status(403).json({ message: 'Insufficient permissions.' });
  }
  try {
    return res.status(201).json(await bankReconciliationService.createBankAccount(
      req.body,
      stagingM10Actor(req.stagingUser),
    ));
  } catch (error) {
    return sendM10Error(error, res, next);
  }
});

router.patch('/bank-reconciliation/accounts/:accountId', authenticateStagingEmployee, async (req, res, next) => {
  if (
    req.stagingUser.role !== 'accountingOfficer' ||
    !hasPermission(req.stagingUser.role, '05', 'administer')
  ) {
    return res.status(403).json({ message: 'Insufficient permissions.' });
  }
  try {
    return res.json(await bankReconciliationService.updateBankAccount(
      req.params.accountId,
      req.body,
      stagingM10Actor(req.stagingUser),
    ));
  } catch (error) {
    return sendM10Error(error, res, next);
  }
});

router.post(
  '/bank-reconciliation/statements',
  authenticateStagingEmployee,
  express.raw({ type: ['text/csv', 'application/csv'], limit: '10mb' }),
  async (req, res, next) => {
    const role = req.stagingUser.role;
    if (!hasPermission(role, '10', 'reconcile') && !hasPermission(role, '10', 'approve')) {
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
        actor: stagingM10Actor(req.stagingUser),
      });
      return res.status(result.duplicate ? 200 : 201).json(result);
    } catch (error) {
      return sendM10Error(error, res, next);
    }
  },
);

router.get('/bank-reconciliation/statements', authenticateStagingEmployee, async (req, res, next) => {
  if (!hasPermission(req.stagingUser.role, '10', 'view')) {
    return res.status(403).json({ message: 'Insufficient permissions.' });
  }
  try {
    return res.json(await bankStatementService.listStatements(req.query));
  } catch (error) {
    return sendM10Error(error, res, next);
  }
});

router.get('/bank-reconciliation/reconciliations', authenticateStagingEmployee, async (req, res, next) => {
  if (!hasPermission(req.stagingUser.role, '10', 'view')) {
    return res.status(403).json({ message: 'Insufficient permissions.' });
  }
  try {
    return res.json(await bankReconciliationService.listReconciliations(req.query));
  } catch (error) {
    return sendM10Error(error, res, next);
  }
});

router.post('/bank-reconciliation/reconciliations', authenticateStagingEmployee, async (req, res, next) => {
  if (!hasPermission(req.stagingUser.role, '10', 'reconcile')) {
    return res.status(403).json({ message: 'Insufficient permissions.' });
  }
  try {
    return res.status(201).json(await bankReconciliationService.createReconciliation({
      ...req.body,
      actor: stagingM10Actor(req.stagingUser),
    }));
  } catch (error) {
    return sendM10Error(error, res, next);
  }
});

router.get('/bank-reconciliation/reconciliations/:runId', authenticateStagingEmployee, async (req, res, next) => {
  if (!hasPermission(req.stagingUser.role, '10', 'view')) {
    return res.status(403).json({ message: 'Insufficient permissions.' });
  }
  try {
    return res.json(await bankReconciliationService.getReconciliation(req.params.runId));
  } catch (error) {
    return sendM10Error(error, res, next);
  }
});

router.post(
  '/bank-reconciliation/reconciliations/:runId/operations',
  authenticateStagingEmployee,
  async (req, res, next) => {
    if (!hasPermission(req.stagingUser.role, '10', 'reconcile')) {
      return res.status(403).json({ message: 'Insufficient permissions.' });
    }
    try {
      return res.status(201).json(await bankReconciliationService.applyOperation({
        ...req.body,
        runId: req.params.runId,
        idempotencyKey: req.get('Idempotency-Key') || req.body?.idempotencyKey,
        actor: stagingM10Actor(req.stagingUser),
      }));
    } catch (error) {
      return sendM10Error(error, res, next);
    }
  },
);

router.post(
  '/bank-reconciliation/reconciliations/:runId/submit',
  authenticateStagingEmployee,
  async (req, res, next) => {
    if (!hasPermission(req.stagingUser.role, '10', 'verify')) {
      return res.status(403).json({ message: 'Insufficient permissions.' });
    }
    try {
      return res.json(await bankReconciliationService.submitReconciliation({
        runId: req.params.runId,
        actor: stagingM10Actor(req.stagingUser),
      }));
    } catch (error) {
      return sendM10Error(error, res, next);
    }
  },
);

router.post(
  '/bank-reconciliation/reconciliations/:runId/review',
  authenticateStagingEmployee,
  async (req, res, next) => {
    if (!hasPermission(req.stagingUser.role, '10', 'approve')) {
      return res.status(403).json({ message: 'Insufficient permissions.' });
    }
    try {
      return res.json(await bankReconciliationService.reviewReconciliation({
        runId: req.params.runId,
        action: req.body?.action,
        reason: req.body?.reason,
        actor: stagingM10Actor(req.stagingUser),
      }));
    } catch (error) {
      return sendM10Error(error, res, next);
    }
  },
);

router.post(
  '/bank-reconciliation/reconciliations/:runId/reopen',
  authenticateStagingEmployee,
  async (req, res, next) => {
    if (!hasPermission(req.stagingUser.role, '10', 'approve')) {
      return res.status(403).json({ message: 'Insufficient permissions.' });
    }
    try {
      return res.status(201).json(await bankReconciliationService.reopenReconciliation({
        ...req.body,
        runId: req.params.runId,
        actor: stagingM10Actor(req.stagingUser),
      }));
    } catch (error) {
      return sendM10Error(error, res, next);
    }
  },
);

router.get('/dashboard', authenticateStagingEmployee, async (req, res) => {
  if (req.stagingUser.role === 'member') {
    return res.status(403).json({ message: 'Employee dashboard access is required.' });
  }
  const [memberCount, activeMemberCount, accounts, pendingLoans, activeLoans, transactions] =
    await Promise.all([
      User.countDocuments({ role: 'member' }),
      User.countDocuments({ role: 'member', membershipStatus: 'Active' }),
      Account.find(),
      Loan.countDocuments({
        status: {
          $in: [
            'Submitted',
            'Pending Review',
            'Under Evaluation',
            'For Verification',
            'For Pre-Audit',
            'For Final Approval',
          ],
        },
      }),
      Loan.countDocuments({ status: { $in: ['Active', 'Overdue', 'For Release'] } }),
      Transaction.find({ status: 'Posted' }),
    ]);
  const totalShareCapital = accounts.reduce(
    (sum, account) => sum + decimalValue(account.shareCapital),
    0,
  );
  const totalSavings = accounts.reduce(
    (sum, account) => sum + decimalValue(account.savingsBalance),
    0,
  );
  const outstandingLoans = accounts.reduce(
    (sum, account) => sum + decimalValue(account.outstandingLoanBalance),
    0,
  );
  const totalRepayments = accounts.reduce(
    (sum, account) => sum + decimalValue(account.totalRepayments),
    0,
  );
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

router.get('/loans', authenticateStagingEmployee, async (req, res) => {
  if (req.stagingUser.role === 'member') {
    const loans = await Loan.find({ userId: req.stagingUser._id })
      .populate('loanProductId', 'name')
      .sort({ applicationDate: -1 })
      .limit(200)
      .lean();
    return res.json(loans.map((loan) => ({
      loanId: loan.loanId,
      memberId: loan.memberId,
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
  }

  const loans = await Loan.find()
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

router.patch('/loans/:loanId/status', authenticateStagingEmployee, async (req, res, next) => {
  try {
    const result = await updateLoanStatus({
      loanId: req.params.loanId,
      status: req.body.status,
      remarks: req.body.remarks,
      approvedAmount: req.body.approvedAmount,
      actorId: req.stagingUser._id,
      actorUserId: req.stagingUser.userId,
      actorRole: req.stagingUser.role,
      auditIdPrefix: 'AUD-STAGING',
    });
    return res.json(result);
  } catch (error) {
    if (error instanceof LoanStatusError) {
      return res.status(error.statusCode).json({ message: error.message });
    }
    return next(error);
  }
});

router.post('/loans/:loanId/release', authenticateStagingEmployee, async (req, res, next) => {
  if (!['accountingOfficer', 'cashier', 'headAdmin'].includes(req.stagingUser.role)) {
    return res.status(403).json({ message: 'This staging role cannot release loans.' });
  }
  try {
    const result = await releaseApprovedLoan({
      loanId: req.params.loanId,
      releasedAmount: req.body.releasedAmount,
      nextDueDate: req.body.nextDueDate,
      releasedBy: req.stagingUser._id,
      employeeName: req.stagingUser.userId,
      role: req.stagingUser.role,
      auditIdPrefix: 'AUD-STAGING',
    });
    return res.json(result);
  } catch (error) {
    if (error instanceof LoanReleaseError) {
      return res.status(error.statusCode).json({ message: error.message });
    }
    return next(error);
  }
});

router.get('/lpat/portfolio', authenticateStagingEmployee, async (req, res, next) => {
  if (!hasPermission(req.stagingUser.role, '06', 'view')) {
    return res.status(403).json({ message: 'Insufficient permissions.' });
  }
  try {
    const result = await getLoanPortfolioAnalysis(req.query);
    return res.json(result);
  } catch (error) {
    if (error instanceof LpatError) {
      return res.status(error.statusCode).json({ message: error.message });
    }
    return next(error);
  }
});

router.get('/ladc/aging', authenticateStagingEmployee, async (req, res, next) => {
  if (!hasPermission(req.stagingUser.role, '07', 'view')) {
    return res.status(403).json({ message: 'Insufficient permissions.' });
  }
  try {
    const result = await getLoanAgingReport(req.query);
    return res.json(result);
  } catch (error) {
    if (error instanceof LadcError) {
      return res.status(error.statusCode).json({ message: error.message });
    }
    return next(error);
  }
});

router.post('/ladc/loans/:loanId/follow-ups', authenticateStagingEmployee, async (req, res, next) => {
  if (!hasPermission(req.stagingUser.role, '07', 'edit')) {
    return res.status(403).json({ message: 'Insufficient permissions.' });
  }
  try {
    const result = await addCollectionFollowUp({
      loanId: req.params.loanId,
      note: req.body.note,
      outcome: req.body.outcome,
      actor: {
        sub: req.stagingUser._id,
        userId: req.stagingUser.userId,
        role: req.stagingUser.role,
      },
    });
    return res.status(201).json(result);
  } catch (error) {
    if (error instanceof LadcError) {
      return res.status(error.statusCode).json({ message: error.message });
    }
    return next(error);
  }
});

router.get('/lbcm/monitor', authenticateStagingEmployee, async (req, res, next) => {
  if (!hasPermission(req.stagingUser.role, '08', 'view')) {
    return res.status(403).json({ message: 'Insufficient permissions.' });
  }
  try {
    const result = await getBillingAndCollectionMonitor(req.query);
    return res.json(result);
  } catch (error) {
    if (error instanceof LbcmError) {
      return res.status(error.statusCode).json({ message: error.message });
    }
    return next(error);
  }
});

router.get('/lbcm/loans/:loanId', authenticateStagingEmployee, async (req, res, next) => {
  if (!hasPermission(req.stagingUser.role, '08', 'view')) {
    return res.status(403).json({ message: 'Insufficient permissions.' });
  }
  try {
    const result = await getLoanBillingDetail(req.params.loanId);
    return res.json(result);
  } catch (error) {
    if (error instanceof LbcmError) {
      return res.status(error.statusCode).json({ message: error.message });
    }
    return next(error);
  }
});

router.post('/lbcm/loans/:loanId/billing-statement', authenticateStagingEmployee, async (req, res, next) => {
  if (!hasPermission(req.stagingUser.role, '08', 'generate')) {
    return res.status(403).json({ message: 'Insufficient permissions.' });
  }
  try {
    const result = await generateLoanBillingStatement({
      loanId: req.params.loanId,
      asOf: req.body?.asOf,
      actor: {
        sub: req.stagingUser._id,
        userId: req.stagingUser.userId,
        role: req.stagingUser.role,
      },
    });
    return res.status(201).json(result);
  } catch (error) {
    if (error instanceof LbcmError) {
      return res.status(error.statusCode).json({ message: error.message });
    }
    return next(error);
  }
});

router.get('/m11/repayments', authenticateStagingEmployee, async (req, res, next) => {
  if (!['loanOfficer', 'cashier', 'accountingOfficer'].includes(req.stagingUser.role) ||
    !hasPermission(req.stagingUser.role, '11', 'view')) {
    return res.status(403).json({ message: 'Insufficient permissions.' });
  }
  try {
    return res.json(await loanRepaymentService.listRepayments(req.query));
  } catch (error) {
    return sendM11Error(error, res, next);
  }
});

router.get('/m11/loans/:loanId/schedule', authenticateStagingEmployee, async (req, res, next) => {
  if (!['loanOfficer', 'cashier', 'accountingOfficer'].includes(req.stagingUser.role) ||
    !hasPermission(req.stagingUser.role, '11', 'view')) {
    return res.status(403).json({ message: 'Insufficient permissions.' });
  }
  try {
    return res.json(await loanRepaymentService.getLoanSchedule(req.params.loanId));
  } catch (error) {
    return sendM11Error(error, res, next);
  }
});

router.post('/m11/repayments', authenticateStagingEmployee, async (req, res, next) => {
  if (req.stagingUser.role !== 'loanOfficer' ||
    !hasPermission(req.stagingUser.role, '11', 'create')) {
    return res.status(403).json({ message: 'Insufficient permissions.' });
  }
  try {
    const input = parseStaffTransactionInput({
      ...req.body,
      idempotencyKey: req.get('Idempotency-Key') || req.body?.idempotencyKey,
    });
    const result = await loanRepaymentService.createPendingStaffRepayment(input, {
      sub: req.stagingUser._id,
      userId: req.stagingUser.userId,
      role: req.stagingUser.role,
    });
    return res.status(result.idempotentReplay ? 200 : 201).json(result);
  } catch (error) {
    if (error instanceof TransactionValidationError) {
      return res.status(error.statusCode).json({ message: error.message });
    }
    return sendM11Error(error, res, next);
  }
});

router.post('/m11/repayments/:transactionId/post', authenticateStagingEmployee, async (req, res, next) => {
  if (req.stagingUser.role !== 'cashier' ||
    !hasPermission(req.stagingUser.role, '11', 'post')) {
    return res.status(403).json({ message: 'Insufficient permissions.' });
  }
  try {
    return res.json(await loanRepaymentService.postLoanRepayment(
      req.params.transactionId,
      {
        sub: req.stagingUser._id,
        userId: req.stagingUser.userId,
        role: req.stagingUser.role,
      },
    ));
  } catch (error) {
    return sendM11Error(error, res, next);
  }
});

router.post('/m11/repayments/:transactionId/reversal-request', authenticateStagingEmployee, async (req, res, next) => {
  if (req.stagingUser.role !== 'cashier' ||
    !hasPermission(req.stagingUser.role, '11', 'edit')) {
    return res.status(403).json({ message: 'Insufficient permissions.' });
  }
  try {
    const result = await loanRepaymentService.requestRepaymentReversal({
      transactionId: req.params.transactionId,
      idempotencyKey: req.get('Idempotency-Key'),
      reason: req.body?.reason,
      actor: {
        sub: req.stagingUser._id,
        userId: req.stagingUser.userId,
        role: req.stagingUser.role,
      },
    });
    return res.status(result.idempotentReplay ? 200 : 202).json(result);
  } catch (error) {
    return sendM11Error(error, res, next);
  }
});

router.post('/m11/repayments/:transactionId/reversal-review', authenticateStagingEmployee, async (req, res, next) => {
  if (req.stagingUser.role !== 'accountingOfficer' ||
    !hasPermission(req.stagingUser.role, '11', 'approve')) {
    return res.status(403).json({ message: 'Insufficient permissions.' });
  }
  try {
    return res.json(await loanRepaymentService.reviewRepaymentReversal({
      transactionId: req.params.transactionId,
      action: req.body?.action,
      reason: req.body?.reason,
      actor: {
        sub: req.stagingUser._id,
        userId: req.stagingUser.userId,
        role: req.stagingUser.role,
      },
    }));
  } catch (error) {
    return sendM11Error(error, res, next);
  }
});

function sendM11Error(error, res, next) {
  if (error instanceof loanRepaymentService.LoanRepaymentError) {
    return res.status(error.statusCode).json({ message: error.message, details: error.details });
  }
  return next(error);
}

module.exports = router;
