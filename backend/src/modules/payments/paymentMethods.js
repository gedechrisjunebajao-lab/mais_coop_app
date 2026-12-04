/**
 * Payment methods accepted by both member-originated and staff-originated
 * transactions. A single source prevents the member and cashier flows from
 * drifting apart.
 */
const ALLOWED_PAYMENT_METHODS = Object.freeze([
  'Cash',
  'Bank Transfer',
  'Cooperative Check',
  'Payroll Deduction',
]);

module.exports = { ALLOWED_PAYMENT_METHODS };
