const express = require('express');
const mongoose = require('mongoose');
const ChartOfAccount = require('./ChartOfAccount');
const JournalEntry = require('./JournalEntry');
const AccountingPeriod = require('./AccountingPeriod');
const { authenticate, authorize } = require('../auth/middleware');
const { authorizeModule } = require('../auth/permissions');
const {
  AccountingError,
  computeTrialBalance,
  createChartOfAccount,
  deleteChartOfAccount,
  postJournal,
  prepareJournal,
  queryGeneralLedger,
  setAccountingPeriodStatus,
  transitionJournalStatus,
  updateChartOfAccount,
  updateDraftJournal,
} = require('./accountingService');

const router = express.Router();
router.use(authenticate);

function decimalValue(value) {
  if (value == null) return 0;
  const parsed = Number(value.toString());
  return Number.isFinite(parsed) ? parsed : 0;
}

function serializeJournal(j) {
  return {
    id: j._id.toString(),
    journalNumber: j.journalNumber,
    journalDate: j.journalDate,
    accountingPeriod: j.accountingPeriod,
    description: j.description,
    sourceTransactionId: j.sourceTransactionId ? j.sourceTransactionId.toString() : null,
    status: j.status,
    totalDebit: decimalValue(j.totalDebit),
    totalCredit: decimalValue(j.totalCredit),
    preparedBy: j.preparedBy ? j.preparedBy.toString() : null,
    verifiedBy: j.verifiedBy ? j.verifiedBy.toString() : null,
    approvedBy: j.approvedBy ? j.approvedBy.toString() : null,
    postedBy: j.postedBy ? j.postedBy.toString() : null,
    postedAt: j.postedAt || null,
    lines: (j.lines || []).map((l) => ({
      lineIndex: l.lineIndex,
      accountCode: l.accountCode,
      accountName: l.accountName,
      accountType: l.accountType,
      normalBalance: l.normalBalance,
      debitAmount: decimalValue(l.debitAmount),
      creditAmount: decimalValue(l.creditAmount),
    })),
    stageHistory: j.stageHistory || [],
  };
}

function handleAccountingError(res, next, error) {
  if (error instanceof AccountingError) {
    return res.status(error.statusCode).json({ message: error.message });
  }
  return next(error);
}

// 1. Chart of Accounts
router.get(
  '/accounts',
  authorize('bookkeepingOfficer', 'accountingOfficer'),
  authorizeModule('05', 'view'),
  async (req, res, next) => {
    try {
      const filter = {};
      if (req.query.type) filter.accountType = String(req.query.type).trim();
      if (req.query.active !== undefined) filter.isActive = req.query.active === 'true';
      const accounts = await ChartOfAccount.find(filter).sort({ accountCode: 1 }).lean();
      res.json(accounts);
    } catch (error) {
      return next(error);
    }
  },
);

router.post(
  '/accounts',
  authorize('accountingOfficer'),
  authorizeModule('05', 'administer'),
  async (req, res, next) => {
    try {
      const account = await createChartOfAccount({ body: req.body, actor: req.user });
      res.status(201).json(account);
    } catch (error) {
      return handleAccountingError(res, next, error);
    }
  },
);

router.patch(
  '/accounts/:id',
  authorize('accountingOfficer'),
  authorizeModule('05', 'administer'),
  async (req, res, next) => {
    try {
      const account = await updateChartOfAccount({
        idOrCode: req.params.id,
        body: req.body,
        actor: req.user,
      });
      res.json(account);
    } catch (error) {
      return handleAccountingError(res, next, error);
    }
  },
);

router.delete(
  '/accounts/:id',
  authorize('accountingOfficer'),
  authorizeModule('05', 'administer'),
  async (req, res, next) => {
    try {
      const result = await deleteChartOfAccount({
        idOrCode: req.params.id,
        actor: req.user,
      });
      res.json(result);
    } catch (error) {
      return handleAccountingError(res, next, error);
    }
  },
);

// 2. Accounting Periods
router.get(
  '/periods',
  authorize('bookkeepingOfficer', 'accountingOfficer'),
  authorizeModule('05', 'view'),
  async (_req, res, next) => {
    try {
      const periods = await AccountingPeriod.find({}).sort({ period: -1 }).lean();
      res.json(periods);
    } catch (error) {
      return next(error);
    }
  },
);

