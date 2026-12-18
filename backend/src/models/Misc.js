import mongoose from 'mongoose';

export const SosEvent = mongoose.model('SosEvent', new mongoose.Schema({
  patient: { type: mongoose.Schema.Types.ObjectId, ref: 'User', index: true },
  location: { type: { type: String, enum: ['Point'], default: 'Point' }, coordinates: [Number] },
  note: String, department: String, topHospital: String, contactsNotified: Number,
}, { timestamps: true }));

export const ChatLog = mongoose.model('ChatLog', new mongoose.Schema({
  patient: { type: mongoose.Schema.Types.ObjectId, ref: 'User', index: true },
  userMessage: String, reply: String, emergencyCategory: String, sources: [String],
}, { timestamps: true }));
