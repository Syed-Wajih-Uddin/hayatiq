import mongoose from 'mongoose';
const schema = new mongoose.Schema({
  patient: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true, index: true },
  task: { type: String, enum: ['skin', 'chest', 'eye', 'diabetes', 'heart'], required: true, index: true },
  imageFile: String, heatmapFile: String,
  label: String, labelName: String, confidence: Number, riskLevel: String, keyMetric: mongoose.Schema.Types.Mixed,
  recommendation: String, warnings: [String], probabilities: mongoose.Schema.Types.Mixed, modelInfo: mongoose.Schema.Types.Mixed,
}, { timestamps: true });
export const Prediction = mongoose.model('Prediction', schema);
