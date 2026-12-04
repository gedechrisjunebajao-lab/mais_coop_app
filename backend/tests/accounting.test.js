const test = require('node:test');
const assert = require('node:assert/strict');
const http = require('node:http');
const jwt = require('jsonwebtoken');
const mongoose = require('mongoose');

const app = require('../src/app');
const ChartOfAccount = require('../src/modules/accounting/ChartOfAccount');
const JournalEntry = require('../src/modules/accounting/JournalEntry');
const GeneralLedger = require('../src/modules/accounting/GeneralLedger');
const AccountingPeriod = require('../src/modules/accounting/AccountingPeriod');
const AuditLog = require('../src/modules/audit/AuditLog');
const Transaction = require('../src/modules/payments/Transaction');
const {
  AccountingError,
  computeTrialBalance,
  computeTrialBalanceCents,
  createChartOfAccount,
  deleteChartOfAccount,
  postJournal,
  prepareJournal,
  queryGeneralLedger,
  setAccountingPeriodStatus,
  summarizeTrialBalanceByType,
  transitionJournalStatus,
  updateChartOfAccount,
  updateDraftJournal,
  validateJournalInput,
} = require('../src/modules/accounting/accountingService');

const TEST_SECRET = 'accounting-audit-test-secret';

function makeToken({ sub, userId, role, staging = false }) {
  return jwt.sign(
    {
      sub,
      userId,
      role,
      ...(staging ? { staging: true, tokenPurpose: 'staging' } : { tokenPurpose: 'normal' }),
    },
    TEST_SECRET,
    {
      expiresIn: '1h',
      issuer: 'mais-coop',
      audience: staging ? 'mais-coop-staging' : 'mais-coop-app',
    },
  );
}

/**
 * In-memory transactional store harness that enforces unique keys,
 * conditional findOneAndUpdate, and true session commit/abort rollback.
 */
