import mongoose from 'mongoose';
const schema = new mongoose.Schema({
  patient: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true, index: true },
  file: String, title: String,
  findings: [mongoose.Schema.Types.Mixed], summary: mongoose.Schema.Types.Mixed, warnings: [String],
  explanation: String,
}, { timestamps: true });
export const Report = mongoose.model('Report', schema);
