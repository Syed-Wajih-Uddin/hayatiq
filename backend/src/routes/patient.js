import { Router } from 'express';
import { z } from 'zod';
import { User } from '../models/User.js';
import { Prediction } from '../models/Prediction.js';
import { Report } from '../models/Report.js';
import { Appointment } from '../models/Appointment.js';
import { BloodRequest } from '../models/BloodRequest.js';
import { Medication } from '../models/Medication.js';
import { validate } from '../middleware/validate.js';
import { notFound } from '../utils/ApiError.js';
import { point } from '../utils/geo.js';
import { phone, email, bloodGroup, lat, lng, hhmm, objectId } from '../utils/schemas.js';

const router = Router();

const profileSchema = z.object({
  name: z.string().trim().min(2).max(80).optional(), phone: phone.optional(),
  dob: z.coerce.date().optional(), gender: z.enum(['male', 'female', 'other']).optional(), bloodGroup: bloodGroup.optional(),
  allergies: z.array(z.string().trim().max(60)).max(30).optional(), conditions: z.array(z.string().trim().max(60)).max(30).optional(),
  emergencyContacts: z.array(z.object({ name: z.string().trim().min(1).max(60), relation: z.string().trim().max(30).optional(), phone: phone, email: email.optional() })).max(5).optional(),
  address: z.string().trim().max(200).optional(), city: z.string().trim().max(60).optional(),
  isDonor: z.boolean().optional(), donorAvailable: z.boolean().optional(), lastDonationDate: z.coerce.date().optional(),
  location: z.object({ lat, lng }).optional(),
});

router.get('/profile', (req, res) => res.json({ user: req.user.toSafe() }));

router.put('/profile', validate(profileSchema), async (req, res) => {
  const { name, phone: ph, location, ...rest } = req.valid.body;
  if (name) req.user.name = name;
  if (ph) req.user.phone = ph;
  req.user.patient = req.user.patient || {};
  for (const [k, v] of Object.entries(rest)) req.user.patient[k] = v;
  if (location) req.user.patient.location = point(location.lat, location.lng);
  if (rest.isDonor === false) req.user.patient.donorAvailable = false;
  await req.user.save();
  res.json({ user: req.user.toSafe() });
});

// Unified health timeline across AI results, reports, appointments and blood requests
router.get('/timeline', async (req, res) => {
  const id = req.user._id, limit = Math.min(Number(req.query.limit) || 50, 200);
  const [preds, reps, apps, bloods] = await Promise.all([
    Prediction.find({ patient: id }).sort({ createdAt: -1 }).limit(limit).select('task labelName riskLevel confidence createdAt'),
    Report.find({ patient: id }).sort({ createdAt: -1 }).limit(limit).select('title summary createdAt'),
    Appointment.find({ patient: id, status: { $in: ['accepted', 'completed'] } }).sort({ startAt: -1 }).limit(limit).populate('doctor', 'name doctor.specialty'),
    BloodRequest.find({ patient: id }).sort({ createdAt: -1 }).limit(limit).select('bloodGroup units status createdAt'),
  ]);
  const items = [
    ...preds.map((p) => ({ type: 'ai_screening', id: p._id, date: p.createdAt, title: `${p.task} screening: ${p.labelName || ''}`.trim(), risk: p.riskLevel, confidence: p.confidence })),
    ...reps.map((r) => ({ type: 'report', id: r._id, date: r.createdAt, title: r.title || 'Medical report', subtitle: `${r.summary?.abnormal ?? 0} abnormal of ${r.summary?.tests_found ?? r.summary?.tests_found ?? r.findings?.length ?? 0} values` })),
    ...apps.map((a) => ({ type: 'appointment', id: a._id, date: a.startAt, title: `${a.status === 'completed' ? 'Consultation' : 'Appointment'} with Dr. ${a.doctor?.name || ''}`, subtitle: a.doctor?.doctor?.specialty, status: a.status })),
    ...bloods.map((b) => ({ type: 'blood_request', id: b._id, date: b.createdAt, title: `Blood request: ${b.units} unit(s) ${b.bloodGroup}`, status: b.status })),
  ].sort((a, b) => new Date(b.date) - new Date(a.date)).slice(0, limit);
  res.json({ items });
});

// ---------------------------------------------------------------- medications
const medSchema = z.object({
  name: z.string().trim().min(1).max(80), dose: z.string().trim().max(60).optional(), instructions: z.string().trim().max(200).optional(),
  times: z.array(hhmm).min(1).max(6), startDate: z.coerce.date().optional(), endDate: z.coerce.date().optional(), active: z.boolean().optional(),
});
router.get('/medications', async (req, res) => {
  const q = { patient: req.user._id }; if (req.query.active === 'true') q.active = true;
  res.json({ items: await Medication.find(q).sort({ createdAt: -1 }) });
});
router.post('/medications', validate(medSchema), async (req, res) => res.status(201).json(await Medication.create({ ...req.valid.body, patient: req.user._id })));
router.put('/medications/:id', validate(z.object({ id: objectId }), 'params'), validate(medSchema.partial()), async (req, res) => {
  const m = await Medication.findOneAndUpdate({ _id: req.valid.params.id, patient: req.user._id }, req.valid.body, { returnDocument: 'after' });
  if (!m) throw notFound(); res.json(m);
});
router.delete('/medications/:id', validate(z.object({ id: objectId }), 'params'), async (req, res) => {
  const m = await Medication.findOneAndDelete({ _id: req.valid.params.id, patient: req.user._id });
  if (!m) throw notFound(); res.json({ ok: true });
});
router.post('/medications/:id/taken', validate(z.object({ id: objectId }), 'params'), validate(z.object({ time: hhmm, date: z.string().regex(/^\d{4}-\d{2}-\d{2}$/).optional() })), async (req, res) => {
  const date = req.valid.body.date || new Date(Date.now() + 5 * 3600_000).toISOString().slice(0, 10);
  const m = await Medication.findOne({ _id: req.valid.params.id, patient: req.user._id });
  if (!m) throw notFound();
  if (!m.log.some((l) => l.date === date && l.time === req.valid.body.time)) m.log.push({ date, time: req.valid.body.time, takenAt: new Date() });
  await m.save(); res.json(m);
});

export default router;