function createInMemoryAccountingDeps() {
  const store = {
    coa: [],
    journals: [],
    ledger: [],
    periods: [],
    audits: [],
    transactions: [],
  };

  let snapshot = null;
  let forceLedgerInsertFail = false;
  let forceAuditFail = false;

  function cloneValue(val) {
    if (val === null || typeof val !== 'object') return val;
    if (val instanceof Date) return new Date(val.getTime());
    if (val instanceof mongoose.Types.ObjectId) return new mongoose.Types.ObjectId(val.toString());
    if (val instanceof mongoose.Types.Decimal128) return mongoose.Types.Decimal128.fromString(val.toString());
    if (Array.isArray(val)) return val.map(cloneValue);
    const out = {};
    for (const [k, v] of Object.entries(val)) {
      out[k] = cloneValue(v);
    }
    return out;
  }

  const fakeMongoose = {
    isValidObjectId: (v) => mongoose.isValidObjectId(v),
    Types: mongoose.Types,
    startSession: async () => {
      const session = {
        active: false,
        startTransaction() {
          this.active = true;
          snapshot = cloneValue({
            coa: store.coa,
            journals: store.journals,
            ledger: store.ledger,
            periods: store.periods,
            audits: store.audits,
          });
        },
        async commitTransaction() {
          this.active = false;
          snapshot = null;
        },
        async abortTransaction() {
          if (this.active && snapshot) {
            store.coa = snapshot.coa;
            store.journals = snapshot.journals;
            store.ledger = snapshot.ledger;
            store.periods = snapshot.periods;
            store.audits = snapshot.audits;
          }
          this.active = false;
          snapshot = null;
        },
        endSession() {},
      };
      return session;
    },
  };

  function wrapQuery(resultOrFn) {
    const q = {
      session() { return q; },
      sort() { return q; },
      skip() { return q; },
      limit() { return q; },
      lean() { return q; },
      then(resolve, reject) {
        return Promise.resolve().then(() => (typeof resultOrFn === 'function' ? resultOrFn() : resultOrFn)).then(resolve, reject);
      },
    };
    return q;
  }

  function matchesFilter(doc, filter = {}) {
    return Object.entries(filter).every(([k, v]) => {
      if (k === 'lines.accountCode') {
        return (doc.lines || []).some((l) => l.accountCode === v);
      }
      if (v && typeof v === 'object' && !Array.isArray(v) && !(v instanceof Date) && !(v instanceof mongoose.Types.ObjectId)) {
        if ('$ne' in v) return String(doc[k]) !== String(v.$ne);
        if ('$gte' in v || '$lte' in v) {
          const t = new Date(doc[k]).getTime();
          if (v.$gte && t < new Date(v.$gte).getTime()) return false;
          if (v.$lte && t > new Date(v.$lte).getTime()) return false;
          return true;
        }
      }
      return String(doc[k]) === String(v);
    });
  }

  function hydrateJournal(doc) {
    return {
      ...doc,
      async save() {
        const idx = store.journals.findIndex((j) => String(j._id) === String(this._id));
        const plain = { ...this };
        delete plain.save;
        if (idx >= 0) store.journals[idx] = plain;
        return this;
      },
    };
  }

  function hydrateCoa(doc) {
    return {
      ...doc,
      async save() {
        const idx = store.coa.findIndex((c) => String(c._id) === String(this._id));
        const plain = { ...this };
        delete plain.save;
        if (idx >= 0) store.coa[idx] = plain;
        return this;
      },
    };
  }

  const deps = {
    mongoose: fakeMongoose,
    ChartOfAccount: {
      findOne: (f) => wrapQuery(() => {
        const found = store.coa.find((c) => matchesFilter(c, f));
        return found ? hydrateCoa(found) : null;
      }),
      find: (f = {}) => wrapQuery(() => store.coa.filter((c) => matchesFilter(c, f))),
      create: async (docs) => {
        const arr = Array.isArray(docs) ? docs : [docs];
        const created = [];
        for (const d of arr) {
          if (store.coa.some((c) => c.accountCode === d.accountCode)) {
            const err = new Error('Duplicate accountCode');
            err.code = 11000;
            throw err;
          }
          const row = { _id: new mongoose.Types.ObjectId(), ...d };
          store.coa.push(row);
          created.push(hydrateCoa(row));
        }
        return Array.isArray(docs) ? created : created[0];
      },
      deleteOne: (f) => wrapQuery(() => {
        const idx = store.coa.findIndex((c) => matchesFilter(c, f));
        if (idx >= 0) store.coa.splice(idx, 1);
        return { deletedCount: idx >= 0 ? 1 : 0 };
      }),
    },
    JournalEntry: {
      findOne: (f) => wrapQuery(() => {
        const found = store.journals.find((j) => matchesFilter(j, f));
        return found ? hydrateJournal(found) : null;
      }),
      find: (f = {}) => wrapQuery(() => store.journals.filter((j) => matchesFilter(j, f))),
      exists: (f) => wrapQuery(() => store.journals.some((j) => matchesFilter(j, f)) ? { _id: '1' } : null),
      create: async (docs) => {
        const arr = Array.isArray(docs) ? docs : [docs];
        const created = [];
        for (const d of arr) {
          if (d.idempotencyKey && store.journals.some((j) => String(j.preparedBy) === String(d.preparedBy) && j.idempotencyKey === d.idempotencyKey)) {
            const err = new Error('Duplicate idempotencyKey');
            err.code = 11000;
            throw err;
          }
          const row = { _id: new mongoose.Types.ObjectId(), createdAt: new Date(), ...d };
          store.journals.push(row);
          created.push(hydrateJournal(row));
        }
        return Array.isArray(docs) ? created : created[0];
      },
      findOneAndUpdate: (f, update) => wrapQuery(() => {
        const idx = store.journals.findIndex((j) => matchesFilter(j, f));
        if (idx < 0) return null;
        const current = store.journals[idx];
        const updated = {
          ...current,
          ...(update.$set || {}),
          stageHistory: [...(current.stageHistory || []), ...(update.$push?.stageHistory ? [update.$push.stageHistory] : [])],
        };
        store.journals[idx] = updated;
        return hydrateJournal(updated);
      }),
    },
    GeneralLedger: {
      find: (f = {}) => wrapQuery(() => store.ledger.filter((l) => matchesFilter(l, f))),
      countDocuments: (f = {}) => wrapQuery(() => store.ledger.filter((l) => matchesFilter(l, f)).length),
      exists: (f) => wrapQuery(() => store.ledger.some((l) => matchesFilter(l, f)) ? { _id: '1' } : null),
      insertMany: async (docs) => {
        if (forceLedgerInsertFail) throw new Error('Simulated GL write failure');
        for (const d of docs) {
          if (store.ledger.some((l) => l.lineKey === d.lineKey)) {
            const err = new Error(`E11000 duplicate key lineKey: ${d.lineKey}`);
            err.code = 11000;
            throw err;
          }
          store.ledger.push({ _id: new mongoose.Types.ObjectId(), createdAt: new Date(), ...d });
        }
        return docs;
      },
    },
    AccountingPeriod: {
      findOne: (f) => wrapQuery(() => store.periods.find((p) => matchesFilter(p, f)) || null),
      findOneAndUpdate: (f, update) => wrapQuery(() => {
        const idx = store.periods.findIndex((p) => matchesFilter(p, f));
        if (idx >= 0) {
          store.periods[idx] = { ...store.periods[idx], ...(update.$set || {}) };
          return store.periods[idx];
        }
        const doc = { _id: new mongoose.Types.ObjectId(), period: f.period, ...(update.$set || {}) };
        store.periods.push(doc);
        return doc;
      }),
    },
    AuditLog: {
      create: async (docs) => {
        if (forceAuditFail) throw new Error('Simulated AuditLog failure');
        const arr = Array.isArray(docs) ? docs : [docs];
        store.audits.push(...arr);
        return docs;
      },
    },
    Transaction: {
      findById: (id) => wrapQuery(() => store.transactions.find((t) => String(t._id) === String(id)) || null),
    },
  };

  return {
    deps,
    store,
    setForceLedgerInsertFail: (v) => { forceLedgerInsertFail = v; },
    setForceAuditFail: (v) => { forceAuditFail = v; },
  };
}