router.put(
  '/periods/:period',
  authorize('accountingOfficer'),
  authorizeModule('05', 'administer'),
  async (req, res, next) => {
    try {
      const doc = await setAccountingPeriodStatus({
        period: req.params.period,
        status: req.body.status,
        remarks: req.body.remarks,
        actor: req.user,
      });
      res.json(doc);
    } catch (error) {
      return handleAccountingError(res, next, error);
    }
  },
);

// 3. Journal Entries Listing, Detail, Creation, Editing
router.get(
  '/journals',
  authorize('bookkeepingOfficer', 'accountingOfficer'),
  authorizeModule('05', 'view'),
  async (req, res, next) => {
    try {
      const filter = {};
      if (req.query.status) filter.status = String(req.query.status).trim();
      if (req.query.period) filter.accountingPeriod = String(req.query.period).trim();

      const page = Math.max(Number.parseInt(req.query.page, 10) || 1, 1);
      const limit = Math.min(Math.max(Number.parseInt(req.query.limit, 10) || 50, 1), 200);
      const skip = (page - 1) * limit;

      const journals = await JournalEntry.find(filter)
        .sort({ journalDate: -1, createdAt: -1 })
        .skip(skip)
        .limit(limit)
        .lean();
      res.json(journals.map(serializeJournal));
    } catch (error) {
      return next(error);
    }
  },
);

router.get(
  '/journals/:id',
  authorize('bookkeepingOfficer', 'accountingOfficer'),
  authorizeModule('05', 'view'),
  async (req, res, next) => {
    try {
      const filter = mongoose.isValidObjectId(req.params.id)
        ? { _id: req.params.id }
        : { journalNumber: String(req.params.id || '').trim() };
      const journal = await JournalEntry.findOne(filter).lean();
      if (!journal) return res.status(404).json({ message: 'Journal entry not found.' });
      res.json(serializeJournal(journal));
    } catch (error) {
      return next(error);
    }
  },
);

router.post(
  '/journals',
  authorize('bookkeepingOfficer'),
  authorizeModule('05', 'create'),
  async (req, res, next) => {
    try {
      const idempotencyKey = req.get('Idempotency-Key') ?? req.body.idempotencyKey;
      const { journal, idempotentReplay } = await prepareJournal({
        body: req.body,
        actor: req.user,
        idempotencyKey,
      });
      res.status(idempotentReplay ? 200 : 201).json(serializeJournal(journal));
    } catch (error) {
      return handleAccountingError(res, next, error);
    }
  },
);

router.patch(
  '/journals/:id',
  authorize('bookkeepingOfficer'),
  authorizeModule('05', 'edit'),
  async (req, res, next) => {
    try {
      const journal = await updateDraftJournal({
        idOrNumber: req.params.id,
        body: req.body,
        actor: req.user,
      });
      res.json(serializeJournal(journal));
    } catch (error) {
      return handleAccountingError(res, next, error);
    }
  },
);

// 4. Workflow Transitions:
// Draft -> For Verification -> Verified -> For Approval -> Approved -> Posted
router.patch(
  '/journals/:id/submit-verification',
  authorize('bookkeepingOfficer'),
  authorizeModule('05', 'create'),
  async (req, res, next) => {
    try {
      const journal = await transitionJournalStatus({
        idOrNumber: req.params.id,
        fromStatuses: ['Draft'],
        toStatus: 'For Verification',
        actor: req.user,
        remarks: req.body.remarks,
        actionLabel: 'Submitted journal entry for verification',
      });
      res.json({ success: true, journal: serializeJournal(journal) });
    } catch (error) {
      return handleAccountingError(res, next, error);
    }
  },
);

router.patch(
  '/journals/:id/verify',
  authorize('bookkeepingOfficer'),
  authorizeModule('05', 'verify'),
  async (req, res, next) => {
    try {
      const journal = await transitionJournalStatus({
        idOrNumber: req.params.id,
        fromStatuses: ['For Verification'],
        toStatus: 'Verified',
        actor: req.user,
        remarks: req.body.remarks,
        actionLabel: 'Verified journal entry',
        onApply: (doc, actor) => {
          doc.verifiedBy = actor.sub;
        },
      });
      res.json({ success: true, journal: serializeJournal(journal) });
    } catch (error) {
      return handleAccountingError(res, next, error);
    }
  },
);

