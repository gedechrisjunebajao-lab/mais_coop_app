require('dotenv').config();

const crypto = require('node:crypto');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { spawnSync } = require('node:child_process');
const mongoose = require('mongoose');

const DATABASE_NAME = 'mais_coop_app';
const TARGET_COLLECTIONS = ['loans', 'loanproducts'];
const CONFIRMATION_TOKEN = 'DELETE_LOANPRODUCTS_AND_LOANS';
const EXPECTED_COLLECTION_NAMES = [
  'accounts',
  'accountingperiods',
  'appointments',
  'auditlogs',
  'chartofaccounts',
  'conversations',
  'generalledgers',
  'journalentries',
  'loans',
  'loanproducts',
  'messages',
  'notifications',
  'repaymentschedules',
  'transactions',
  'users',
];
const EXPECTED_COUNTS = {
  accounts: 10,
  auditlogs: 83,
  loanproducts: 6,
  loans: 14,
  transactions: 10,
  users: 16,
};
const EXPECTED_LOAN_STATUSES = {
  Active: 3,
  Endorsed: 3,
  'Returned for Correction': 1,
  Submitted: 7,
};
const LOCAL_APP_DATA = process.env.LOCALAPPDATA || path.join(os.homedir(), 'AppData', 'Local');
const REPOSITORY_ROOT = path.resolve(__dirname, '..', '..');
const DEFAULT_BACKUP_DIR = path.join(LOCAL_APP_DATA, 'mais-coop-reset-backups');
const DEFAULT_TOOLS_BIN = path.join(
  LOCAL_APP_DATA,
  'MongoDB',
  'DatabaseTools',
  '100.20.1',
  'mongodb-database-tools-windows-x86_64-100.20.1',
  'bin',
);

function parseArgs(argv) {
  const options = {
    mode: 'dry-run',
    confirmed: false,
    writersPaused: false,
    backupDir: DEFAULT_BACKUP_DIR,
    toolsBin: process.env.MONGODB_TOOLS_BIN || DEFAULT_TOOLS_BIN,
  };

  for (const arg of argv) {
    if (arg === '--dry-run') {
      options.mode = 'dry-run';
    } else if (arg === '--execute') {
      options.mode = 'execute';
    } else if (arg === '--writers-paused') {
      options.writersPaused = true;
    } else if (arg === `--confirm-loan-reset=${CONFIRMATION_TOKEN}`) {
      options.confirmed = true;
    } else if (arg.startsWith('--backup-dir=')) {
      options.backupDir = arg.slice('--backup-dir='.length);
    } else if (arg.startsWith('--mongo-tools-bin=')) {
      options.toolsBin = arg.slice('--mongo-tools-bin='.length);
    } else if (arg === '--help') {
      options.mode = 'help';
    } else {
      throw new Error(`Unknown option: ${arg}`);
    }
  }

  if (options.mode === 'execute' && !options.confirmed) {
    throw new Error(`Execution requires --confirm-loan-reset=${CONFIRMATION_TOKEN}.`);
  }
  if (options.mode === 'execute' && !options.writersPaused) {
    throw new Error('Execution requires --writers-paused after all normal and staging writers are stopped.');
  }
  return options;
}