test('3.3 Financial validation: rejects unbalanced, excess precision, negative, dual-side, inactive, period mismatch, and bad source', async () => {
  const { deps, store } = createInMemoryAccountingDeps();
  const officer = { sub: new mongoose.Types.ObjectId().toString(), userId: 'ACC-1', role: 'accountingOfficer' };

  await createChartOfAccount({ body: { accountCode: '1010', accountName: 'Cash', accountType: 'Asset', normalBalance: 'Debit' }, actor: officer }, deps);
  await createChartOfAccount({ body: { accountCode: '2010', accountName: 'Payables', accountType: 'Liability', normalBalance: 'Credit' }, actor: officer }, deps);
  await createChartOfAccount({ body: { accountCode: '5010', accountName: 'Inactive Exp', accountType: 'Expense', normalBalance: 'Debit' }, actor: officer }, deps);
  await updateChartOfAccount({ idOrCode: '5010', body: { isActive: false }, actor: officer }, deps);

  // Unbalanced
  await assert.rejects(() => validateJournalInput({
    description: 'Unbalanced entry',
    accountingPeriod: '2026-03',
    journalDate: '2026-03-15',
    lines: [
      { accountCode: '1010', debitAmount: '100.00', creditAmount: '0' },
      { accountCode: '2010', debitAmount: '0', creditAmount: '50.00' },
    ],
  }, deps), AccountingError);

  // Excess precision
  await assert.rejects(() => validateJournalInput({
    description: 'Excess precision',
    accountingPeriod: '2026-03',
    journalDate: '2026-03-15',
    lines: [
      { accountCode: '1010', debitAmount: '100.123', creditAmount: '0' },
      { accountCode: '2010', debitAmount: '0', creditAmount: '100.123' },
    ],
  }, deps), AccountingError);

  // Negative amount
  await assert.rejects(() => validateJournalInput({
    description: 'Negative amount',
    accountingPeriod: '2026-03',
    journalDate: '2026-03-15',
    lines: [
      { accountCode: '1010', debitAmount: '-100.00', creditAmount: '0' },
      { accountCode: '2010', debitAmount: '0', creditAmount: '-100.00' },
    ],
  }, deps), AccountingError);

  // Both debit and credit on one line
  await assert.rejects(() => validateJournalInput({
    description: 'Both sides',
    accountingPeriod: '2026-03',
    journalDate: '2026-03-15',
    lines: [
      { accountCode: '1010', debitAmount: '100.00', creditAmount: '100.00' },
      { accountCode: '2010', debitAmount: '0', creditAmount: '0' },
    ],
  }, deps), AccountingError);

  // Inactive account
  await assert.rejects(() => validateJournalInput({
    description: 'Inactive account',
    accountingPeriod: '2026-03',
    journalDate: '2026-03-15',
    lines: [
      { accountCode: '5010', debitAmount: '100.00', creditAmount: '0' },
      { accountCode: '2010', debitAmount: '0', creditAmount: '100.00' },
    ],
  }, deps), AccountingError);

  // Date & period mismatch
  await assert.rejects(() => validateJournalInput({
    description: 'Period mismatch',
    accountingPeriod: '2026-03',
    journalDate: '2026-04-01',
    lines: [
      { accountCode: '1010', debitAmount: '100.00', creditAmount: '0' },
      { accountCode: '2010', debitAmount: '0', creditAmount: '100.00' },
    ],
  }, deps), AccountingError);

  // Non-existent sourceTransactionId
  await assert.rejects(() => validateJournalInput({
    description: 'Missing source tx',
    accountingPeriod: '2026-03',
    journalDate: '2026-03-15',
    sourceTransactionId: new mongoose.Types.ObjectId().toString(),
    lines: [
      { accountCode: '1010', debitAmount: '100.00', creditAmount: '0' },
      { accountCode: '2010', debitAmount: '0', creditAmount: '100.00' },
    ],
  }, deps), AccountingError);

  // Valid balanced journal ignores client-supplied accountName & totals
  const valid = await validateJournalInput({
    description: 'Valid manual entry',
    accountingPeriod: '2026-03',
    journalDate: '2026-03-15',
    totalDebit: 999999,
    lines: [
      { accountCode: '1010', accountName: 'Spoofed Name', debitAmount: '250.50', creditAmount: '0' },
      { accountCode: '2010', accountName: 'Spoofed Liability', debitAmount: '0', creditAmount: '250.50' },
    ],
  }, deps);
  assert.equal(valid.lines[0].accountName, 'Cash');
  assert.equal(valid.totalDebit.toString(), '250.50');
  assert.equal(store.audits.length, 4);
});

