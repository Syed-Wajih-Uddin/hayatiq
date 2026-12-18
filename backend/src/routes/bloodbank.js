import { Router } from 'express';
import { z } from 'zod';
import { BloodRequest } from '../models/BloodRequest.js';
import { BloodBank } from '../models/BloodBank.js';
import { validate } from '../middleware/validate.js';
import { requireRole, requireApproved } from '../middleware/auth.js';
import { notify } from '../utils/notify.js';
import { bad, notFound } from '../utils/ApiError.js';
import { BLOOD_GROUPS } from '../config.js';
import { objectId } from '../utils/schemas.js';

const router = Router();
router.use(requireRole('bloodbank'));

router.get('/me', async (req, res) => res.json({ bank: await BloodBank.findById(req.user.bloodBank) }));

router.use(requireApproved);   // sets req.bank

router.put('/inventory', validate(z.object(Object.fromEntries(BLOOD_GROUPS.map((g) => [g, z.number().int().min(0).max(5000).optional()])))), async (req, res) => {
  for (const [g, n] of Object.entries(req.valid.body)) req.bank.inventory[g] = n;
  req.bank.inventoryUpdatedAt = new Date(); await req.bank.save();
  res.json({ bank: req.bank });
});

router.get('/requests', async (req, res) => {
  await BloodRequest.updateMany({ status: 'open', expiresAt: { $lt: new Date() } }, { status: 'expired' });
  const status = ['open', 'fulfilled', 'cancelled', 'expired'].includes(req.query.status) ? req.query.status : 'open';
  const items = await BloodRequest.find({ 'matchedBanks.bank': req.bank._id, status }).sort({ createdAt: -1 }).limit(50).select('-matchedBanks.compatibleStock');
  res.json({ items: items.map((r) => {
    const mine = r.responses.find((x) => x.kind === 'bank' && String(x.bank) === String(req.bank._id));
    const m = r.matchedBanks.find((x) => String(x.bank) === String(req.bank._id));
    return { id: r._id, bloodGroup: r.bloodGroup, units: r.units, urgency: r.urgency, hospitalName: r.hospitalName, notes: r.notes, status: r.status, createdAt: r.createdAt, expiresAt: r.expiresAt,
      distanceKm: m?.distanceKm, myResponse: mine ? { status: mine.status, unitsOffered: mine.unitsOffered, message: mine.message } : null,
      // the patient's contact number is revealed to the bank so they can coordinate
      patientName: r.patientName, contactPhone: r.contactPhone, location: { lat: r.location.coordinates[1], lng: r.location.coordinates[0] } };
  }) });
});

router.post('/requests/:id/respond', validate(z.object({ id: objectId }), 'params'), validate(z.object({
  status: z.enum(['available', 'partial', 'unavailable']), unitsOffered: z.number().int().min(0).max(100).optional(), message: z.string().trim().max(200).optional() })), async (req, res) => {
  const r = await BloodRequest.findOne({ _id: req.valid.params.id, status: 'open', 'matchedBanks.bank': req.bank._id });
  if (!r) throw notFound('Open request not found');
  const b = req.valid.body;
  if (b.status !== 'unavailable' && !b.unitsOffered) throw bad('Enter how many units you can provide');
  r.responses = r.responses.filter((x) => !(x.kind === 'bank' && String(x.bank) === String(req.bank._id)));
  r.responses.push({ kind: 'bank', bank: req.bank._id, bankName: req.bank.name, status: b.status, unitsOffered: b.unitsOffered, message: b.message, phone: req.bank.phone });
  await r.save();
  const text = b.status === 'unavailable' ? 'cannot supply right now' : `${b.status === 'available' ? 'has' : 'can partly supply'} ${b.unitsOffered} unit(s) of ${r.bloodGroup}`;
  notify(r.patient, { type: 'blood_response', title: `${req.bank.name} responded`, body: `${req.bank.name} ${text}. Call ${req.bank.phone || 'them'} now.`, data: { requestId: r._id } });
  res.json({ ok: true });
});

router.get('/stats', async (req, res) => {
  const [open, responded] = await Promise.all([
    BloodRequest.countDocuments({ 'matchedBanks.bank': req.bank._id, status: 'open' }),
    BloodRequest.countDocuments({ 'responses.bank': req.bank._id }),
  ]);
  const inv = req.bank.inventory.toObject();
  res.json({ openRequests: open, responded, totalUnits: Object.values(inv).reduce((a, b) => a + b, 0), lowStock: Object.entries(inv).filter(([, n]) => n <= 2).map(([g]) => g) });
});
export default router;
