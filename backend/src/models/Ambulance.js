import mongoose from 'mongoose';
const schema = new mongoose.Schema({
  name: { type: String, required: true }, provider: String, phone: { type: String, required: true }, city: String,
  serviceAreas: [String], is24x7: { type: Boolean, default: true }, isActive: { type: Boolean, default: true }, isDemo: { type: Boolean, default: false },
  location: { type: { type: String, enum: ['Point'], default: 'Point' }, coordinates: { type: [Number], required: true } },
}, { timestamps: true });
schema.index({ location: '2dsphere' });
export const Ambulance = mongoose.model('Ambulance', schema);