test('2.4 Chart of Accounts: enforces normalBalance rule, blocks deleting referenced accounts, audits updates', async () => {
  const { deps } = createInMemoryAccountingDeps();
  const officer = { sub: new mongoose.Types.ObjectId().toString(), userId: 'ACC-1', role: 'accountingOfficer' };
  const bookkeeper = { sub: new mongoose.Types.ObjectId().toString(), userId: 'BK-1', role: 'bookkeepingOfficer' };

  await assert.rejects(() => createChartOfAccount({
    body: { accountCode: '1010', accountName: 'Cash', accountType: 'Asset', normalBalance: 'Credit' },
    actor: officer,
  }, deps), AccountingError);

  await createChartOfAccount({ body: { accountCode: '1010', accountName: 'Cash', accountType: 'Asset', normalBalance: 'Debit' }, actor: officer }, deps);
  await createChartOfAccount({ body: { accountCode: '4010', accountName: 'Interest Income', accountType: 'Income', normalBalance: 'Credit' }, actor: officer }, deps);
  await createChartOfAccount({ body: { accountCode: '9999', accountName: 'Unused', accountType: 'Expense', normalBalance: 'Debit' }, actor: officer }, deps);

  await prepareJournal({
    body: {
      description: 'Reference check',
      accountingPeriod: '2026-03',
      journalDate: '2026-03-10',
      lines: [
        { accountCode: '1010', debitAmount: '100.00', creditAmount: '0' },
        { accountCode: '4010', debitAmount: '0', creditAmount: '100.00' },
      ],
    },
    actor: bookkeeper,
  }, deps);

  // Cannot delete referenced account
  await assert.rejects(() => deleteChartOfAccount({ idOrCode: '1010', actor: officer }, deps), AccountingError);

  // Can delete unused account
  const del = await deleteChartOfAccount({ idOrCode: '9999', actor: officer }, deps);
  assert.equal(del.deleted, true);

  // Can deactivate referenced account
  const deactivated = await updateChartOfAccount({ idOrCode: '1010', body: { isActive: false }, actor: officer }, deps);
  assert.equal(deactivated.isActive, false);
});