router.patch(
  '/journals/:id/submit-approval',
  authorize('bookkeepingOfficer'),
  authorizeModule('05', 'verify'),
  async (req, res, next) => {
    try {
      const journal = await transitionJournalStatus({
        idOrNumber: req.params.id,
        fromStatuses: ['Verified'],
        toStatus: 'For Approval',
        actor: req.user,
        remarks: req.body.remarks,
        actionLabel: 'Submitted verified journal entry for approval',
      });
      res.json({ success: true, journal: serializeJournal(journal) });
    } catch (error) {
      return handleAccountingError(res, next, error);
    }
  },
);

router.patch(
  '/journals/:id/return',
  authorize('bookkeepingOfficer', 'accountingOfficer'),
  (req, res, next) => {
    if (req.user?.role === 'bookkeepingOfficer') {
      return authorizeModule('05', 'verify')(req, res, next);
    }
    return authorizeModule('05', 'approve')(req, res, next);
  },
  async (req, res, next) => {
    try {
      const allowedFrom = req.user.role === 'bookkeepingOfficer'
        ? ['For Verification', 'Verified']
        : ['For Approval'];
      const journal = await transitionJournalStatus({
        idOrNumber: req.params.id,
        fromStatuses: allowedFrom,
        toStatus: 'Draft',
        actor: req.user,
        remarks: req.body.remarks,
        requireRemarks: true,
        actionLabel: 'Returned journal entry to Draft',
      });
      res.json({ success: true, journal: serializeJournal(journal) });
    } catch (error) {
      return handleAccountingError(res, next, error);
    }
  },
);

router.patch(
  '/journals/:id/approve',
  authorize('accountingOfficer'),
  authorizeModule('05', 'approve'),
  async (req, res, next) => {
    try {
      const journal = await transitionJournalStatus({
        idOrNumber: req.params.id,
        fromStatuses: ['For Approval'],
        toStatus: 'Approved',
        actor: req.user,
        remarks: req.body.remarks,
        actionLabel: 'Approved journal entry',
        enforceSeparationFrom: ['Draft', 'For Verification', 'Verified'],
        onApply: (doc, actor) => {
          doc.approvedBy = actor.sub;
        },
      });
      res.json({ success: true, journal: serializeJournal(journal) });
    } catch (error) {
      return handleAccountingError(res, next, error);
    }
  },
);

router.patch(
  '/journals/:id/post',
  authorize('accountingOfficer'),
  authorizeModule('05', 'post'),
  async (req, res, next) => {
    try {
      const idempotencyKey = req.get('Idempotency-Key') ?? req.body.idempotencyKey;
      const result = await postJournal({
        idOrNumber: req.params.id,
        remarks: req.body.remarks,
        idempotencyKey,
        actor: req.user,
      });
      res.json({
        success: true,
        idempotentReplay: result.idempotentReplay,
        journal: serializeJournal(result.journal),
      });
    } catch (error) {
      return handleAccountingError(res, next, error);
    }
  },
);

// 5. General Ledger Inquiry & Trial Balance
router.get(
  '/ledger',
  authorize('bookkeepingOfficer', 'accountingOfficer'),
  authorizeModule('05', 'view'),
  async (req, res, next) => {
    try {
      const result = await queryGeneralLedger({
        accountCode: req.query.accountCode,
        period: req.query.period,
        startDate: req.query.startDate,
        endDate: req.query.endDate,
        page: req.query.page,
        limit: req.query.limit,
      });
      res.json(result);
    } catch (error) {
      return handleAccountingError(res, next, error);
    }
  },
);

router.get(
  '/trial-balance',
  authorize('bookkeepingOfficer', 'accountingOfficer'),
  authorizeModule('05', 'view'),
  async (req, res, next) => {
    try {
      const period = req.query.period ? String(req.query.period).trim() : null;
      const result = await computeTrialBalance(period);
      res.json(result);
    } catch (error) {
      return handleAccountingError(res, next, error);
    }
  },
);

module.exports = router;
