import mongoose from 'mongoose';
import { BLOOD_GROUPS } from '../config.js';
const inv = Object.fromEntries(BLOOD_GROUPS.map((g) => [g, { type: Number, default: 0, min: 0 }]));
const schema = new mongoose.Schema({
  name: { type: String, required: true }, city: String, address: String, phone: String, email: String, licenseNo: String,
  location: { type: { type: String, enum: ['Point'], default: 'Point' }, coordinates: { type: [Number], required: true } },
  inventory: { type: new mongoose.Schema(inv, { _id: false }), default: () => ({}) },
  inventoryUpdatedAt: Date,
  status: { type: String, enum: ['pending', 'approved', 'rejected', 'suspended'], default: 'pending', index: true },
  isDemo: { type: Boolean, default: false },
}, { timestamps: true });
schema.index({ location: '2dsphere' });
export const BloodBank = mongoose.model('BloodBank', schema);
