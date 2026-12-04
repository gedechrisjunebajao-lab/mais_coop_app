const mongoose = require('mongoose');

const auditSchema = new mongoose.Schema({
  auditId: { type: String, required: true, unique: true, index: true },
  eventId: { type: String, default: undefined },
  userId: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true, index: true },
  employeeName: { type: String, required: true },
  role: { type: String, required: true },
  action: { type: String, required: true },
  module: { type: String, required: true },
  affectedMemberId: { type: String, default: '' },
  relatedRecordId: { type: String, default: '' },
  previousValue: { type: mongoose.Schema.Types.Mixed, default: null },
  newValue: { type: mongoose.Schema.Types.Mixed, default: null },
  reason: { type: String, default: '' },
  ipAddress: { type: String, default: '' },
}, { timestamps: true });

auditSchema.index({ role: 1, createdAt: -1 });
auditSchema.index({ relatedRecordId: 1, createdAt: -1 });
auditSchema.index(
  { eventId: 1 },
  {
    unique: true,
    partialFilterExpression: { eventId: { $type: 'string' } },
  },
);

module.exports = mongoose.model('AuditLog', auditSchema);