test('3.2 & 3.4 State machine, SoD, atomic posting, rollback on failure, idempotency, and period lock', async () => {
  const { deps, store, setForceLedgerInsertFail, setForceAuditFail } = createInMemoryAccountingDeps();
  const bookkeeperId = new mongoose.Types.ObjectId().toString();
  const officerId = new mongoose.Types.ObjectId().toString();
  const bookkeeper = { sub: bookkeeperId, userId: 'BK-1', role: 'bookkeepingOfficer' };
  const officer = { sub: officerId, userId: 'ACC-1', role: 'accountingOfficer' };

  await createChartOfAccount({ body: { accountCode: '1010', accountName: 'Cash', accountType: 'Asset', normalBalance: 'Debit' }, actor: officer }, deps);
  await createChartOfAccount({ body: { accountCode: '3010', accountName: 'Share Capital', accountType: 'Equity', normalBalance: 'Credit' }, actor: officer }, deps);

  const { journal } = await prepareJournal({
    body: {
      description: 'Capital contribution',
      accountingPeriod: '2026-03',
      journalDate: '2026-03-10',
      lines: [
        { accountCode: '1010', debitAmount: '500.00', creditAmount: '0' },
        { accountCode: '3010', debitAmount: '0', creditAmount: '500.00' },
      ],
    },
    actor: bookkeeper,
  }, deps);

  // Cannot skip directly from Draft to Verified/Approved/Posted
  await assert.rejects(() => transitionJournalStatus({
    idOrNumber: journal.journalNumber,
    fromStatuses: ['For Verification'],
    toStatus: 'Verified',
    actor: bookkeeper,
    actionLabel: 'Verify',
  }, deps), AccountingError);

  await assert.rejects(() => postJournal({ idOrNumber: journal.journalNumber, actor: officer }, deps), AccountingError);

  // Draft -> For Verification -> Verified -> For Approval
  await transitionJournalStatus({ idOrNumber: journal.journalNumber, fromStatuses: ['Draft'], toStatus: 'For Verification', actor: bookkeeper, actionLabel: 'Submit verification' }, deps);
  await transitionJournalStatus({ idOrNumber: journal.journalNumber, fromStatuses: ['For Verification'], toStatus: 'Verified', actor: bookkeeper, actionLabel: 'Verify' }, deps);

  // Return requires remarks
  await assert.rejects(() => transitionJournalStatus({
    idOrNumber: journal.journalNumber,
    fromStatuses: ['Verified'],
    toStatus: 'Draft',
    actor: bookkeeper,
    remarks: '',
    requireRemarks: true,
    actionLabel: 'Return',
  }, deps), AccountingError);

  await transitionJournalStatus({ idOrNumber: journal.journalNumber, fromStatuses: ['Verified'], toStatus: 'For Approval', actor: bookkeeper, actionLabel: 'Submit approval' }, deps);

  // Separation of duties: same actor who prepared/verified cannot approve even if they hold accountingOfficer role
  await assert.rejects(() => transitionJournalStatus({
    idOrNumber: journal.journalNumber,
    fromStatuses: ['For Approval'],
    toStatus: 'Approved',
    actor: { sub: bookkeeperId, userId: 'DUAL-1', role: 'accountingOfficer' },
    actionLabel: 'Approve',
    enforceSeparationFrom: ['Draft', 'For Verification', 'Verified'],
  }, deps), (err) => err instanceof AccountingError && err.statusCode === 403);

  // Valid approval by independent accountingOfficer
  await transitionJournalStatus({
    idOrNumber: journal.journalNumber,
    fromStatuses: ['For Approval'],
    toStatus: 'Approved',
    actor: officer,
    actionLabel: 'Approve',
    enforceSeparationFrom: ['Draft', 'For Verification', 'Verified'],
    onApply: (doc, a) => { doc.approvedBy = a.sub; },
  }, deps);

  // Rollback if GeneralLedger insert fails midway
  setForceLedgerInsertFail(true);
  await assert.rejects(() => postJournal({ idOrNumber: journal.journalNumber, idempotencyKey: 'post-1', actor: officer }, deps));
  setForceLedgerInsertFail(false);
  assert.equal(store.journals[0].status, 'Approved');
  assert.equal(store.ledger.length, 0);

  // Rollback if AuditLog fails
  setForceAuditFail(true);
  await assert.rejects(() => postJournal({ idOrNumber: journal.journalNumber, idempotencyKey: 'post-1', actor: officer }, deps));
  setForceAuditFail(false);
  assert.equal(store.journals[0].status, 'Approved');
  assert.equal(store.ledger.length, 0);

  // Period lock blocks posting
  await setAccountingPeriodStatus({ period: '2026-03', status: 'Closed', actor: officer }, deps);
  await assert.rejects(() => postJournal({ idOrNumber: journal.journalNumber, idempotencyKey: 'post-1', actor: officer }, deps), AccountingError);
  await setAccountingPeriodStatus({ period: '2026-03', status: 'Open', actor: officer }, deps);

  // Successful atomic post creates 2 GL rows
  const posted = await postJournal({ idOrNumber: journal.journalNumber, idempotencyKey: 'post-1', actor: officer }, deps);
  assert.equal(posted.journal.status, 'Posted');
  assert.equal(posted.idempotentReplay, false);
  assert.equal(store.ledger.length, 2);

  // Idempotent retry does not duplicate GL rows
  const replay = await postJournal({ idOrNumber: journal.journalNumber, idempotencyKey: 'post-1', actor: officer }, deps);
  assert.equal(replay.idempotentReplay, true);
  assert.equal(store.ledger.length, 2);

  // Duplicate post without matching idempotencyKey fails with 409
  await assert.rejects(() => postJournal({ idOrNumber: journal.journalNumber, actor: officer }, deps), AccountingError);

  // Posted journal cannot be edited
  await assert.rejects(() => updateDraftJournal({
    idOrNumber: journal.journalNumber,
    body: {
      description: 'Tamper',
      accountingPeriod: '2026-03',
      journalDate: '2026-03-10',
      lines: [
        { accountCode: '1010', debitAmount: '100.00', creditAmount: '0' },
        { accountCode: '3010', debitAmount: '0', creditAmount: '100.00' },
      ],
    },
    actor: bookkeeper,
  }, deps), AccountingError);
});

