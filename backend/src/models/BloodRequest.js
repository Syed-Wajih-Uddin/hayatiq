import mongoose from 'mongoose';
import { BLOOD_GROUPS } from '../config.js';
const schema = new mongoose.Schema({
  patient: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true, index: true },
  patientName: String,
  bloodGroup: { type: String, enum: BLOOD_GROUPS, required: true },
  units: { type: Number, min: 1, max: 20, required: true },
  urgency: { type: String, enum: ['emergency', 'urgent', 'planned'], default: 'urgent' },
  hospitalName: String, notes: String, contactPhone: { type: String, required: true },
  location: { type: { type: String, enum: ['Point'], default: 'Point' }, coordinates: { type: [Number], required: true } },
  matchedBanks: [{ bank: { type: mongoose.Schema.Types.ObjectId, ref: 'BloodBank' }, distanceKm: Number, exactStock: Number, compatibleStock: Number, _id: false }],
  donorsNotified: { type: Number, default: 0 },
  responses: [{
    kind: { type: String, enum: ['bank', 'donor'] },
    bank: { type: mongoose.Schema.Types.ObjectId, ref: 'BloodBank' }, bankName: String,
    donor: { type: mongoose.Schema.Types.ObjectId, ref: 'User' }, donorName: String,
    status: { type: String, enum: ['available', 'partial', 'unavailable', 'can_donate'] },
    unitsOffered: Number, message: String, phone: String, at: { type: Date, default: Date.now },
  }],
  status: { type: String, enum: ['open', 'fulfilled', 'cancelled', 'expired'], default: 'open', index: true },
  expiresAt: Date,
}, { timestamps: true });
schema.index({ 'matchedBanks.bank': 1, status: 1 });
export const BloodRequest = mongoose.model('BloodRequest', schema);