function assertSafeConfiguration(uriValue, nodeEnv, connectedDatabaseName) {
  if (!uriValue) throw new Error('MONGO_URI is required.');
  if (nodeEnv !== 'development') throw new Error('Reset is allowed only when NODE_ENV=development.');

  let uri;
  try {
    uri = new URL(uriValue);
  } catch (_error) {
    throw new Error('MONGO_URI must be a valid MongoDB connection URI.');
  }

  const configuredDatabaseName = decodeURIComponent(uri.pathname.replace(/^\//, '').split('/')[0] || '');
  if (uri.protocol !== 'mongodb:' || uri.host !== '127.0.0.1:27017') {
    throw new Error('Reset is restricted to mongodb://127.0.0.1:27017/mais_coop_app.');
  }
  if (configuredDatabaseName !== DATABASE_NAME || connectedDatabaseName !== DATABASE_NAME) {
    throw new Error(`Reset is restricted to the ${DATABASE_NAME} database.`);
  }
  return { host: uri.host, databaseName: connectedDatabaseName };
}

function assertStandalone(hello) {
  if (hello.setName || hello.msg === 'isdbgrid' || hello.isreplicaset) {
    throw new Error('Reset requires a standalone MongoDB topology.');
  }
}

function assertExpectedCollectionNames(names) {
  const actual = [...names].sort();
  const expected = [...EXPECTED_COLLECTION_NAMES].sort();
  if (JSON.stringify(actual) !== JSON.stringify(expected)) {
    throw new Error('Collection inventory differs from the audited database; refusing reset.');
  }
}

function assertExpectedCounts(counts, { targetsAlreadyEmpty = false } = {}) {
  for (const [collection, expected] of Object.entries(EXPECTED_COUNTS)) {
    const targetCount = TARGET_COLLECTIONS.includes(collection);
    const expectedCount = targetCount && targetsAlreadyEmpty ? 0 : expected;
    if (counts[collection] !== expectedCount) {
      throw new Error(
        `Expected ${expectedCount} ${collection} documents, found ${counts[collection] ?? 'none'}; refusing reset.`,
      );
    }
  }
}

function assertExpectedRelationships(relationships, { targetsAlreadyEmpty = false } = {}) {
  const expected = {
    accountReferencesMissingUsers: 0,
    activeLoansMissingReleaseDate: targetsAlreadyEmpty ? 0 : 2,
    activeLoansMissingSchedule: targetsAlreadyEmpty ? 0 : 3,
    loanProductReferencesDangling: 0,
    loanProductReferencesNull: targetsAlreadyEmpty ? 0 : 1,
    loanProductReferencesPresent: targetsAlreadyEmpty ? 0 : 13,
    loanUserReferencesMissing: 0,
    loanRepaymentTransactions: 0,
    loanDisbursementTransactions: 0,
    transactionsWithLoanReference: 0,
    memberUsersWithoutAccounts: 1,
    postedTransactions: 10,
  };

  for (const [key, expectedValue] of Object.entries(expected)) {
    if (relationships[key] !== expectedValue) {
      throw new Error(
        `Audited relationship check ${key} expected ${expectedValue}, found ${relationships[key] ?? 'none'}; refusing reset.`,
      );
    }
  }

  const statuses = Object.fromEntries(
    Object.entries(relationships.loanStatusCounts || {}).sort(([left], [right]) => left.localeCompare(right)),
  );
  const expectedStatuses = Object.fromEntries(
    Object.entries(EXPECTED_LOAN_STATUSES).sort(([left], [right]) => left.localeCompare(right)),
  );
  const expectedLoanStatuses = targetsAlreadyEmpty ? {} : expectedStatuses;
  if (JSON.stringify(statuses) !== JSON.stringify(expectedLoanStatuses)) {
    throw new Error('Loan status distribution differs from the audit; refusing reset.');
  }
}

function ejsonStringify(value) {
  const { EJSON } = mongoose.mongo.BSON;
  return EJSON.stringify(value, null, 0, { relaxed: false });
}

function hashValue(value) {
  return crypto.createHash('sha256').update(ejsonStringify(value)).digest('hex');
}

async function readCollectionNames(db) {
  const collections = await db.listCollections({}, { nameOnly: true }).toArray();
  const names = collections.map(({ name }) => name).sort();
  assertExpectedCollectionNames(names);
  return names;
}

async function readCounts(db, names) {
  const pairs = await Promise.all(names.map(async (name) => [
    name,
    await db.collection(name).countDocuments({}),
  ]));
  return Object.fromEntries(pairs);
}

async function readCollectionFingerprint(collection) {
  const hash = crypto.createHash('sha256');
  const cursor = collection.find({}).sort({ _id: 1 });
  let count = 0;
  while (await cursor.hasNext()) {
    const document = await cursor.next();
    hash.update(ejsonStringify(document));
    hash.update('\n');
    count += 1;
  }
  const indexes = await collection.listIndexes().toArray();
  return {
    count,
    documentHash: hash.digest('hex'),
    indexHash: hashValue(indexes),
    indexCount: indexes.length,
  };
}

async function readDatabaseSnapshot(db, names) {
  const entries = await Promise.all(names.map(async (name) => [
    name,
    await readCollectionFingerprint(db.collection(name)),
  ]));
  return Object.fromEntries(entries);
}

async function readRelationshipSummary(db, { targetsAlreadyEmpty = false } = {}) {
  const users = await db.collection('users').find({}, { projection: { role: 1 } }).toArray();
  const accounts = await db.collection('accounts').find({}, { projection: { userId: 1 } }).toArray();
  const loans = await db.collection('loans')
    .find({}, { projection: { userId: 1, loanProductId: 1, status: 1, releaseDate: 1 } })
    .toArray();
  const products = await db.collection('loanproducts').find({}, { projection: { _id: 1 } }).toArray();
  const schedules = await db.collection('repaymentschedules').find({}, { projection: { loanId: 1 } }).toArray();

  const userIds = new Set(users.map(({ _id }) => String(_id)));
  const accountUserIds = new Set(accounts.map(({ userId }) => String(userId)));
  const productIds = new Set(products.map(({ _id }) => String(_id)));
  const loanStatusCounts = {};
  for (const loan of loans) {
    const status = loan.status || '(missing)';
    loanStatusCounts[status] = (loanStatusCounts[status] || 0) + 1;
  }
  const activeLoans = loans.filter(({ status }) => status === 'Active');
  const scheduleLoanIds = new Set(schedules.map(({ loanId }) => String(loanId)));
  const relationships = {
    accountReferencesMissingUsers: accounts.filter(({ userId }) => !userIds.has(String(userId))).length,
    activeLoansMissingReleaseDate: activeLoans.filter(({ releaseDate }) => !releaseDate).length,
    activeLoansMissingSchedule: activeLoans.filter(({ _id }) => !scheduleLoanIds.has(String(_id))).length,
    loanProductReferencesDangling: loans.filter(
      ({ loanProductId }) => loanProductId != null && !productIds.has(String(loanProductId)),
    ).length,
    loanProductReferencesNull: loans.filter(({ loanProductId }) => loanProductId == null).length,
    loanProductReferencesPresent: loans.filter(({ loanProductId }) => loanProductId != null).length,
    loanUserReferencesMissing: loans.filter(({ userId }) => !userIds.has(String(userId))).length,
    loanRepaymentTransactions: await db.collection('transactions').countDocuments({
      transactionType: 'Loan Repayment',
    }),
    loanDisbursementTransactions: await db.collection('transactions').countDocuments({
      transactionType: 'Loan Disbursement',
    }),
    transactionsWithLoanReference: await db.collection('transactions').countDocuments({
      relatedLoanId: { $exists: true, $ne: null },
    }),
    memberUsersWithoutAccounts: users.filter(
      ({ role, _id }) => role === 'member' && !accountUserIds.has(String(_id)),
    ).length,
    postedTransactions: await db.collection('transactions').countDocuments({ status: 'Posted' }),
    loanStatusCounts,
  };
  assertExpectedRelationships(relationships, { targetsAlreadyEmpty });
  return relationships;
}

async function captureBaseline(db) {
  const names = await readCollectionNames(db);
  const counts = await readCounts(db, names);
  const targetsAlreadyEmpty = areTargetsAlreadyEmpty(counts);
  assertExpectedCounts(counts, { targetsAlreadyEmpty });
  const relationships = await readRelationshipSummary(db, { targetsAlreadyEmpty });
  const snapshot = await readDatabaseSnapshot(db, names);
  return { names, counts, relationships, snapshot, targetsAlreadyEmpty };
}

function areTargetsAlreadyEmpty(counts) {
  const targetsEmpty = TARGET_COLLECTIONS.map((name) => counts[name] === 0);
  if (targetsEmpty.some(Boolean) && !targetsEmpty.every(Boolean)) {
    throw new Error('Only one target collection is empty; refusing to continue from a partial reset.');
  }
  return targetsEmpty.every(Boolean);
}

function assertSnapshotsMatch(before, after, { allowTargetDeletion = false } = {}) {
  if (JSON.stringify([...before.names].sort()) !== JSON.stringify([...after.names].sort())) {
    throw new Error('Collection names changed during reset; refusing to report success.');
  }
  for (const name of before.names) {
    const original = before.snapshot[name];
    const current = after.snapshot[name];
    if (TARGET_COLLECTIONS.includes(name) && allowTargetDeletion) {
      if (current.count !== 0 || current.indexHash !== original.indexHash) {
        throw new Error(`Target collection ${name} is not empty or its indexes changed.`);
      }
      continue;
    }
    if (
      current.count !== original.count
      || current.documentHash !== original.documentHash
      || current.indexHash !== original.indexHash
    ) {
      throw new Error(`Collection ${name} changed outside the approved reset scope.`);
    }
  }
}

function assertSafeBackupPath(backupDir) {
  const resolved = path.resolve(backupDir);
  const localRoot = path.resolve(LOCAL_APP_DATA);
  const relativeToLocal = path.relative(localRoot, resolved);
  const relativeToRepo = path.relative(REPOSITORY_ROOT, resolved);
  const oneDriveRoots = [
    process.env.OneDrive,
    process.env.OneDriveConsumer,
    process.env.OneDriveCommercial,
  ].filter(Boolean).map((root) => path.resolve(root));
  const isUnderOneDrive = oneDriveRoots.some((root) => {
    const relative = path.relative(root, resolved);
    return relative === '' || (!relative.startsWith(`..${path.sep}`) && relative !== '..' && !path.isAbsolute(relative));
  });

  if (
    relativeToLocal === ''
    || relativeToLocal === '..'
    || relativeToLocal.startsWith(`..${path.sep}`)
    || path.isAbsolute(relativeToLocal)
    || relativeToRepo === ''
    || (!relativeToRepo.startsWith(`..${path.sep}`) && relativeToRepo !== '..' && !path.isAbsolute(relativeToRepo))
    || isUnderOneDrive
  ) {
    throw new Error('Backup path must be a child of local AppData and outside the repository and cloud-sync folders.');
  }
  return resolved;
}

function runTool(executable, args) {
  const result = spawnSync(executable, args, {
    encoding: 'utf8',
    windowsHide: true,
    maxBuffer: 8 * 1024 * 1024,
  });
  if (result.error) throw new Error(`${path.basename(executable)} failed: ${result.error.message}`);
  const output = `${result.stdout || ''}\n${result.stderr || ''}`.trim();
  if (result.status !== 0) {
    throw new Error(`${path.basename(executable)} exited with status ${result.status}: ${output.slice(-2000)}`);
  }
  return output;
}

function findBackupTools(toolsBin) {
  const dump = path.join(toolsBin, process.platform === 'win32' ? 'mongodump.exe' : 'mongodump');
  const restore = path.join(toolsBin, process.platform === 'win32' ? 'mongorestore.exe' : 'mongorestore');
  if (!fs.existsSync(dump) || !fs.existsSync(restore)) {
    throw new Error(`mongodump and mongorestore must exist in ${toolsBin}.`);
  }
  return { dump, restore };
}

function hashFile(filePath) {
  return new Promise((resolve, reject) => {
    const hash = crypto.createHash('sha256');
    const stream = fs.createReadStream(filePath);
    stream.on('data', (chunk) => hash.update(chunk));
    stream.on('error', reject);
    stream.on('end', () => resolve(hash.digest('hex')));
  });
}

function redact(value, uri) {
  return String(value).split(uri || '\u0000').join('[redacted MongoDB URI]');
}

async function createAndVerifyBackup({ uri, backupDir, toolsBin, timestamp }) {
  const resolvedBackupDir = assertSafeBackupPath(backupDir);
  fs.mkdirSync(resolvedBackupDir, { recursive: true });
  const { dump, restore } = findBackupTools(toolsBin);
  const archivePath = path.join(resolvedBackupDir, `${DATABASE_NAME}-${timestamp}.archive.gz`);
  const configPath = path.join(resolvedBackupDir, `.mongodb-tools-${process.pid}.yml`);
  const configContents = `uri: ${JSON.stringify(uri)}\n`;
  fs.writeFileSync(configPath, configContents, { flag: 'wx' });

  try {
    runTool(dump, [
      `--config=${configPath}`,
      `--db=${DATABASE_NAME}`,
      `--archive=${archivePath}`,
      '--gzip',
      '--quiet',
    ]);
    const archiveStats = fs.statSync(archivePath);
    if (!archiveStats.isFile() || archiveStats.size === 0) {
      throw new Error('mongodump produced an empty or missing backup archive.');
    }
    const archiveHash = await hashFile(archivePath);
    const verification = runTool(restore, [
      `--config=${configPath}`,
      `--archive=${archivePath}`,
      '--gzip',
      '--dryRun',
      '--verbose',
      `--nsInclude=${DATABASE_NAME}.*`,
    ]);
    if (!/dry.?run/i.test(verification)) {
      throw new Error('mongorestore did not confirm dry-run verification of the archive.');
    }
    return {
      archivePath,
      bytes: archiveStats.size,
      sha256: archiveHash,
    };
  } finally {
    fs.rmSync(configPath, { force: true });
  }
}

function printReport(report) {
  console.log(JSON.stringify(report, null, 2));
}

function printHelp() {
  console.log([
    'Read-only by default. From backend/:',
    '  node scripts/reset_development_loans.js --dry-run',
    '  node scripts/reset_development_loans.js --execute',
    `    --confirm-loan-reset=${CONFIRMATION_TOKEN} --writers-paused`,
    '    [--backup-dir=<local AppData child>] [--mongo-tools-bin=<bin directory>]',
    'Execution always creates and verifies a full database backup before deleting documents.',
  ].join('\n'));
}

async function main(argv = process.argv.slice(2)) {
  const options = parseArgs(argv);
  if (options.mode === 'help') {
    printHelp();
    return;
  }
  if (!process.env.MONGO_URI) throw new Error('MONGO_URI is required.');
  if (options.mode === 'execute') assertSafeBackupPath(options.backupDir);

  await mongoose.connect(process.env.MONGO_URI, { serverSelectionTimeoutMS: 10000 });
  try {
    const db = mongoose.connection.db;
    const config = assertSafeConfiguration(
      process.env.MONGO_URI,
      process.env.NODE_ENV,
      db.databaseName,
    );
    const hello = await db.admin().command({ hello: 1 });
    assertStandalone(hello);
    const baseline = await captureBaseline(db);
    const report = {
      mode: options.mode,
      database: config.databaseName,
      host: config.host,
      topology: 'standalone',
      nodeEnv: process.env.NODE_ENV,
      stagingAccessEnabled: process.env.STAGING_ACCESS_ENABLED === 'true',
      counts: baseline.counts,
      relationships: baseline.relationships,
      targets: {
        loanproducts: baseline.counts.loanproducts,
        loans: baseline.counts.loans,
      },
      targetsAlreadyEmpty: baseline.targetsAlreadyEmpty,
      indexCounts: Object.fromEntries(
        Object.entries(baseline.snapshot).map(([name, value]) => [name, value.indexCount]),
      ),
    };

    if (options.mode === 'dry-run' || baseline.targetsAlreadyEmpty) {
      printReport({ ...report, deletionPerformed: false });
      return;
    }

    const timestamp = new Date().toISOString().replace(/[:.]/g, '-');
    const backup = await createAndVerifyBackup({
      uri: process.env.MONGO_URI,
      backupDir: options.backupDir,
      toolsBin: options.toolsBin,
      timestamp,
    });
    const afterBackup = await captureBaseline(db);
    assertSnapshotsMatch(baseline, afterBackup);

    const loanResult = await db.collection('loans').deleteMany({});
    if (loanResult.deletedCount !== EXPECTED_COUNTS.loans) {
      throw new Error(`Expected to delete ${EXPECTED_COUNTS.loans} loans, deleted ${loanResult.deletedCount}.`);
    }
    const productResult = await db.collection('loanproducts').deleteMany({});
    if (productResult.deletedCount !== EXPECTED_COUNTS.loanproducts) {
      throw new Error(
        `Expected to delete ${EXPECTED_COUNTS.loanproducts} loan products, deleted ${productResult.deletedCount}.`,
      );
    }

    const after = await capturePostResetSnapshot(db);
    assertSnapshotsMatch(baseline, after, { allowTargetDeletion: true });
    printReport({
      ...report,
      backup,
      deleted: {
        loans: loanResult.deletedCount,
        loanproducts: productResult.deletedCount,
      },
      afterCounts: after.counts,
      afterIndexCounts: Object.fromEntries(
        Object.entries(after.snapshot).map(([name, value]) => [name, value.indexCount]),
      ),
      preservedCollectionsVerified: true,
      indexesPreserved: true,
      deletionPerformed: true,
    });
  } finally {
    await mongoose.disconnect();
  }
}

async function capturePostResetSnapshot(db) {
  const names = await readCollectionNames(db);
  const counts = await readCounts(db, names);
  for (const name of TARGET_COLLECTIONS) {
    if (counts[name] !== 0) throw new Error(`Post-reset verification failed: ${name} contains ${counts[name]} documents.`);
  }
  const snapshot = await readDatabaseSnapshot(db, names);
  return { names, counts, snapshot };
}

module.exports = {
  assertExpectedCollectionNames,
  assertExpectedCounts,
  assertExpectedRelationships,
  areTargetsAlreadyEmpty,
  assertSafeBackupPath,
  assertSafeConfiguration,
  assertSnapshotsMatch,
  parseArgs,
};

if (require.main === module) {
  main().catch(async (error) => {
    const safeMessage = redact(error.message, process.env.MONGO_URI);
    console.error(`Development loan reset failed: ${safeMessage}`);
    await mongoose.disconnect().catch(() => {});
    process.exitCode = 1;
  });
}
