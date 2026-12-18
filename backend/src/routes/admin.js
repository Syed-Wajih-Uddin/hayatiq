import { Router } from 'express';
import { z } from 'zod';
import { User } from '../models/User.js';
import { Hospital } from '../models/Hospital.js';
import { Ambulance } from '../models/Ambulance.js';
import { BloodBank } from '../models/BloodBank.js';
import { BloodRequest } from '../models/BloodRequest.js';
import { Appointment } from '../models/Appointment.js';
import { Prediction } from '../models/Prediction.js';
import { Report } from '../models/Report.js';
import { SosEvent, ChatLog } from '../models/Misc.js';
import { validate } from '../middleware/validate.js';
import { requireRole } from '../middleware/auth.js';
import { notify } from '../utils/notify.js';
import { point } from '../utils/geo.js';
import { bad, notFound, forbidden } from '../utils/ApiError.js';
import { objectId, lat, lng, phone } from '../utils/schemas.js';

const router = Router();
router.use(requireRole('admin'));
const id = validate(z.object({ id: objectId }), 'params');
const esc = (s) => s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
const page = (req) => { const limit = Math.min(Number(req.query.limit) || 25, 100); return { limit, skip: (Math.max(Number(req.query.page) || 1, 1) - 1) * limit }; };

// ---------------------------------------------------------------- users
router.get('/users', async (req, res) => {
  const f = {}; const { role, status, q } = req.query;
  if (['patient', 'doctor', 'admin', 'bloodbank'].includes(role)) f.role = role;
  if (['active', 'pending', 'suspended', 'rejected'].includes(status)) f.status = status;
  if (q) f.$or = [{ name: new RegExp(esc(String(q)), 'i') }, { email: new RegExp(esc(String(q)), 'i') }];
  const { limit, skip } = page(req);
  const [items, total] = await Promise.all([User.find(f).sort({ createdAt: -1 }).skip(skip).limit(limit).select('name email role status emailVerified createdAt lastLogin phone doctor.specialty doctor.verification'), User.countDocuments(f)]);
  res.json({ total, items });
});
router.patch('/users/:id/status', id, validate(z.object({ status: z.enum(['active', 'suspended']) })), async (req, res) => {
  const u = await User.findById(req.valid.params.id); if (!u) throw notFound();
  if (u.role === 'admin') throw forbidden('Admin accounts cannot be changed here');
  u.status = req.valid.body.status; if (u.status === 'suspended') u.refreshTokens = []; await u.save();
  res.json({ id: u._id, status: u.status });
});

// ---------------------------------------------------------------- doctor verification
router.get('/doctors', async (req, res) => {
  const st = ['pending', 'approved', 'rejected'].includes(req.query.status) ? req.query.status : 'pending';
  res.json({ items: await User.find({ role: 'doctor', 'doctor.verification.status': st }).sort({ createdAt: -1 }).limit(100).select('name email phone createdAt doctor') });
});
router.post('/doctors/:id/verify', id, validate(z.object({ decision: z.enum(['approved', 'rejected']), notes: z.string().trim().max(300).optional() })), async (req, res) => {
  const d = await User.findOne({ _id: req.valid.params.id, role: 'doctor' }); if (!d) throw notFound();
  d.doctor.verification = { status: req.valid.body.decision, notes: req.valid.body.notes, reviewedAt: new Date() };
  d.status = req.valid.body.decision === 'approved' ? 'active' : 'rejected'; await d.save();
  notify(d._id, { type: 'verification', title: req.valid.body.decision === 'approved' ? 'Your account is verified' : 'Verification declined', body: req.valid.body.decision === 'approved' ? 'You can now receive appointments.' : (req.valid.body.notes || 'Please contact support.') });
  res.json({ ok: true });
});

