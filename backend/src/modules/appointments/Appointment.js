const mongoose = require('mongoose');

const appointmentSchema = new mongoose.Schema({
  appointmentId: { type: String, required: true, unique: true, index: true },
  userId: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true, index: true },
  memberId: { type: String, required: true, index: true },
  loanOfficerId: { type: mongoose.Schema.Types.ObjectId, ref: 'User', default: null },
  appointmentDate: { type: Date, required: true, index: true },
  startTime: { type: String, required: true },
  endTime: { type: String, required: true },
  appointmentType: { type: String, default: 'Loan Consultation' },
  eligibilityResult: { type: mongoose.Schema.Types.Mixed, required: true },
  eligibilitySnapshot: { type: mongoose.Schema.Types.Mixed, required: true },
  requestedLoanAmount: { type: mongoose.Schema.Types.Decimal128, default: mongoose.Types.Decimal128.fromString('0') },
  notes: { type: String, default: '' },
  status: { type: String, enum: ['Pending', 'Confirmed', 'Under Evaluation', 'Completed', 'Cancelled', 'Rescheduled'], default: 'Pending' },
}, { timestamps: true });

module.exports = mongoose.model('Appointment', appointmentSchema);
