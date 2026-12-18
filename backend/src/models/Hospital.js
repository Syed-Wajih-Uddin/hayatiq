import mongoose from 'mongoose';
const schema = new mongoose.Schema({
  name: { type: String, required: true }, city: String, address: String, phone: String,
  location: { type: { type: String, enum: ['Point'], default: 'Point' }, coordinates: { type: [Number], required: true } },
  hasEmergency: { type: Boolean, default: true },
  departments: [String],
  beds: { total: { type: Number, default: 0 }, available: { type: Number, default: 0 }, icuAvailable: { type: Number, default: 0 } },
  crowdLevel: { type: String, enum: ['low', 'medium', 'high'], default: 'medium' },
  isActive: { type: Boolean, default: true }, isDemo: { type: Boolean, default: false },
}, { timestamps: true });
schema.index({ location: '2dsphere' });
export const Hospital = mongoose.model('Hospital', schema);
