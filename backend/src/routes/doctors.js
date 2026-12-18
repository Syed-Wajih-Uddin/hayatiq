import { Router } from 'express';
import { z } from 'zod';
import { User } from '../models/User.js';
import { Appointment } from '../models/Appointment.js';
import { Prediction } from '../models/Prediction.js';
import { Report } from '../models/Report.js';
import { Medication } from '../models/Medication.js';
import { validate } from '../middleware/validate.js';
import { requireRole, requireApproved } from '../middleware/auth.js';
import { aiStream } from '../utils/ai.js';
import { slotsForDate } from '../utils/slots.js';
import { notFound, forbidden } from '../utils/ApiError.js';
import { objectId, hhmm } from '../utils/schemas.js';

export const publicRouter = Router();   // any signed-in user: browse doctors
export const doctorRouter = Router();   // doctor dashboard

const PUBLIC_FIELDS = 'name doctor.specialty doctor.qualification doctor.experienceYears doctor.bio doctor.city doctor.clinicName doctor.fee doctor.ratingAvg doctor.ratingCount doctor.availability';
const card = (d) => ({ id: d._id, name: d.name, ...d.doctor?.toObject?.() ?? d.doctor, verification: undefined });
const esc = (s) => s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');

publicRouter.get('/', async (req, res) => {
  const { specialty, city, q } = req.query;
  const filter = { role: 'doctor', 'doctor.verification.status': 'approved', status: 'active' };
  if (specialty) filter['doctor.specialty'] = new RegExp(`^${esc(String(specialty))}$`, 'i');
  if (city) filter['doctor.city'] = new RegExp(esc(String(city)), 'i');
  if (q) filter.name = new RegExp(esc(String(q)), 'i');
  const page = Math.max(Number(req.query.page) || 1, 1), limit = Math.min(Number(req.query.limit) || 20, 50);
  const docs = await User.find(filter).select(PUBLIC_FIELDS).sort({ 'doctor.ratingAvg': -1 }).skip((page - 1) * limit).limit(limit);
  res.json({ items: docs.map(card) });
});
publicRouter.get('/specialties', async (req, res) => {
  const s = await User.distinct('doctor.specialty', { role: 'doctor', 'doctor.verification.status': 'approved' });
  res.json({ items: s.filter(Boolean).sort() });
});
publicRouter.get('/:id', validate(z.object({ id: objectId }), 'params'), async (req, res) => {
  const d = await User.findOne({ _id: req.valid.params.id, role: 'doctor', 'doctor.verification.status': 'approved' }).select(PUBLIC_FIELDS);
  if (!d) throw notFound('Doctor not found'); res.json(card(d));
});
publicRouter.get('/:id/slots', validate(z.object({ id: objectId }), 'params'), validate(z.object({ date: z.string().regex(/^\d{4}-\d{2}-\d{2}$/) }), 'query'), async (req, res) => {
  const d = await User.findOne({ _id: req.valid.params.id, role: 'doctor', 'doctor.verification.status': 'approved' }).select('doctor.availability');
  if (!d) throw notFound('Doctor not found');
  const all = slotsForDate(d.doctor.availability, req.valid.query.date);
  const taken = new Set((await Appointment.find({ doctor: d._id, startAt: { $in: all }, status: { $in: ['pending', 'accepted'] } }).select('startAt')).map((a) => a.startAt.getTime()));
  const now = Date.now();
  res.json({ date: req.valid.query.date, slots: all.filter((s) => s.getTime() > now).map((s) => ({ startAt: s.toISOString(), available: !taken.has(s.getTime()) })) });
});

// ---------------------------------------------------------------- doctor dashboard
doctorRouter.use(requireRole('doctor'));

const profileSchema = z.object({
  specialty: z.string().trim().min(2).max(60).optional(), qualification: z.string().trim().max(120).optional(), experienceYears: z.coerce.number().min(0).max(70).optional(),
  bio: z.string().trim().max(600).optional(), city: z.string().trim().max(60).optional(), clinicName: z.string().trim().max(100).optional(), fee: z.coerce.number().min(0).max(100000).optional(),
  availability: z.array(z.object({ day: z.number().int().min(0).max(6), start: hhmm, end: hhmm, slotMinutes: z.number().int().min(10).max(60).default(20) })
    .refine((a) => a.start < a.end, 'start must be before end')).max(21).optional(),
});
doctorRouter.get('/profile', (req, res) => res.json({ user: req.user.toSafe() }));
doctorRouter.put('/profile', validate(profileSchema), async (req, res) => {
  for (const [k, v] of Object.entries(req.valid.body)) req.user.doctor[k] = v;
  await req.user.save(); res.json({ user: req.user.toSafe() });
});

