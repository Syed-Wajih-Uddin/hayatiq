import { Router } from 'express';
import { z } from 'zod';
import { BloodRequest } from '../models/BloodRequest.js';
import { BloodBank } from '../models/BloodBank.js';
import { User } from '../models/User.js';
import { validate } from '../middleware/validate.js';
import { requireRole } from '../middleware/auth.js';
import { notify, notifyMany } from '../utils/notify.js';
import { compatibleDonors, stockSummary } from '../utils/bloodCompat.js';
import { point } from '../utils/geo.js';
import { ApiError, bad, notFound, forbidden } from '../utils/ApiError.js';
import { bloodGroup, lat, lng, phone, objectId } from '../utils/schemas.js';

const router = Router();
const TTL_H = { emergency: 6, urgent: 24, planned: 72 };

async function expireOld() { await BloodRequest.updateMany({ status: 'open', expiresAt: { $lt: new Date() } }, { status: 'expired' }); }

/** Banks near the patient, ranked: exact stock first, then compatible stock, then distance. */
export async function matchBanks(lat_, lng_, group, units, maxKm = 100) {
  const rows = await BloodBank.aggregate([
    { $geoNear: { near: point(lat_, lng_), distanceField: 'distM', maxDistance: maxKm * 1000, spherical: true, query: { status: 'approved' } } }, { $limit: 40 },
  ]);
  return rows.map((b) => {
    const s = stockSummary(b.inventory, group, units);
    return { bank: b, distanceKm: Math.round((b.distM / 1000) * 10) / 10, exactStock: s.exact, compatibleStock: s.compatible, tier: s.exactReady ? 0 : s.compatibleReady ? 1 : 2 };
  }).sort((a, b) => a.tier - b.tier || a.distanceKm - b.distanceKm);
}

router.get('/banks', requireRole('patient'), validate(z.object({ lat, lng, group: bloodGroup.optional(), maxKm: z.coerce.number().min(1).max(500).default(100) }), 'query'), async (req, res) => {
  const q = req.valid.query;
  const m = await matchBanks(q.lat, q.lng, q.group || 'O+', 1, q.maxKm);
  res.json({ items: m.map((x) => ({ id: x.bank._id, name: x.bank.name, city: x.bank.city, address: x.bank.address, phone: x.bank.phone, distanceKm: x.distanceKm, inventory: x.bank.inventory, inventoryUpdatedAt: x.bank.inventoryUpdatedAt, hasRequestedGroup: q.group ? x.exactStock > 0 : undefined })) });
});

const createSchema = z.object({
  bloodGroup, units: z.number().int().min(1).max(20), urgency: z.enum(['emergency', 'urgent', 'planned']).default('urgent'),
  hospitalName: z.string().trim().max(120).optional(), notes: z.string().trim().max(300).optional(), contactPhone: phone, lat, lng,
});

