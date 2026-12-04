const mongoose = require('mongoose');

const accountingPeriodSchema = new mongoose.Schema({
  period: {
    type: String,
    required: true,
    unique: true,
    index: true,
    trim: true,
    match: /^\d{4}-\d{2}$/,
  },
  status: {
    type: String,
    enum: ['Open', 'Closed', 'Locked'],
    default: 'Open',
    index: true,
  },
  openedBy: { type: mongoose.Schema.Types.ObjectId, ref: 'User', default: null },
  closedBy: { type: mongoose.Schema.Types.ObjectId, ref: 'User', default: null },
  closedAt: { type: Date, default: null },
  lockedBy: { type: mongoose.Schema.Types.ObjectId, ref: 'User', default: null },
  lockedAt: { type: Date, default: null },
  remarks: { type: String, default: '', trim: true },
}, { timestamps: true });

module.exports = mongoose.model('AccountingPeriod', accountingPeriodSchema);