doctorRouter.use(requireApproved);

async function assertPatientAccess(doctorId, patientId) {
  const ok = await Appointment.exists({ doctor: doctorId, patient: patientId, status: { $in: ['accepted', 'completed'] } });
  if (!ok) throw forbidden('You can only view patients with an accepted appointment');
}

doctorRouter.get('/stats', async (req, res) => {
  const start = new Date(); start.setHours(0, 0, 0, 0); const end = new Date(start.getTime() + 864e5);
  const [pending, today, patients] = await Promise.all([
    Appointment.countDocuments({ doctor: req.user._id, status: 'pending' }),
    Appointment.countDocuments({ doctor: req.user._id, status: 'accepted', startAt: { $gte: start, $lt: end } }),
    Appointment.distinct('patient', { doctor: req.user._id, status: { $in: ['accepted', 'completed'] } }),
  ]);
  res.json({ pendingRequests: pending, todayAppointments: today, totalPatients: patients.length });
});

doctorRouter.get('/patients', async (req, res) => {
  const rows = await Appointment.aggregate([
    { $match: { doctor: req.user._id, status: { $in: ['accepted', 'completed'] } } },
    { $group: { _id: '$patient', lastVisit: { $max: '$startAt' }, visits: { $sum: 1 } } },
    { $sort: { lastVisit: -1 } }, { $limit: 200 },
    { $lookup: { from: 'users', localField: '_id', foreignField: '_id', as: 'u' } }, { $unwind: '$u' },
    { $project: { _id: 0, id: '$_id', name: '$u.name', gender: '$u.patient.gender', dob: '$u.patient.dob', bloodGroup: '$u.patient.bloodGroup', lastVisit: 1, visits: 1 } },
  ]);
  res.json({ items: rows });
});

async function patientRecord(doctorId, patientId) {
  await assertPatientAccess(doctorId, patientId);
  const p = await User.findOne({ _id: patientId, role: 'patient' }).select('name phone patient.dob patient.gender patient.bloodGroup patient.allergies patient.conditions');
  if (!p) throw notFound('Patient not found');
  const [predictions, reports, meds, visits] = await Promise.all([
    Prediction.find({ patient: patientId }).sort({ createdAt: -1 }).limit(20),
    Report.find({ patient: patientId }).sort({ createdAt: -1 }).limit(10),
    Medication.find({ patient: patientId, active: true }),
    Appointment.find({ patient: patientId, doctor: doctorId }).sort({ startAt: -1 }).limit(20),
  ]);
  return { patient: p, predictions, reports, medications: meds, visits };
}

doctorRouter.get('/patients/:id/record', validate(z.object({ id: objectId }), 'params'), async (req, res) => {
  const r = await patientRecord(req.user._id, req.valid.params.id);
  const withUrls = r.predictions.map((p) => ({ ...p.toObject(), imageUrl: p.imageFile && `/api/files/images/${p.imageFile}`, heatmapUrl: p.heatmapFile && `/api/files/heatmaps/${p.heatmapFile}` }));
  res.json({ ...r, predictions: withUrls });
});

doctorRouter.post('/patients/:id/summary', validate(z.object({ id: objectId }), 'params'), async (req, res) => {
  const r = await patientRecord(req.user._id, req.valid.params.id);
  const age = r.patient.patient?.dob ? Math.floor((Date.now() - r.patient.patient.dob) / 31557600000) : undefined;
  const data = {
    patient: { age, gender: r.patient.patient?.gender, bloodGroup: r.patient.patient?.bloodGroup, allergies: r.patient.patient?.allergies, conditions: r.patient.patient?.conditions },
    recentAiScreenings: r.predictions.slice(0, 6).map((p) => ({ date: p.createdAt.toISOString().slice(0, 10), task: p.task, result: p.labelName, risk: p.riskLevel })),
    recentReports: r.reports.slice(0, 3).map((x) => ({ date: x.createdAt.toISOString().slice(0, 10), abnormalFindings: (x.findings || []).filter((f) => f.status !== 'normal').map((f) => `${f.test} ${f.value} ${f.unit} (${f.status})`) })),
    currentMedications: r.medications.map((m) => `${m.name} ${m.dose || ''}`.trim()),
    previousVisits: r.visits.slice(0, 5).map((v) => ({ date: v.startAt.toISOString().slice(0, 10), reason: v.reason, note: v.doctorNote })),
    recentIssueReportedByPatient: String(req.body?.recentIssue || '').slice(0, 300) || undefined,
  };
  await aiStream(res, '/doctor/summary', data);
});

export default publicRouter;
