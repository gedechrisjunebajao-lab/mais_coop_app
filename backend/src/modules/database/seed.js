require('dotenv').config();
const mongoose = require('mongoose');
const bcrypt = require('bcryptjs');
const connectDB = require('../../config/db');
const User = require('../users/User');
const Account = require('../users/Account');
const Loan = require('../loans/Loan');
const LoanProduct = require('../loans/LoanProduct');
const Transaction = require('../payments/Transaction');
const RepaymentSchedule = require('../loans/RepaymentSchedule');
const Appointment = require('../appointments/Appointment');
const AuditLog = require('../audit/AuditLog');

async function seed() {
  await connectDB();
  try {
    await User.collection.dropIndex('externalId_1');
  } catch (error) {
    if (error.codeName !== 'IndexNotFound') throw error;
  }
  const passwordHash = await bcrypt.hash(process.env.SEED_PASSWORD || 'MaisCoop@2026', 12);

  const staff = [
    // Requirement: System Requirement - Mais Coop.docx - IT Admin and staff roles
    ['EMP-IT-001', 'Alex', 'Vance', 'it.admin@maiscoop.test', 'itAdmin'],
    ['EMP-ADMIN-001', 'Avery', 'Chen', 'admin@maiscoop.test', 'headAdmin'],
    ['EMP-LO-001', 'Jordan', 'Lee', 'loan.officer@maiscoop.test', 'loanOfficer'],
    ['EMP-AO-001', 'Casey', 'Rivera', 'account.officer@maiscoop.test', 'accountingOfficer'],
    ['EMP-BK-001', 'Morgan', 'Patel', 'bookkeeping@maiscoop.test', 'bookkeepingOfficer'],
    ['EMP-CS-001', 'Riley', 'Santos', 'cashier@maiscoop.test', 'cashier'],
  ];

  for (const [userId, firstName, lastName, email, role] of staff) {
    await User.findOneAndUpdate(
      { email },
      {
        userId,
        firstName,
        lastName,
        email,
        passwordHash,
        role,
        profileCompletionStatus: 'Complete',
        accountStatus: 'Active',
        membershipStatus: role === 'headAdmin' ? 'Active' : 'Active',
      },
      { upsert: true, new: true, setDefaultsOnInsert: true },
    );
  }

  const loanProductsConfigs = [
    {
      name: 'Short Term Loan',
      min: '5000',
      max: '100000',
      rate: '0.03',
      term: 11,
      reqs: [
        'Active membership & maintaining savings >= ₱2,000.00',
        'Minimum share capital of ₱5,000.00',
        'No past-due loans (15+ days past due blocks applications)',
        'Regular member co-maker or equivalent share/savings',
      ],
    },
    {
      name: 'Long Term Loan',
      min: '50000',
      max: '500000',
      rate: '0.01',
      term: 60,
      reqs: [
        'Active membership & maintaining savings >= ₱2,000.00',
        'Required share capital >= 30% of principal amount',
        '2 co-makers (or 0 if share + savings >= loan amount)',
        'Net Take Home Pay certificate & valid ID',
      ],
    },
    {
      name: 'Employees Benefits Loan',
      min: '5000',
      max: '150000',
      rate: '0.02',
      term: 6,
      reqs: [
        'Active membership & maintaining savings >= ₱2,000.00',
        'Minimum share capital of ₱10,000.00',
        'Up to 90% of employee benefit; 2%/mo interest deducted upfront',
      ],
    },
    {
      name: 'Petty Cash',
      min: '1000',
      max: '2000',
      rate: '0.05',
      term: 1,
      reqs: [
        'Active membership & maintaining savings >= ₱2,000.00',
        'Minimum share capital of ₱5,000.00',
        '₱1,000 (JO) / ₱2,000 (Regular), 1-month term, no deductions',
      ],
    },
    {
      name: 'Travel Loan',
      min: '20000',
      max: '50000',
      rate: '0.02',
      term: 6,
      reqs: [
        'Active membership & maintaining savings >= ₱2,000.00',
        'Share capital >= ₱30,000.00 (Regular) or ₱10,000.00 (Non-regular)',
        'Valid Passport & itinerary',
      ],
    },
  ];

  for (const p of loanProductsConfigs) {
    await LoanProduct.findOneAndUpdate(
      { name: p.name },
      {
        name: p.name,
        minimumAmount: mongoose.Types.Decimal128.fromString(p.min),
        maximumAmount: mongoose.Types.Decimal128.fromString(p.max),
        interestRate: mongoose.Types.Decimal128.fromString(p.rate),
        maximumTermMonths: p.term,
        shareCapitalMultiplier: mongoose.Types.Decimal128.fromString('3'),
        eligibilityRequirements: p.reqs,
        status: 'Active',
      },
      { upsert: true, new: true, setDefaultsOnInsert: true },
    );
  }
  const shortTerm = await LoanProduct.findOne({ name: 'Short Term Loan' });

  const loanOfficer = await User.findOne({ role: 'loanOfficer' });
  for (let index = 1; index <= 10; index += 1) {
    const memberId = `MC-2026-${String(index).padStart(3, '0')}`;
    const email = `member${index}@maiscoop.test`;
    const eligible = index <= 7 || index === 10;
    const shareCapital = index === 8 ? 3000 : index === 9 ? 10000 : 12000 + index * 2500;
    const savings = index === 9 ? 1000 : 8000 + index * 1500;
    const activeBalance = index >= 5 && index <= 7 ? 5000 * (index - 4) : index === 9 ? 3500 : index === 10 ? 0 : 0;
    const membershipStatus = index === 9 ? 'Suspended' : 'Active';
    const profileStatus = index === 9 ? 'Incomplete' : 'Complete';

    const user = await User.findOneAndUpdate(
      { email },
      {
        userId: `MEM-${String(index).padStart(3, '0')}`,
        memberId,
        firstName: `Member${index}`,
        middleName: '',
        lastName: 'MAIS',
        email,
        phoneNumber: `0917${String(index).padStart(7, '0')}`,
        passwordHash,
        role: 'member',
        membershipDate: new Date(2025, 0, index),
        membershipStatus,
        profileCompletionStatus: profileStatus,
        accountStatus: 'Active',
      },
      { upsert: true, new: true, setDefaultsOnInsert: true },
    );

    const account = await Account.findOneAndUpdate(
      { userId: user._id },
      {
        userId: user._id,
        memberId,
        shareCapital: mongoose.Types.Decimal128.fromString(shareCapital.toFixed(2)),
        savingsBalance: mongoose.Types.Decimal128.fromString(savings.toFixed(2)),
        availableBalance: mongoose.Types.Decimal128.fromString(savings.toFixed(2)),
        totalContributions: mongoose.Types.Decimal128.fromString((shareCapital + savings).toFixed(2)),
        activeLoanBalance: mongoose.Types.Decimal128.fromString(activeBalance.toFixed(2)),
        outstandingLoanBalance: mongoose.Types.Decimal128.fromString(activeBalance.toFixed(2)),
        totalRepayments: mongoose.Types.Decimal128.fromString((index === 10 ? 20000 : activeBalance > 0 ? 2500 : 0).toFixed(2)),
        accountStatus: 'Active',
      },
      { upsert: true, new: true, setDefaultsOnInsert: true },
    );

    const contributionReference = `SEED-SC-${memberId}`;
    const existingContribution = await Transaction.findOne({ referenceNumber: contributionReference });
    if (!existingContribution) {
      await Transaction.create({
        transactionId: `TXN-SEED-SC-${memberId}`,
        referenceNumber: contributionReference,
        userId: user._id,
        memberId,
        transactionType: 'Share Capital Contribution',
        category: 'Capital',
        amount: mongoose.Types.Decimal128.fromString(shareCapital.toFixed(2)),
        paymentMethod: 'Cash',
        description: 'Repeatable development seed contribution',
        createdBy: loanOfficer._id,
        createdByRole: 'loanOfficer',
        postedBy: loanOfficer._id,
        status: 'Posted',
        postedAt: new Date(),
      });
    }

    if (index >= 3 && index <= 4) {
      await Appointment.findOneAndUpdate(
        { appointmentId: `APT-SEED-${memberId}` },
        {
          appointmentId: `APT-SEED-${memberId}`,
          userId: user._id,
          memberId,
          loanOfficerId: loanOfficer._id,
          appointmentDate: new Date(Date.now() + (index === 3 ? 1 : 3) * 86400000),
          startTime: index === 3 ? '09:00' : '10:30',
          endTime: index === 3 ? '09:30' : '11:00',
          appointmentType: 'Loan Consultation',
          eligibilityResult: { eligible, amount: eligible ? shareCapital * 3 : 0, requirements: eligible ? [] : ['Incomplete profile or insufficient standing'] },
          eligibilitySnapshot: {
            shareCapital,
            savings,
            activeLoanBalance: activeBalance,
            membershipStatus,
            profileCompletionStatus: profileStatus,
          },
          requestedLoanAmount: mongoose.Types.Decimal128.fromString((eligible ? 30000 : 0).toFixed(2)),
          status: index === 3 ? 'Pending' : 'Confirmed',
        },
        { upsert: true, new: true, setDefaultsOnInsert: true },
      );
    }

    if (index >= 5 && index <= 7) {
      await Loan.findOneAndUpdate(
        { loanId: `LOAN-SEED-${memberId}` },
        {
          loanId: `LOAN-SEED-${memberId}`,
          userId: user._id,
          memberId,
          loanProductId: shortTerm._id,
          requestedAmount: mongoose.Types.Decimal128.fromString((activeBalance * 2).toFixed(2)),
          approvedAmount: mongoose.Types.Decimal128.fromString(activeBalance.toFixed(2)),
          releasedAmount: mongoose.Types.Decimal128.fromString(activeBalance.toFixed(2)),
          interestRate: mongoose.Types.Decimal128.fromString('0.015'),
          interestAmount: mongoose.Types.Decimal128.fromString((activeBalance * 0.06).toFixed(2)),
          penaltyAmount: mongoose.Types.Decimal128.fromString('0'),
          remainingBalance: mongoose.Types.Decimal128.fromString(activeBalance.toFixed(2)),
          loanTerm: 12,
          loanOfficerId: loanOfficer._id,
          applicationDate: new Date(),
          status: index === 7 ? 'For Release' : 'Active',
        },
        { upsert: true, new: true, setDefaultsOnInsert: true },
      );
    }

    await AuditLog.findOneAndUpdate(
      { auditId: `AUD-SEED-${memberId}` },
      {
        auditId: `AUD-SEED-${memberId}`,
        userId: loanOfficer._id,
        employeeName: 'Jordan Lee',
        role: 'loanOfficer',
        action: 'Seeded member financial record',
        module: 'Database Seed',
        affectedMemberId: memberId,
        relatedRecordId: account._id.toString(),
        previousValue: null,
        newValue: 'Development test record',
        reason: 'Repeatable development seed',
      },
      { upsert: true, new: true, setDefaultsOnInsert: true },
    );
  }

  await mongoose.disconnect();
  console.log('MAIS COOP database seed completed.');
}

seed().catch((error) => {
  console.error(error);
  process.exit(1);
});