// ---------------------------------------------------------------- blood banks
const bankSchema = z.object({ name: z.string().trim().min(2).max(100), city: z.string().trim().max(60).optional(), address: z.string().trim().max(200).optional(), phone: phone.optional(), email: z.string().email().optional(), lat, lng, status: z.enum(['pending', 'approved', 'rejected', 'suspended']).optional() });
router.get('/bloodbanks', async (req, res) => {
  const f = req.query.status ? { status: String(req.query.status) } : {};
  res.json({ items: await BloodBank.find(f).sort({ createdAt: -1 }).limit(200) });
});
router.post('/bloodbanks', validate(bankSchema), async (req, res) => {
  const { lat: la, lng: lo, ...rest } = req.valid.body; res.status(201).json(await BloodBank.create({ ...rest, location: point(la, lo), status: rest.status || 'approved' }));
});
router.put('/bloodbanks/:id', id, validate(bankSchema.partial()), async (req, res) => {
  const { lat: la, lng: lo, ...rest } = req.valid.body; const upd = { ...rest }; if (la != null && lo != null) upd.location = point(la, lo);
  const b = await BloodBank.findByIdAndUpdate(req.valid.params.id, upd, { returnDocument: 'after' }); if (!b) throw notFound(); res.json(b);
});
router.post('/bloodbanks/:id/review', id, validate(z.object({ decision: z.enum(['approved', 'rejected', 'suspended']) })), async (req, res) => {
  const b = await BloodBank.findById(req.valid.params.id); if (!b) throw notFound();
  b.status = req.valid.body.decision; await b.save();
  const owner = await User.findOne({ bloodBank: b._id });
  if (owner) { owner.status = b.status === 'approved' ? 'active' : b.status === 'rejected' ? 'rejected' : 'suspended'; await owner.save(); notify(owner._id, { type: 'verification', title: `Blood bank ${b.status}`, body: b.status === 'approved' ? 'You can now receive blood requests.' : 'Please contact support.' }); }
  res.json({ ok: true });
});

// ---------------------------------------------------------------- hospitals & ambulances (CRUD)
const hospitalSchema = z.object({
  name: z.string().trim().min(2).max(120), city: z.string().trim().max(60).optional(), address: z.string().trim().max(200).optional(), phone: phone.optional(), lat, lng,
  hasEmergency: z.boolean().optional(), departments: z.array(z.string().trim().max(40)).max(40).optional(),
  beds: z.object({ total: z.number().int().min(0), available: z.number().int().min(0), icuAvailable: z.number().int().min(0).optional() }).optional(),
  crowdLevel: z.enum(['low', 'medium', 'high']).optional(), isActive: z.boolean().optional(),
});
router.get('/hospitals', async (req, res) => { const { limit, skip } = page(req); res.json({ items: await Hospital.find(req.query.city ? { city: new RegExp(esc(String(req.query.city)), 'i') } : {}).sort({ city: 1, name: 1 }).skip(skip).limit(limit) }); });
router.post('/hospitals', validate(hospitalSchema), async (req, res) => { const { lat: la, lng: lo, ...r } = req.valid.body; res.status(201).json(await Hospital.create({ ...r, location: point(la, lo) })); });
router.put('/hospitals/:id', id, validate(hospitalSchema.partial()), async (req, res) => {
  const { lat: la, lng: lo, ...r } = req.valid.body; const upd = { ...r }; if (la != null && lo != null) upd.location = point(la, lo);
  const h = await Hospital.findByIdAndUpdate(req.valid.params.id, upd, { returnDocument: 'after' }); if (!h) throw notFound(); res.json(h);
});
router.delete('/hospitals/:id', id, async (req, res) => { await Hospital.findByIdAndDelete(req.valid.params.id); res.json({ ok: true }); });

