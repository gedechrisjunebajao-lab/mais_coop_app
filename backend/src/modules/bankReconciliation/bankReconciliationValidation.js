const { createHash } = require('node:crypto');
const { parse } = require('csv-parse/sync');
const { toCentsStrict } = require('../cooperative/loanComputationService');

const MAX_FILE_BYTES = 10 * 1024 * 1024;
const MAX_ROWS = 50000;
const ALLOWED_HEADERS = Object.freeze([
  'transaction_date',
  'description',
  'debit',
  'credit',
  'reference',
  'check_number',
  'external_transaction_id',
]);
const REQUIRED_HEADERS = Object.freeze([
  'transaction_date',
  'description',
  'debit',
  'credit',
]);

class BankReconciliationValidationError extends Error {
  constructor(statusCode, message, details = null) {
    super(message);
    this.name = 'BankReconciliationValidationError';
    this.statusCode = statusCode;
    this.details = details;
  }
}

function hash(value) {
  return createHash('sha256').update(value).digest('hex');
}

function toSignedCentsStrict(value) {
  const raw = String(value == null ? '' : value).trim();
  if (!/^-?\d+(\.\d{1,2})?$/.test(raw)) return null;
  const negative = raw.startsWith('-');
  const unsigned = negative ? raw.slice(1) : raw;
  const cents = toCentsStrict(unsigned);
  if (cents == null || !Number.isSafeInteger(negative ? -cents : cents)) return null;
  return negative ? -cents : cents;
}

function normalizePeriod(value) {
  const period = String(value == null ? '' : value).trim();
  if (!/^\d{4}-(0[1-9]|1[0-2])$/.test(period)) {
    throw new BankReconciliationValidationError(400, 'A valid accounting period (YYYY-MM) is required.');
  }
  return period;
}

function parseIsoDateOnly(value, lineNumber) {
  const raw = String(value == null ? '' : value).trim();
  if (!/^\d{4}-\d{2}-\d{2}$/.test(raw)) {
    throw new BankReconciliationValidationError(400, `Line ${lineNumber}: transaction_date must use YYYY-MM-DD.`);
  }
  const date = new Date(`${raw}T00:00:00.000Z`);
  if (Number.isNaN(date.getTime()) || date.toISOString().slice(0, 10) !== raw) {
    throw new BankReconciliationValidationError(400, `Line ${lineNumber}: transaction_date is not a real calendar date.`);
  }
  return date;
}

function safeFileName(value) {
  const name = String(value == null ? '' : value)
    .replace(/[\\/]/g, '_')
    .replace(/[\u0000-\u001f\u007f]/g, '')
    .trim();
  if (!name || name.length > 180) {
    throw new BankReconciliationValidationError(400, 'A valid CSV file name is required.');
  }
  return name;
}

