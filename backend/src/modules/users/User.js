const mongoose = require('mongoose');

const userSchema = new mongoose.Schema({
  userId: { type: String, required: true, unique: true, index: true },
  memberId: { type: String, unique: true, sparse: true, index: true },
  firstName: { type: String, required: true, trim: true },
  middleName: { type: String, trim: true, default: '' },
  lastName: { type: String, required: true, trim: true },
  email: { type: String, required: true, unique: true, lowercase: true, trim: true },
  phoneNumber: { type: String, trim: true, default: '' },
  passwordHash: { type: String, required: true, select: false },
  role: {
    type: String,
    required: true,
    // Requirement: System Requirement - Mais Coop.docx - IT Admin role integration
    enum: ['member', 'loanOfficer', 'accountingOfficer', 'bookkeepingOfficer', 'cashier', 'headAdmin', 'itAdmin'],
  },
  profilePhoto: { type: String, default: '' },
  address: { type: String, default: '' },
  dateOfBirth: { type: Date, default: null },
  gender: { type: String, default: '' },
  membershipDate: { type: Date, default: null },
  membershipStatus: { type: String, enum: ['Active', 'Inactive', 'Suspended'], default: 'Inactive' },
  employmentInformation: { type: mongoose.Schema.Types.Mixed, default: {} },
  profileCompletionStatus: { type: String, enum: ['Incomplete', 'Complete'], default: 'Incomplete' },
  accountStatus: { type: String, enum: ['Active', 'Inactive', 'Suspended'], default: 'Active' },
  lastLoginAt: { type: Date, default: null },
}, { timestamps: true });

module.exports = mongoose.model('User', userSchema);