test('3.5 GL inquiry & Trial Balance: independent per-account running balance, normalBalance, and unknown account error', async () => {
  const { deps, store } = createInMemoryAccountingDeps();
  const bookkeeper = { sub: new mongoose.Types.ObjectId().toString(), userId: 'BK-1', role: 'bookkeepingOfficer' };
  const officer = { sub: new mongoose.Types.ObjectId().toString(), userId: 'ACC-1', role: 'accountingOfficer' };

  await createChartOfAccount({ body: { accountCode: '1010', accountName: 'Cash', accountType: 'Asset', normalBalance: 'Debit' }, actor: officer }, deps);
  await createChartOfAccount({ body: { accountCode: '4010', accountName: 'Service Income', accountType: 'Income', normalBalance: 'Credit' }, actor: officer }, deps);

  // Empty trial balance
  const emptyTb = await computeTrialBalance('2026-03', deps);
  assert.equal(emptyTb.rows.length, 0);
  assert.equal(emptyTb.isBalanced, true);

  const { journal } = await prepareJournal({
    body: {
      description: 'Fee collection',
      accountingPeriod: '2026-03',
      journalDate: '2026-03-20',
      lines: [
        { accountCode: '1010', debitAmount: '1200.00', creditAmount: '0' },
        { accountCode: '4010', debitAmount: '0', creditAmount: '1200.00' },
      ],
    },
    actor: bookkeeper,
  }, deps);

  await transitionJournalStatus({ idOrNumber: journal.journalNumber, fromStatuses: ['Draft'], toStatus: 'For Verification', actor: bookkeeper, actionLabel: 'Submit' }, deps);
  await transitionJournalStatus({ idOrNumber: journal.journalNumber, fromStatuses: ['For Verification'], toStatus: 'Verified', actor: bookkeeper, actionLabel: 'Verify' }, deps);
  await transitionJournalStatus({ idOrNumber: journal.journalNumber, fromStatuses: ['Verified'], toStatus: 'For Approval', actor: bookkeeper, actionLabel: 'Submit' }, deps);
  await transitionJournalStatus({ idOrNumber: journal.journalNumber, fromStatuses: ['For Approval'], toStatus: 'Approved', actor: officer, actionLabel: 'Approve' }, deps);
  await postJournal({ idOrNumber: journal.journalNumber, actor: officer }, deps);

  // Multi-account GL inquiry: each account has its own independent positive runningBalance
  const gl = await queryGeneralLedger({ period: '2026-03' }, deps);
  assert.equal(gl.rows.length, 2);
  const cashRow = gl.rows.find((r) => r.accountCode === '1010');
  const incomeRow = gl.rows.find((r) => r.accountCode === '4010');
  assert.equal(cashRow.runningBalance, 1200);
  assert.equal(incomeRow.runningBalance, 1200);

  const tb = await computeTrialBalance('2026-03', deps);
  assert.equal(tb.rows.length, 2);
  assert.equal(tb.grandTotalDebit, 1200);
  assert.equal(tb.grandTotalCredit, 1200);
  assert.equal(tb.isBalanced, true);

  // Unknown account code in GL triggers integrity error instead of synthetic "General"
  store.ledger.push({
    _id: new mongoose.Types.ObjectId(),
    journalEntryId: journal._id,
    journalId: journal.journalNumber,
    lineIndex: 99,
    lineKey: `${journal.journalNumber}#99`,
    accountingPeriod: '2026-03',
    accountCode: '9999',
    accountName: 'Ghost',
    accountType: 'Asset',
    normalBalance: 'Debit',
    debitAmount: mongoose.Types.Decimal128.fromString('10.00'),
    creditAmount: mongoose.Types.Decimal128.fromString('0.00'),
    journalDate: new Date('2026-03-20'),
    postingDate: new Date('2026-03-20'),
  });
  await assert.rejects(() => computeTrialBalance('2026-03', deps), (err) => err instanceof AccountingError && err.statusCode === 500);
});

