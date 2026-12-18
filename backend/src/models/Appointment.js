import mongoose from 'mongoose';
const schema = new mongoose.Schema({
  patient: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true, index: true },
  doctor: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true, index: true },
  startAt: { type: Date, required: true }, durationMin: { type: Number, default: 20 },
  mode: { type: String, enum: ['in_person', 'video', 'chat'], default: 'in_person' },
  reason: String,
  status: { type: String, enum: ['pending', 'accepted', 'rejected', 'cancelled', 'completed'], default: 'pending', index: true },
  doctorNote: String, rejectReason: String,
  prescription: [{ medicine: String, dose: String, frequency: String, timesPerDay: { type: Number, min: 1, max: 4 }, days: Number, instructions: String, _id: false }],
  rating: { type: Number, min: 1, max: 5 },
  videoRoom: String,          // unguessable room name, created when a video visit is accepted
}, { timestamps: true });
// one active booking per doctor per slot
schema.index({ doctor: 1, startAt: 1 }, { unique: true, partialFilterExpression: { status: { $in: ['pending', 'accepted'] } } });
export const Appointment = mongoose.model('Appointment', schema);