const ambSchema = z.object({ name: z.string().trim().min(2).max(100), provider: z.string().trim().max(60).optional(), phone: z.string().trim().min(3).max(20), city: z.string().trim().max(60).optional(), serviceAreas: z.array(z.string().trim().max(60)).max(20).optional(), is24x7: z.boolean().optional(), isActive: z.boolean().optional(), lat, lng });
router.get('/ambulances', async (req, res) => res.json({ items: await Ambulance.find().sort({ city: 1, name: 1 }).limit(300) }));
router.post('/ambulances', validate(ambSchema), async (req, res) => { const { lat: la, lng: lo, ...r } = req.valid.body; res.status(201).json(await Ambulance.create({ ...r, location: point(la, lo) })); });
router.put('/ambulances/:id', id, validate(ambSchema.partial()), async (req, res) => {
  const { lat: la, lng: lo, ...r } = req.valid.body; const upd = { ...r }; if (la != null && lo != null) upd.location = point(la, lo);
  const a = await Ambulance.findByIdAndUpdate(req.valid.params.id, upd, { returnDocument: 'after' }); if (!a) throw notFound(); res.json(a);
});
router.delete('/ambulances/:id', id, async (req, res) => { await Ambulance.findByIdAndDelete(req.valid.params.id); res.json({ ok: true }); });

// ---------------------------------------------------------------- analytics
router.get('/analytics', async (req, res) => {
  const days = Math.min(Number(req.query.days) || 14, 90);
  const since = new Date(Date.now() - days * 864e5);
  const byDay = (Model, field = 'createdAt', match = {}) => Model.aggregate([{ $match: { ...match, [field]: { $gte: since } } }, { $group: { _id: { $dateToString: { format: '%Y-%m-%d', date: `$${field}`, timezone: 'Asia/Karachi' } }, n: { $sum: 1 } } }, { $sort: { _id: 1 } }]);
  const group = (Model, key, match = {}) => Model.aggregate([{ $match: match }, { $group: { _id: key, n: { $sum: 1 } } }, { $sort: { n: -1 } }]);
  const [usersByRole, pendingDoctors, pendingBanks, usersPerDay, aiByTask, aiRisk, topLabels, reports, sos, chats, chatEmergencies, sosPerDay, bloodByGroup, bloodByStatus, apptByStatus, hospitals, banks] = await Promise.all([
    group(User, '$role'), User.countDocuments({ role: 'doctor', 'doctor.verification.status': 'pending' }), BloodBank.countDocuments({ status: 'pending' }),
    byDay(User), group(Prediction, '$task'), group(Prediction, '$riskLevel', { riskLevel: { $exists: true } }), group(Prediction, { task: '$task', label: '$labelName' }, { task: { $in: ['skin', 'chest', 'eye'] } }),
    Report.countDocuments(), SosEvent.countDocuments(), ChatLog.countDocuments(), group(ChatLog, '$emergencyCategory', { emergencyCategory: { $exists: true, $ne: null } }),
    byDay(SosEvent), group(BloodRequest, '$bloodGroup'), group(BloodRequest, '$status'), group(Appointment, '$status'), Hospital.countDocuments({ isActive: true }), BloodBank.countDocuments({ status: 'approved' }),
  ]);
  const toMap = (rows) => Object.fromEntries(rows.map((r) => [typeof r._id === 'object' ? `${r._id.task}:${r._id.label}` : r._id ?? 'unknown', r.n]));
  res.json({
    users: { byRole: toMap(usersByRole), registrationsPerDay: usersPerDay.map((r) => ({ date: r._id, count: r.n })) },
    pendingApprovals: { doctors: pendingDoctors, bloodBanks: pendingBanks },
    ai: { screeningsByTask: toMap(aiByTask), riskLevels: toMap(aiRisk), topFindings: topLabels.slice(0, 10).map((r) => ({ task: r._id.task, finding: r._id.label, count: r.n })), reportsAnalyzed: reports, assistantChats: chats },
    emergencies: { sosTotal: sos, sosPerDay: sosPerDay.map((r) => ({ date: r._id, count: r.n })), assistantRedFlags: toMap(chatEmergencies) },
    blood: { requestsByGroup: toMap(bloodByGroup), requestsByStatus: toMap(bloodByStatus) },
    appointments: toMap(apptByStatus), network: { hospitals, bloodBanks: banks },
  });
});

export default router;
