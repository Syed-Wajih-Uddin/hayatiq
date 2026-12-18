import mongoose from 'mongoose';
import { ROLES, BLOOD_GROUPS } from '../config.js';

const pointSchema = new mongoose.Schema({ type: { type: String, enum: ['Point'], default: 'Point' }, coordinates: { type: [Number] } }, { _id: false });

const patientProfile = new mongoose.Schema({
  dob: Date, gender: { type: String, enum: ['male', 'female', 'other'] },
  bloodGroup: { type: String, enum: BLOOD_GROUPS },
  allergies: [String], conditions: [String],
  emergencyContacts: [{ name: String, relation: String, phone: String, email: String }],
  address: String, city: String,
  isDonor: { type: Boolean, default: false }, donorAvailable: { type: Boolean, default: false }, lastDonationDate: Date,
  location: pointSchema,   // last known location (used for donor matching)
}, { _id: false });

const doctorProfile = new mongoose.Schema({
  specialty: String, licenseNo: String, qualification: String, experienceYears: Number, bio: String,
  city: String, clinicName: String, fee: Number,
  availability: [{ day: { type: Number, min: 0, max: 6 }, start: String, end: String, slotMinutes: { type: Number, default: 20 }, _id: false }],
  ratingAvg: { type: Number, default: 0 }, ratingCount: { type: Number, default: 0 },
  verification: { status: { type: String, enum: ['pending', 'approved', 'rejected'], default: 'pending' }, notes: String, reviewedAt: Date },
}, { _id: false });

const schema = new mongoose.Schema({
  email: { type: String, required: true, unique: true, lowercase: true, trim: true },
  passwordHash: { type: String, required: true, select: false },
  role: { type: String, enum: ROLES, required: true, index: true },
  name: { type: String, required: true, trim: true },
  phone: String,
  emailVerified: { type: Boolean, default: false },
  twoFactorEnabled: { type: Boolean, default: true },
  status: { type: String, enum: ['active', 'pending', 'suspended', 'rejected'], default: 'active', index: true },
  otp: { type: { purpose: String, hash: String, expiresAt: Date, attempts: { type: Number, default: 0 } }, select: false },
  refreshTokens: { type: [{ hash: String, expiresAt: Date, device: String, _id: false }], select: false },
  fcmTokens: { type: [String], default: [] },
  failedLogins: { type: Number, default: 0 }, lockUntil: Date, lastLogin: Date,
  patient: patientProfile, doctor: doctorProfile,
  bloodBank: { type: mongoose.Schema.Types.ObjectId, ref: 'BloodBank' },
}, { timestamps: true });

schema.index({ 'patient.location': '2dsphere' }, { sparse: true });
schema.index({ role: 1, 'doctor.specialty': 1, 'doctor.verification.status': 1 });

schema.methods.toSafe = function () {
  const o = this.toObject();
  delete o.passwordHash; delete o.otp; delete o.refreshTokens; delete o.__v;
  return o;
};

export const User = mongoose.model('User', schema);