function parseStatementCsv(buffer, {
  period: rawPeriod,
  openingBalance,
  closingBalance,
}) {
  if (!Buffer.isBuffer(buffer) || buffer.length === 0 || buffer.length > MAX_FILE_BYTES) {
    throw new BankReconciliationValidationError(400, 'CSV file must be between 1 byte and 10 MiB.');
  }

  const period = normalizePeriod(rawPeriod);
  const openingBalanceCents = toSignedCentsStrict(openingBalance);
  const closingBalanceCents = toSignedCentsStrict(closingBalance);
  if (openingBalanceCents == null || closingBalanceCents == null) {
    throw new BankReconciliationValidationError(400, 'Opening and closing balances must be valid amounts with at most 2 decimal places.');
  }

  let text;
  try {
    text = new TextDecoder('utf-8', { fatal: true }).decode(buffer);
  } catch (_error) {
    throw new BankReconciliationValidationError(400, 'CSV file must be valid UTF-8.');
  }

  let records;
  try {
    records = parse(text, {
      bom: true,
      skip_empty_lines: false,
      relax_column_count: false,
      relax_quotes: false,
      max_record_size: 10000,
    });
  } catch (error) {
    throw new BankReconciliationValidationError(400, `Invalid CSV: ${error.message}`);
  }

  if (!Array.isArray(records) || records.length < 2) {
    throw new BankReconciliationValidationError(400, 'CSV must contain a header and at least one statement line.');
  }
  const headers = records[0].map((header) => String(header).trim());
  if (new Set(headers).size !== headers.length) {
    throw new BankReconciliationValidationError(400, 'CSV headers must not contain duplicates.');
  }
  if (
    REQUIRED_HEADERS.some((header) => !headers.includes(header)) ||
    headers.some((header) => !ALLOWED_HEADERS.includes(header))
  ) {
    throw new BankReconciliationValidationError(
      400,
      `CSV headers must include ${REQUIRED_HEADERS.join(', ')} and may only include ${ALLOWED_HEADERS.join(', ')}.`,
    );
  }

  const rowCount = records.length - 1;
  if (rowCount > MAX_ROWS) {
    throw new BankReconciliationValidationError(400, 'CSV exceeds the 50,000-line limit.');
  }

  const [year, month] = period.split('-').map(Number);
  const periodStart = Date.UTC(year, month - 1, 1);
  const periodEndExclusive = Date.UTC(year, month, 1);
  const index = new Map(headers.map((header, position) => [header, position]));
  const lines = [];
  const duplicateGroups = new Map();
  const externalIds = new Set();
  let totalDebitsCents = 0;
  let totalCreditsCents = 0;

  for (let recordIndex = 1; recordIndex < records.length; recordIndex += 1) {
    const record = records[recordIndex];
    const lineNumber = recordIndex + 1;
    if (record.length !== headers.length) {
      throw new BankReconciliationValidationError(400, `Line ${lineNumber}: column count does not match the header.`);
    }

    const value = (name) => {
      const position = index.get(name);
      return position == null ? '' : String(record[position] == null ? '' : record[position]).trim();
    };
    const transactionDate = parseIsoDateOnly(value('transaction_date'), lineNumber);
    if (transactionDate.getTime() < periodStart || transactionDate.getTime() >= periodEndExclusive) {
      throw new BankReconciliationValidationError(400, `Line ${lineNumber}: transaction_date is outside period ${period}.`);
    }
    const description = value('description');
    if (!description || description.length > 500) {
      throw new BankReconciliationValidationError(400, `Line ${lineNumber}: description is required and must be at most 500 characters.`);
    }

    const debitRaw = value('debit');
    const creditRaw = value('credit');
    const debitCents = debitRaw ? toCentsStrict(debitRaw) : 0;
    const creditCents = creditRaw ? toCentsStrict(creditRaw) : 0;
    if (debitCents == null || creditCents == null || (debitCents > 0) === (creditCents > 0)) {
      throw new BankReconciliationValidationError(
        400,
        `Line ${lineNumber}: provide exactly one positive debit or credit amount with at most 2 decimal places.`,
      );
    }
    totalDebitsCents += debitCents;
    totalCreditsCents += creditCents;
    if (!Number.isSafeInteger(totalDebitsCents) || !Number.isSafeInteger(totalCreditsCents)) {
      throw new BankReconciliationValidationError(400, 'CSV totals exceed the safe integer-cent range.');
    }

    const externalTransactionId = value('external_transaction_id');
    if (externalTransactionId && externalIds.has(externalTransactionId)) {
      throw new BankReconciliationValidationError(400, `Line ${lineNumber}: external_transaction_id is duplicated.`);
    }
    if (externalTransactionId) externalIds.add(externalTransactionId);

    const line = {
      lineIndex: recordIndex,
      transactionDate,
      description,
      reference: value('reference').slice(0, 160),
      checkNumber: value('check_number').slice(0, 80),
      externalTransactionId: externalTransactionId.slice(0, 160),
      direction: debitCents > 0 ? 'Debit' : 'Credit',
      amountCents: debitCents || creditCents,
      signedAmountCents: creditCents - debitCents,
    };
    const fingerprintInput = JSON.stringify({
      date: transactionDate.toISOString().slice(0, 10),
      description: line.description,
      reference: line.reference,
      checkNumber: line.checkNumber,
      externalTransactionId: line.externalTransactionId,
      direction: line.direction,
      amountCents: line.amountCents,
    });
    line.fingerprint = hash(fingerprintInput);
    duplicateGroups.set(line.fingerprint, (duplicateGroups.get(line.fingerprint) || 0) + 1);
    lines.push(line);
  }

  const openingPlusCredits = openingBalanceCents + totalCreditsCents;
  const calculatedClosingCents = openingPlusCredits - totalDebitsCents;
  if (
    !Number.isSafeInteger(openingPlusCredits) ||
    !Number.isSafeInteger(calculatedClosingCents) ||
    calculatedClosingCents !== closingBalanceCents
  ) {
    throw new BankReconciliationValidationError(400, 'Statement opening balance plus credits minus debits must equal closing balance.');
  }

  for (const line of lines) {
    if (duplicateGroups.get(line.fingerprint) > 1) {
      line.duplicateReviewGroup = line.fingerprint;
    }
  }

  const canonicalRows = lines
    .map((line) => ({
      date: line.transactionDate.toISOString().slice(0, 10),
      description: line.description,
      reference: line.reference,
      checkNumber: line.checkNumber,
      externalTransactionId: line.externalTransactionId,
      direction: line.direction,
      amountCents: line.amountCents,
    }))
    .sort((left, right) => {
      const a = JSON.stringify(left);
      const b = JSON.stringify(right);
      return a < b ? -1 : a > b ? 1 : 0;
    });
  const canonicalFingerprint = hash(JSON.stringify({
    period,
    openingBalanceCents,
    closingBalanceCents,
    rows: canonicalRows,
  }));

  return {
    period,
    openingBalanceCents,
    closingBalanceCents,
    totalDebitsCents,
    totalCreditsCents,
    lineCount: lines.length,
    lines,
    canonicalFingerprint,
    fileSha256: hash(buffer),
  };
}

function formatCents(cents) {
  if (!Number.isSafeInteger(cents)) {
    throw new BankReconciliationValidationError(500, 'Money amount is outside the safe integer-cent range.');
  }
  const sign = cents < 0 ? '-' : '';
  const absolute = Math.abs(cents);
  return `${sign}${Math.floor(absolute / 100)}.${String(absolute % 100).padStart(2, '0')}`;
}

module.exports = {
  ALLOWED_HEADERS,
  MAX_FILE_BYTES,
  MAX_ROWS,
  BankReconciliationValidationError,
  formatCents,
  normalizePeriod,
  parseStatementCsv,
  safeFileName,
  toSignedCentsStrict,
};
