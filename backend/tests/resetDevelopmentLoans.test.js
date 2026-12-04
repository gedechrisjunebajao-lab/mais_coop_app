const test = require('node:test');
const assert = require('node:assert/strict');
const {
  assertExpectedCollectionNames,
  assertExpectedCounts,
  assertExpectedRelationships,
  areTargetsAlreadyEmpty,
  assertSafeBackupPath,
  assertSafeConfiguration,
  assertSnapshotsMatch,
  parseArgs,
} = require('../scripts/reset_development_loans');

test('reset defaults to read-only dry-run', () => {
  assert.equal(parseArgs([]).mode, 'dry-run');
  assert.throws(() => parseArgs(['--execute']), /requires --confirm-loan-reset/);
  assert.throws(
    () => parseArgs(['--execute', '--confirm-loan-reset=DELETE_LOANPRODUCTS_AND_LOANS']),
    /requires --writers-paused/,
  );
});

test('reset requires the exact confirmation and writer pause for execution', () => {
  const options = parseArgs([
    '--execute',
    '--confirm-loan-reset=DELETE_LOANPRODUCTS_AND_LOANS',
    '--writers-paused',
  ]);
  assert.equal(options.mode, 'execute');
  assert.equal(options.confirmed, true);
  assert.equal(options.writersPaused, true);
});

test('reset only accepts the audited local development database', () => {
  assert.deepEqual(
    assertSafeConfiguration('mongodb://127.0.0.1:27017/mais_coop_app', 'development', 'mais_coop_app'),
    { host: '127.0.0.1:27017', databaseName: 'mais_coop_app' },
  );
  assert.throws(
    () => assertSafeConfiguration('mongodb://remote:27017/mais_coop_app', 'development', 'mais_coop_app'),
    /restricted to/,
  );
  assert.throws(
    () => assertSafeConfiguration('mongodb://127.0.0.1:27017/other', 'development', 'other'),
    /restricted to/,
  );
  assert.throws(
    () => assertSafeConfiguration('mongodb://127.0.0.1:27017/mais_coop_app', 'production', 'mais_coop_app'),
    /NODE_ENV=development/,
  );
});

test('reset refuses changed collection inventories, target counts, or relationships', () => {
  const expectedCounts = {
    accounts: 10,
    auditlogs: 83,
    loanproducts: 6,
    loans: 14,
    transactions: 10,
    users: 16,
  };
  const expectedRelationships = {
    accountReferencesMissingUsers: 0,
    activeLoansMissingReleaseDate: 2,
    activeLoansMissingSchedule: 3,
    loanProductReferencesDangling: 0,
    loanProductReferencesNull: 1,
    loanProductReferencesPresent: 13,
    loanUserReferencesMissing: 0,
    loanRepaymentTransactions: 0,
    loanDisbursementTransactions: 0,
    transactionsWithLoanReference: 0,
    memberUsersWithoutAccounts: 1,
    postedTransactions: 10,
    loanStatusCounts: {
      Active: 3,
      Endorsed: 3,
      'Returned for Correction': 1,
      Submitted: 7,
    },
  };
  assert.throws(() => assertExpectedCollectionNames(['users', 'loans']), /inventory differs/);
  assert.throws(
    () => assertExpectedCounts({ ...expectedCounts, loans: 13 }),
    /Expected 14 loans/,
  );
  assert.throws(
    () => assertExpectedCounts({ ...expectedCounts, loans: 0, loanproducts: 6 }, { targetsAlreadyEmpty: true }),
    /Expected 0 loanproducts/,
  );
  assert.doesNotThrow(() => assertExpectedCounts(
    { ...expectedCounts, loans: 0, loanproducts: 0 },
    { targetsAlreadyEmpty: true },
  ));
  assert.throws(
    () => assertExpectedRelationships({ ...expectedRelationships, loanProductReferencesDangling: 1 }),
    /loanProductReferencesDangling/,
  );
  assert.doesNotThrow(() => assertExpectedRelationships({
    ...expectedRelationships,
    activeLoansMissingReleaseDate: 0,
    activeLoansMissingSchedule: 0,
    loanProductReferencesNull: 0,
    loanProductReferencesPresent: 0,
    loanStatusCounts: {},
  }, { targetsAlreadyEmpty: true }));
  assert.equal(areTargetsAlreadyEmpty({ loans: 0, loanproducts: 0 }), true);
  assert.equal(areTargetsAlreadyEmpty({ loans: 14, loanproducts: 6 }), false);
  assert.throws(
    () => areTargetsAlreadyEmpty({ loans: 0, loanproducts: 6 }),
    /partial reset/,
  );
});

test('backup destination must remain local, outside the repository, and outside OneDrive', () => {
  assert.doesNotThrow(() => assertSafeBackupPath(
    require('node:path').join(process.env.LOCALAPPDATA, 'mais-coop-reset-backups'),
  ));
  assert.throws(() => assertSafeBackupPath(process.cwd()), /Backup path must be a child/);
});

test('post-reset verification rejects any non-target data or index change', () => {
  const before = {
    names: ['loans', 'loanproducts', 'users'],
    snapshot: {
      loans: { count: 14, documentHash: 'loan-docs', indexHash: 'loan-indexes' },
      loanproducts: { count: 6, documentHash: 'product-docs', indexHash: 'product-indexes' },
      users: { count: 16, documentHash: 'user-docs', indexHash: 'user-indexes' },
    },
  };
  const after = {
    names: ['loans', 'loanproducts', 'users'],
    snapshot: {
      loans: { count: 0, documentHash: 'empty-loans', indexHash: 'loan-indexes' },
      loanproducts: { count: 0, documentHash: 'empty-products', indexHash: 'product-indexes' },
      users: { count: 16, documentHash: 'user-docs', indexHash: 'user-indexes' },
    },
  };
  assert.doesNotThrow(() => assertSnapshotsMatch(before, after, { allowTargetDeletion: true }));
  after.snapshot.users.documentHash = 'changed-user-data';
  assert.throws(
    () => assertSnapshotsMatch(before, after, { allowTargetDeletion: true }),
    /Collection users changed/,
  );
  after.snapshot.users.documentHash = 'user-docs';
  after.snapshot.loans.indexHash = 'changed-loan-index';
  assert.throws(
    () => assertSnapshotsMatch(before, after, { allowTargetDeletion: true }),
    /Target collection loans is not empty or its indexes changed/,
  );
});
