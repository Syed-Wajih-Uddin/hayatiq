// npm run seed          -> admin account + DEMO hospitals, ambulances, blood banks, demo doctor and demo blood-bank login
// npm run seed -- --reset  -> delete previous DEMO data first
// All names/coordinates below are FICTIONAL demo data placed around each city centre.
// Add your real hospitals from the Admin dashboard (or edit CITIES) before any real use.
import mongoose from 'mongoose';
import bcrypt from 'bcryptjs';
import { config } from '../config.js';
import { User } from '../models/User.js';
import { Hospital } from '../models/Hospital.js';
import { Ambulance } from '../models/Ambulance.js';
import { BloodBank } from '../models/BloodBank.js';
import { point } from '../utils/geo.js';

const CITIES = [
  { city: 'Hyderabad', lat: 25.3960, lng: 68.3578 },
  { city: 'Karachi', lat: 24.8607, lng: 67.0011 },
  { city: 'Tando Adam', lat: 25.7586, lng: 68.6600 },
];
const DEPTS = ['Emergency', 'Cardiology', 'Dermatology', 'Pulmonology', 'Ophthalmology', 'Pediatrics', 'Medicine', 'Surgery', 'Gynecology', 'Orthopedics'];
const PRESETS = [
  { suffix: 'City Hospital', dLat: 0.012, dLng: 0.010, beds: [120, 15], crowd: 'low', depts: DEPTS },
  { suffix: 'General Hospital', dLat: -0.018, dLng: 0.015, beds: [200, 6], crowd: 'high', depts: DEPTS.slice(0, 8) },
  { suffix: 'Medical Centre', dLat: 0.025, dLng: -0.020, beds: [80, 22], crowd: 'medium', depts: ['Emergency', 'Medicine', 'Pediatrics', 'Cardiology', 'Dermatology'] },
  { suffix: 'Eye & Skin Clinic', dLat: -0.008, dLng: -0.025, beds: [20, 4], crowd: 'low', depts: ['Dermatology', 'Ophthalmology'], emergency: false },
];
const rnd = (a, b) => Math.floor(a + Math.random() * (b - a + 1));
const reset = process.argv.includes('--reset');

await mongoose.connect(config.mongoUri);
console.log('Connected to', mongoose.connection.name);

if (reset) {
  await Promise.all([Hospital.deleteMany({ isDemo: true }), Ambulance.deleteMany({ isDemo: true }), BloodBank.deleteMany({ isDemo: true }), User.deleteMany({ email: /@demo\.hayatiq$/ })]);
  console.log('Removed previous demo data');
}

// ---- admin
if (!(await User.exists({ email: config.admin.email.toLowerCase() }))) {
  await User.create({ email: config.admin.email, passwordHash: await bcrypt.hash(config.admin.password, 12), name: config.admin.name, role: 'admin', emailVerified: true, twoFactorEnabled: true });
  console.log(`Admin created: ${config.admin.email} / ${config.admin.password}   (change this password!)`);
} else console.log('Admin already exists');

// ---- demo network
if (!(await Hospital.exists({ isDemo: true }))) {
  const hospitals = [], ambulances = [], banks = [];
  for (const c of CITIES) {
    for (const p of PRESETS) {
      const [total, avail] = p.beds;
      hospitals.push({ name: `Demo ${c.city} ${p.suffix}`, city: c.city, address: `Demo address, ${c.city}`, phone: '0220000000', location: point(c.lat + p.dLat, c.lng + p.dLng),
        hasEmergency: p.emergency !== false, departments: p.depts, beds: { total, available: avail + rnd(0, 3), icuAvailable: rnd(0, 4) }, crowdLevel: p.crowd, isDemo: true });
    }
    ambulances.push(
      { name: `Demo Rescue Service (${c.city})`, provider: 'Rescue 1122 (demo entry)', phone: '1122', city: c.city, serviceAreas: [c.city], location: point(c.lat + 0.006, c.lng - 0.004), isDemo: true },
      { name: `Demo Edhi Ambulance (${c.city})`, provider: 'Edhi (demo entry)', phone: '115', city: c.city, serviceAreas: [c.city], location: point(c.lat - 0.010, c.lng + 0.012), isDemo: true },
      { name: `Demo Chhipa Ambulance (${c.city})`, provider: 'Chhipa (demo entry)', phone: '1020', city: c.city, serviceAreas: [c.city], location: point(c.lat + 0.015, c.lng + 0.018), isDemo: true });
    for (const [i, off] of [[1, [0.009, 0.006]], [2, [-0.014, -0.011]]]) {
      const inv = Object.fromEntries(['A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-'].map((g) => [g, rnd(0, g.endsWith('-') ? 4 : 14)]));
      banks.push({ name: `Demo Blood Bank ${i} (${c.city})`, city: c.city, address: `Demo address, ${c.city}`, phone: '0221111111', location: point(c.lat + off[0], c.lng + off[1]), inventory: inv, inventoryUpdatedAt: new Date(), status: 'approved', isDemo: true });
    }
  }
  await Hospital.insertMany(hospitals); await Ambulance.insertMany(ambulances);
  const createdBanks = await BloodBank.insertMany(banks);
  console.log(`Seeded ${hospitals.length} hospitals, ${ambulances.length} ambulances, ${banks.length} blood banks (demo)`);

  // ---- demo logins (2FA off for quick testing)
  const hash = await bcrypt.hash('Demo#12345', 12);
  await User.create([
    { email: 'doctor@demo.hayatiq', passwordHash: hash, name: 'Dr. Demo Dermatologist', role: 'doctor', emailVerified: true, twoFactorEnabled: false, status: 'active', phone: '03001234567',
      doctor: { specialty: 'Dermatology', licenseNo: 'DEMO-0001', qualification: 'MBBS, FCPS (demo)', experienceYears: 8, city: 'Hyderabad', clinicName: 'Demo Skin Clinic', fee: 1500, bio: 'Demo doctor account for testing.',
        availability: [1, 2, 3, 4, 5, 6].map((day) => ({ day, start: '10:00', end: '14:00', slotMinutes: 20 })), verification: { status: 'approved', reviewedAt: new Date() } } },
    { email: 'doctor2@demo.hayatiq', passwordHash: hash, name: 'Dr. Demo Physician', role: 'doctor', emailVerified: true, twoFactorEnabled: false, status: 'active',
      doctor: { specialty: 'General Medicine', licenseNo: 'DEMO-0002', qualification: 'MBBS (demo)', experienceYears: 5, city: 'Hyderabad', fee: 1000, availability: [1, 2, 3, 4, 5].map((day) => ({ day, start: '16:00', end: '20:00', slotMinutes: 15 })), verification: { status: 'approved', reviewedAt: new Date() } } },
    { email: 'bloodbank@demo.hayatiq', passwordHash: hash, name: 'Demo Blood Bank Staff', role: 'bloodbank', emailVerified: true, twoFactorEnabled: false, status: 'active', bloodBank: createdBanks.find((b) => b.city === 'Hyderabad')._id },
  ]);
  console.log('Demo logins (password Demo#12345): doctor@demo.hayatiq, doctor2@demo.hayatiq, bloodbank@demo.hayatiq');
} else console.log('Demo data already present (use -- --reset to recreate)');

await mongoose.disconnect();
