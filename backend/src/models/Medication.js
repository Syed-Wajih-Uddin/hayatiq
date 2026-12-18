import mongoose from 'mongoose';
const schema = new mongoose.Schema({
  patient: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true, index: true },
  name: { type: String, required: true }, dose: String, instructions: String,
  times: [{ type: String, match: /^\d{2}:\d{2}$/ }],      // "08:00", "20:00" (Pakistan time)
  startDate: { type: Date, default: Date.now }, endDate: Date, active: { type: Boolean, default: true },
  source: { type: String, enum: ['self', 'prescription'], default: 'self' },
  appointment: { type: mongoose.Schema.Types.ObjectId, ref: 'Appointment' },
  log: [{ date: String, time: String, takenAt: Date, _id: false }],
}, { timestamps: true });
export const Medication = mongoose.model('Medication', schema);
