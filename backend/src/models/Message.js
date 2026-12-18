import mongoose from 'mongoose';

const schema = new mongoose.Schema({
  appointment: { type: mongoose.Schema.Types.ObjectId, ref: 'Appointment', required: true },
  sender: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true },
  senderRole: { type: String, enum: ['patient', 'doctor'], required: true },
  text: { type: String, required: true, maxlength: 2000 },
  readAt: Date,
}, { timestamps: true });
schema.index({ appointment: 1, createdAt: 1 });

export const Message = mongoose.model('Message', schema);