router.post('/requests', requireRole('patient'), validate(createSchema), async (req, res) => {
  const b = req.valid.body;
  const matches = (await matchBanks(b.lat, b.lng, b.bloodGroup, b.units)).slice(0, 8);
  const request = await BloodRequest.create({
    patient: req.user._id, patientName: req.user.name, bloodGroup: b.bloodGroup, units: b.units, urgency: b.urgency, hospitalName: b.hospitalName, notes: b.notes,
    contactPhone: b.contactPhone, location: point(b.lat, b.lng), expiresAt: new Date(Date.now() + TTL_H[b.urgency] * 3600_000),
    matchedBanks: matches.map((m) => ({ bank: m.bank._id, distanceKm: m.distanceKm, exactStock: m.exactStock, compatibleStock: m.compatibleStock })),
  });

  // notify blood-bank staff
  const bankUsers = await User.find({ role: 'bloodbank', bloodBank: { $in: matches.map((m) => m.bank._id) }, status: 'active' }).select('_id');
  notifyMany(bankUsers.map((u) => u._id), { type: 'blood_request', title: `${b.urgency === 'emergency' ? 'Emergency: blood' : 'Blood'} needed, ${b.units} units of ${b.bloodGroup}`, body: `${b.hospitalName || 'A patient'}, ${b.urgency}`, data: { requestId: request._id } });

  // notify eligible nearby donors (opted in, available, 90+ days since last donation)
  const cutoff = new Date(Date.now() - 90 * 864e5);
  const donors = await User.find({
    role: 'patient', _id: { $ne: req.user._id }, status: 'active', 'patient.isDonor': true, 'patient.donorAvailable': true, 'patient.bloodGroup': { $in: compatibleDonors(b.bloodGroup) },
    $or: [{ 'patient.lastDonationDate': { $exists: false } }, { 'patient.lastDonationDate': null }, { 'patient.lastDonationDate': { $lt: cutoff } }],
    'patient.location': { $nearSphere: { $geometry: point(b.lat, b.lng), $maxDistance: 30_000 } },
  }).select('_id').limit(30);
  notifyMany(donors.map((d) => d._id), { type: 'blood_donor_call', title: `Someone nearby needs ${b.bloodGroup} blood`, body: 'Can you donate? Tap to respond.', data: { requestId: request._id } });
  request.donorsNotified = donors.length; await request.save();

  res.status(201).json({
    request, banks: matches.map((m) => ({ id: m.bank._id, name: m.bank.name, phone: m.bank.phone, address: m.bank.address, distanceKm: m.distanceKm, exactStock: m.exactStock, compatibleStock: m.compatibleStock, readyForRequest: m.tier === 0 })),
    donorsNotified: donors.length,
  });
});

router.get('/requests/mine', requireRole('patient'), async (req, res) => {
  await expireOld();
  res.json({ items: await BloodRequest.find({ patient: req.user._id }).sort({ createdAt: -1 }).limit(30).populate('matchedBanks.bank', 'name phone') });
});

router.get('/requests/:id', validate(z.object({ id: objectId }), 'params'), async (req, res) => {
  await expireOld();
  const r = await BloodRequest.findById(req.valid.params.id).populate('matchedBanks.bank', 'name phone address');
  if (!r) throw notFound();
  const u = req.user;
  const ok = u.role === 'admin' || String(r.patient) === String(u._id) || (u.role === 'bloodbank' && r.matchedBanks.some((m) => String(m.bank._id) === String(u.bloodBank)));
  if (!ok) throw forbidden(); res.json(r);
});

router.patch('/requests/:id/status', requireRole('patient'), validate(z.object({ id: objectId }), 'params'), validate(z.object({ status: z.enum(['fulfilled', 'cancelled']) })), async (req, res) => {
  const r = await BloodRequest.findOneAndUpdate({ _id: req.valid.params.id, patient: req.user._id, status: 'open' }, { status: req.valid.body.status }, { returnDocument: 'after' });
  if (!r) throw notFound('Open request not found'); res.json(r);
});

// A donor says "I can donate": the requester then sees the donor's name and phone.
router.post('/requests/:id/donor-respond', requireRole('patient'), validate(z.object({ id: objectId }), 'params'), validate(z.object({ phone: phone.optional(), message: z.string().trim().max(200).optional() })), async (req, res) => {
  const u = req.user;
  if (!u.patient?.isDonor) throw bad('Register as a donor in your profile first');
  const r = await BloodRequest.findOne({ _id: req.valid.params.id, status: 'open' });
  if (!r) throw notFound('Open request not found');
  if (String(r.patient) === String(u._id)) throw bad('You cannot respond to your own request');
  if (!compatibleDonors(r.bloodGroup).includes(u.patient.bloodGroup)) throw bad('Your blood group is not compatible with this request');
  if (r.responses.some((x) => x.donor && String(x.donor) === String(u._id))) throw new ApiError(409, 'You already responded');
  r.responses.push({ kind: 'donor', donor: u._id, donorName: u.name, status: 'can_donate', phone: req.valid.body.phone || u.phone, message: req.valid.body.message });
  await r.save();
  notify(r.patient, { type: 'blood_response', title: 'A donor can help', body: `${u.name} (${u.patient.bloodGroup}) offered to donate`, data: { requestId: r._id } });
  res.json({ ok: true });
});

export default router;
