const test = require('node:test');
const assert = require('node:assert/strict');
const mongoose = require('mongoose');
const {
  TRANSITIONS,
  LoanStateError,
  computeAllowedActions,
  transitionLoanStatus,
} = require('../src/modules/loans/loanStateMachine');

test('loan state machine defines correct workflow paths', () => {
  assert.ok(TRANSITIONS['Draft']['Submitted'].includes('member'));
  assert.ok(TRANSITIONS['Submitted']['Pending Review'].includes('loanOfficer'));
  assert.ok(TRANSITIONS['Under Evaluation']['Endorsed'].includes('loanOfficer'));
  assert.ok(TRANSITIONS['For Final Approval']['Approved'].includes('headAdmin'));
});

test('computeAllowedActions filters actions by role', () => {
  const loan = { status: 'Submitted' };
  const actionsForLO = computeAllowedActions(loan, 'loanOfficer');
  assert.ok(actionsForLO.some((a) => a.targetStatus === 'Pending Review'));

  const actionsForMember = computeAllowedActions(loan, 'member');
  assert.equal(actionsForMember.length, 0);
});

test('transitionLoanStatus rejects invalid transitions and unpermitted roles', async () => {
  const loanId = 'LOAN-MOCK-1';
  let savedLoan = null;
  let createdAudit = null;

  const MockLoan = {
    findOne: async () => ({
      loanId,
      userId: new mongoose.Types.ObjectId(),
      memberId: 'MEM-01',
      status: 'Submitted',
      requestedAmount: mongoose.Types.Decimal128.fromString('1000.00'),
      approvedAmount: mongoose.Types.Decimal128.fromString('0'),
      stageHistory: [],
      save: async function() { savedLoan = this; },
    }),
  };

  const MockAuditLog = {
    create: async (data) => { createdAudit = data; },
  };

  // Member cannot transition Submitted -> Pending Review
  await assert.rejects(async () => {
    await transitionLoanStatus({
      loanId,
      targetStatus: 'Pending Review',
      actorId: new mongoose.Types.ObjectId(),
      actorUserId: 'member@test.com',
      actorRole: 'member',
      models: { Loan: MockLoan, AuditLog: MockAuditLog },
    });
  }, LoanStateError);
});

test('transitionLoanStatus requires remarks for returns and declines', async () => {
  const loanId = 'LOAN-MOCK-2';

  const MockLoan = {
    findOne: async () => ({
      loanId,
      userId: new mongoose.Types.ObjectId(),
      memberId: 'MEM-01',
      status: 'Under Evaluation',
      requestedAmount: mongoose.Types.Decimal128.fromString('1000.00'),
      approvedAmount: mongoose.Types.Decimal128.fromString('0'),
      stageHistory: [],
      save: async function() {},
    }),
  };

  await assert.rejects(async () => {
    await transitionLoanStatus({
      loanId,
      targetStatus: 'Returned for Correction',
      remarks: '',
      actorId: new mongoose.Types.ObjectId(),
      actorUserId: 'lo@test.com',
      actorRole: 'loanOfficer',
      models: { Loan: MockLoan, AuditLog: { create: async () => {} } },
    });
  }, LoanStateError);
});