test('Trial Balance rejects aggregate cents beyond the safe integer range', async () => {
  const { deps, store } = createInMemoryAccountingDeps();
  const officer = { sub: new mongoose.Types.ObjectId().toString(), userId: 'ACC-1', role: 'accountingOfficer' };
  await createChartOfAccount({
    body: {
      accountCode: '1010',
      accountName: 'Cash',
      accountType: 'Asset',
      normalBalance: 'Debit',
    },
    actor: officer,
  }, deps);
  for (let index = 0; index < 2; index += 1) {
    store.ledger.push({
      _id: new mongoose.Types.ObjectId(),
      journalEntryId: new mongoose.Types.ObjectId(),
      journalId: `J-OVERFLOW-${index}`,
      lineIndex: 1,
      lineKey: `L-OVERFLOW-${index}`,
      accountingPeriod: '2026-03',
      accountCode: '1010',
      debitAmount: mongoose.Types.Decimal128.fromString('50000000000000.00'),
      creditAmount: mongoose.Types.Decimal128.fromString('0.00'),
      postingDate: new Date('2026-03-20T00:00:00.000Z'),
    });
  }

  await assert.rejects(
    () => computeTrialBalanceCents({ period: '2026-03' }, deps),
    (error) => error instanceof AccountingError &&
      error.statusCode === 500 &&
      error.message.includes('safe integer-cent range'),
  );
});

test('MDEX GL scopes keep cumulative as-of position separate from period activity', async () => {
  const { deps, store } = createInMemoryAccountingDeps();
  const officer = { sub: new mongoose.Types.ObjectId().toString(), userId: 'ACC-1', role: 'accountingOfficer' };
  await createChartOfAccount({ body: { accountCode: '1010', accountName: 'Cash', accountType: 'Asset', normalBalance: 'Debit' }, actor: officer }, deps);
  await createChartOfAccount({ body: { accountCode: '2010', accountName: 'Payable', accountType: 'Liability', normalBalance: 'Credit' }, actor: officer }, deps);
  await createChartOfAccount({ body: { accountCode: '4010', accountName: 'Income', accountType: 'Income', normalBalance: 'Credit' }, actor: officer }, deps);
  await createChartOfAccount({ body: { accountCode: '5010', accountName: 'Expense', accountType: 'Expense', normalBalance: 'Debit' }, actor: officer }, deps);

  const addLedgerEntry = ({ accountCode, debitAmount, creditAmount, accountingPeriod, postingDate }) => {
    store.ledger.push({
      _id: new mongoose.Types.ObjectId(),
      journalEntryId: new mongoose.Types.ObjectId(),
      journalId: `J-${store.ledger.length + 1}`,
      lineIndex: 1,
      lineKey: `L-${store.ledger.length + 1}`,
      accountingPeriod,
      accountCode,
      debitAmount: mongoose.Types.Decimal128.fromString(debitAmount),
      creditAmount: mongoose.Types.Decimal128.fromString(creditAmount),
      postingDate: new Date(postingDate),
    });
  };

  addLedgerEntry({ accountCode: '1010', debitAmount: '1000.00', creditAmount: '0.00', accountingPeriod: '2025-12', postingDate: '2025-12-31T23:59:59.000Z' });
  addLedgerEntry({ accountCode: '2010', debitAmount: '0.00', creditAmount: '400.00', accountingPeriod: '2025-12', postingDate: '2025-12-31T23:59:59.000Z' });
  addLedgerEntry({ accountCode: '1010', debitAmount: '50.00', creditAmount: '0.00', accountingPeriod: '2026-03', postingDate: '2026-03-10T12:00:00.000Z' });
  addLedgerEntry({ accountCode: '4010', debitAmount: '0.00', creditAmount: '50.00', accountingPeriod: '2026-03', postingDate: '2026-03-10T12:00:00.000Z' });
  addLedgerEntry({ accountCode: '5010', debitAmount: '10.00', creditAmount: '0.00', accountingPeriod: '2026-03', postingDate: '2026-03-20T12:00:00.000Z' });

  const position = await summarizeTrialBalanceByType({
    asOf: new Date('2026-03-15T00:00:00.000Z'),
  }, deps);
  assert.equal(position.accountTypeTotalsCents.Asset, 105000);
  assert.equal(position.accountTypeTotalsCents.Liability, 40000);
  assert.equal(position.accountTypeTotalsCents.Income, 5000);

  const performance = await summarizeTrialBalanceByType({ period: '2026-03' }, deps);
  assert.equal(performance.accountTypeTotalsCents.Asset, 5000);
  assert.equal(performance.accountTypeTotalsCents.Income, 5000);
  assert.equal(performance.accountTypeTotalsCents.Expense, 1000);

  const dateRange = await summarizeTrialBalanceByType({
    startDate: new Date('2026-03-01T00:00:00.000Z'),
    endDate: new Date('2026-03-15T23:59:59.999Z'),
  }, deps);
  assert.equal(dateRange.accountTypeTotalsCents.Asset, 5000);
  assert.equal(dateRange.accountTypeTotalsCents.Expense, 0);

  const periodCentsResult = await computeTrialBalanceCents({ period: '2026-03' }, deps);
  assert.equal(periodCentsResult.rows.find((row) => row.accountCode === '1010').debitBalanceCents, 5000);
  assert.equal(periodCentsResult.rows.find((row) => row.accountCode === '4010').creditBalanceCents, 5000);
  assert.equal(periodCentsResult.accountTypeTotalsCents.Asset, 5000);
  assert.equal(periodCentsResult.grandTotalDebitCents, 6000);
  assert.equal(periodCentsResult.grandTotalCreditCents, 5000);
  assert.equal(periodCentsResult.sourceEntryCount, 3);
  assert.equal(periodCentsResult.hasPostedEntries, true);

  const existingPeriodResult = await computeTrialBalance('2026-03', deps);
  assert.equal(existingPeriodResult.accountingPeriod, '2026-03');
  assert.equal(existingPeriodResult.rows.some((row) => 'debitBalanceCents' in row), false);
  assert.equal(existingPeriodResult.grandTotalDebit, 60);
  assert.equal(existingPeriodResult.grandTotalCredit, 50);

  await assert.rejects(
    () => computeTrialBalance({ period: '2026-03', asOf: new Date() }, deps),
    (error) => error instanceof AccountingError && error.statusCode === 400,
  );
});

