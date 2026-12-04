require('dotenv').config();
const app = require('./app');
const connectDB = require('./config/db');
const { recoverExpiredImports } = require('./modules/bankReconciliation/bankStatementService');
const { recoverExpiredReconciliations } = require('./modules/bankReconciliation/bankReconciliationService');

const PORT = process.env.PORT || 5000;

async function startServer() {
  const stagingEnabled = process.env.STAGING_ACCESS_ENABLED === 'true';
  const allowlist = String(process.env.STAGING_ACCOUNT_EMAILS || '')
    .split(',')
    .map((value) => value.trim())
    .filter(Boolean);
  if (process.env.NODE_ENV === 'production' && stagingEnabled) {
    throw new Error('Staging access cannot be enabled in production.');
  }
  if (stagingEnabled && allowlist.length === 0) {
    throw new Error('STAGING_ACCOUNT_EMAILS must contain at least one account when staging is enabled.');
  }
  await connectDB();
  await recoverBankReconciliationWork();
  let recoveryRunning = false;
  const recoveryTimer = setInterval(async () => {
    if (recoveryRunning) return;
    recoveryRunning = true;
    try {
      await recoverBankReconciliationWork();
    } catch (error) {
      console.error(`M10 recovery failed and will be retried: ${error.message}`);
    } finally {
      recoveryRunning = false;
    }
  }, 15000);
  recoveryTimer.unref();
  app.listen(PORT, () => {
    console.log(`Server running on port ${PORT}`);
  });
}

async function recoverBankReconciliationWork() {
  const statementResults = await recoverExpiredImports();
  const reconciliationResults = await recoverExpiredReconciliations();
  const recoveredCount = statementResults.length + reconciliationResults.length;
  if (recoveredCount > 0) console.log(`M10 recovery completed ${recoveredCount} operation(s).`);
}

startServer().catch((error) => {
  console.error(`Server startup failed: ${error.message}`);
  process.exitCode = 1;
});