test('3.1 & 3.6 HTTP authorization and staging isolation on accounting routes', async () => {
  const prevSecret = process.env.JWT_SECRET;
  process.env.JWT_SECRET = TEST_SECRET;

  const originalCoaFind = ChartOfAccount.find;
  ChartOfAccount.find = () => ({ sort: () => ({ lean: async () => [] }) });

  const server = http.createServer(app);
  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  const { port } = server.address();
  const baseUrl = `http://127.0.0.1:${port}/api/cooperative/accounting`;

  try {
    const itToken = makeToken({ sub: '507f1f77bcf86cd799439011', userId: 'IT-1', role: 'itAdmin' });
    const headToken = makeToken({ sub: '507f1f77bcf86cd799439012', userId: 'HA-1', role: 'headAdmin' });
    const bkToken = makeToken({ sub: '507f1f77bcf86cd799439013', userId: 'BK-1', role: 'bookkeepingOfficer' });
    const stagingToken = makeToken({ sub: '507f1f77bcf86cd799439014', userId: 'ACC-STG', role: 'accountingOfficer', staging: true });

    // IT Admin denied even on read
    const itRes = await fetch(`${baseUrl}/accounts`, { headers: { Authorization: `Bearer ${itToken}` } });
    assert.equal(itRes.status, 403);

    // Head Admin cannot create CoA or approve journals
    const headCoaRes = await fetch(`${baseUrl}/accounts`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${headToken}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ accountCode: '1010', accountName: 'Cash', accountType: 'Asset', normalBalance: 'Debit' }),
    });
    assert.equal(headCoaRes.status, 403);

    const headApproveRes = await fetch(`${baseUrl}/journals/507f1f77bcf86cd799439099/approve`, {
      method: 'PATCH',
      headers: { Authorization: `Bearer ${headToken}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({}),
    });
    assert.equal(headApproveRes.status, 403);

    // Bookkeeper can view CoA (proves authorizeModule middleware bug is fixed!)
    const bkViewRes = await fetch(`${baseUrl}/accounts`, { headers: { Authorization: `Bearer ${bkToken}` } });
    assert.equal(bkViewRes.status, 200);

    // Bookkeeper cannot approve or post
    const bkPostRes = await fetch(`${baseUrl}/journals/507f1f77bcf86cd799439099/post`, {
      method: 'PATCH',
      headers: { Authorization: `Bearer ${bkToken}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({}),
    });
    assert.equal(bkPostRes.status, 403);

    // Staging token cannot access production accounting endpoints (401 on audience mismatch, 403 on staging claim)
    const stagingRes = await fetch(`${baseUrl}/accounts`, { headers: { Authorization: `Bearer ${stagingToken}` } });
    assert.ok([401, 403].includes(stagingRes.status));
  } finally {
    ChartOfAccount.find = originalCoaFind;
    if (prevSecret === undefined) delete process.env.JWT_SECRET;
    else process.env.JWT_SECRET = prevSecret;
    await new Promise((resolve) => server.close(resolve));
  }
});
