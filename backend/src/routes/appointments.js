import { Router } from 'express';
import { z } from 'zod';
import { Appointment } from '../models/Appointment.js';
import { User } from '../models/User.js';
import { Medication } from '../models/Medication.js';
import { Message } from '../models/Message.js';
import { Notification } from '../models/Notification.js';
import { config } from '../config.js';
import { randomToken } from '../utils/crypto.js';
import { aiStream } from '../utils/ai.js';
import { validate } from '../middleware/validate.js';
import { requireRole } from '../middleware/auth.js';
import { notify } from '../utils/notify.js';
import { isValidSlot } from '../utils/slots.js';
import { ApiError, bad, notFound, forbidden } from '../utils/ApiError.js';
import { objectId } from '../utils/schemas.js';

const router = Router();
const TIMES = { 1: ['08:00'], 2: ['08:00', '20:00'], 3: ['08:00', '14:00', '20:00'], 4: ['07:00', '12:00', '17:00', '22:00'] };
/** Plain object for the app: the private room name becomes a join link, only while the visit is accepted. */
const present = (a) => {
  const o = a.toObject();
  const room = o.videoRoom;
  delete o.videoRoom;
  if (room && a.status === 'accepted') o.videoUrl = `${config.videoBase}/${room}`;
  return o;
};
const fmt = (d) => new Date(d).toLocaleString('en-PK', { timeZone: 'Asia/Karachi', dateStyle: 'medium', timeStyle: 'short' });

router.post('/', requireRole('patient'), validate(z.object({
  doctorId: objectId, startAt: z.coerce.date(), mode: z.enum(['in_person', 'video', 'chat']).default('in_person'), reason: z.string().trim().max(300).optional(),
})), async (req, res) => {
  const b = req.valid.body;
  const doc = await User.findOne({ _id: b.doctorId, role: 'doctor', 'doctor.verification.status': 'approved', status: 'active' });
  if (!doc) throw notFound('Doctor not found');
  if (b.startAt.getTime() <= Date.now()) throw bad('Choose a future time');
  if (!isValidSlot(doc.doctor.availability, b.startAt)) throw bad('That time is outside the doctor’s available slots', 'BAD_SLOT');
  let a;
  try { a = await Appointment.create({ patient: req.user._id, doctor: doc._id, startAt: b.startAt, mode: b.mode, reason: b.reason, durationMin: doc.doctor.availability.find(() => true)?.slotMinutes || 20 }); }
  catch (e) { if (e.code === 11000) throw new ApiError(409, 'This slot has just been booked. Please choose another.', 'SLOT_TAKEN'); throw e; }
  notify(doc._id, { type: 'appointment_request', title: 'New appointment request', body: `${req.user.name} requested ${fmt(b.startAt)}`, data: { appointmentId: a._id } });
  res.status(201).json(a);
});

router.get('/', async (req, res) => {
  const u = req.user; if (!['patient', 'doctor'].includes(u.role)) throw forbidden();
  const q = u.role === 'patient' ? { patient: u._id } : { doctor: u._id };
  if (req.query.status) q.status = String(req.query.status);
  if (req.query.upcoming === 'true') q.startAt = { $gte: new Date() };
  const items = await Appointment.find(q).sort({ startAt: req.query.upcoming === 'true' ? 1 : -1 }).limit(100)
    .populate('doctor', 'name doctor.specialty doctor.clinicName').populate('patient', 'name phone patient.gender patient.bloodGroup');
  res.json({ items: items.map(present) });
});

const statusSchema = z.object({
  status: z.enum(['accepted', 'rejected', 'completed', 'cancelled']), rejectReason: z.string().trim().max(200).optional(), doctorNote: z.string().trim().max(2000).optional(),
  prescription: z.array(z.object({ medicine: z.string().trim().min(1).max(80), dose: z.string().trim().max(60).optional(), timesPerDay: z.number().int().min(1).max(4).default(1), days: z.number().int().min(1).max(365).default(5), instructions: z.string().trim().max(200).optional() })).max(15).optional(),
});

router.patch('/:id/status', validate(z.object({ id: objectId }), 'params'), validate(statusSchema), async (req, res) => {
  const { status, rejectReason, doctorNote, prescription } = req.valid.body;
  const a = await Appointment.findById(req.valid.params.id);
  if (!a) throw notFound();
  const isDoctor = req.user.role === 'doctor' && String(a.doctor) === String(req.user._id);
  const isPatient = req.user.role === 'patient' && String(a.patient) === String(req.user._id);
  if (!isDoctor && !isPatient) throw forbidden();
  const allowed = isDoctor
    ? { pending: ['accepted', 'rejected'], accepted: ['completed', 'rejected'] }
    : { pending: ['cancelled'], accepted: ['cancelled'] };
  if (!(allowed[a.status] || []).includes(status)) throw bad(`Cannot change an appointment from ${a.status} to ${status}`);
  a.status = status;
  if (isDoctor && status === 'accepted' && a.mode === 'video' && !a.videoRoom) a.videoRoom = `HayatIQ-${randomToken(9)}`;
  if (rejectReason) a.rejectReason = rejectReason;
  if (isDoctor && status === 'completed') {
    a.doctorNote = doctorNote; a.prescription = prescription || [];
    if (a.prescription.length) {
      const today = new Date();
      await Medication.insertMany(a.prescription.map((p) => ({
        patient: a.patient, name: p.medicine, dose: p.dose, instructions: p.instructions, times: TIMES[p.timesPerDay || 1],
        startDate: today, endDate: new Date(today.getTime() + (p.days || 5) * 864e5), source: 'prescription', appointment: a._id,
      })));
    }
  }
  await a.save();
  const other = isDoctor ? a.patient : a.doctor;
  const msg = { accepted: 'was accepted', rejected: 'was declined', completed: 'is complete. Your prescription is in Medications.', cancelled: 'was cancelled' }[status];
  notify(other, { type: 'appointment_update', title: `Appointment ${status}`, body: `Your appointment on ${fmt(a.startAt)} ${msg}`, data: { appointmentId: a._id, status } });
  res.json(present(a));
});

router.post('/:id/rate', requireRole('patient'), validate(z.object({ id: objectId }), 'params'), validate(z.object({ rating: z.number().int().min(1).max(5) })), async (req, res) => {
  const a = await Appointment.findOne({ _id: req.valid.params.id, patient: req.user._id, status: 'completed' });
  if (!a) throw notFound('Completed appointment not found');
  if (a.rating) throw bad('You already rated this visit');
  a.rating = req.valid.body.rating; await a.save();
  const doc = await User.findById(a.doctor);
  const n = doc.doctor.ratingCount || 0;
  doc.doctor.ratingAvg = Math.round(((doc.doctor.ratingAvg * n + a.rating) / (n + 1)) * 100) / 100; doc.doctor.ratingCount = n + 1;
  await doc.save(); res.json({ ok: true });
});


// ---------------------------------------------------------------- chat between patient and doctor
const idParam = z.object({ id: objectId });

/** Only the patient or the doctor of an appointment may touch it; everyone else gets "not found". */
async function participantAppointment(req, id) {
  const a = await Appointment.findById(id);
  const me = String(req.user._id);
  if (!a || (String(a.patient) !== me && String(a.doctor) !== me)) throw notFound('Appointment not found');
  return a;
}

router.get('/unread-counts', async (req, res) => {
  const field = req.user.role === 'doctor' ? 'doctor' : 'patient';
  const ids = await Appointment.find({ [field]: req.user._id, status: { $in: ['accepted', 'completed'] } }).distinct('_id');
  const rows = await Message.aggregate([
    { $match: { appointment: { $in: ids }, sender: { $ne: req.user._id }, readAt: null } },
    { $group: { _id: '$appointment', n: { $sum: 1 } } },
  ]);
  res.json({ counts: Object.fromEntries(rows.map((r) => [String(r._id), r.n])) });
});

router.get('/:id/messages', validate(idParam, 'params'), async (req, res) => {
  const a = await participantAppointment(req, req.valid.params.id);
  if (!['accepted', 'completed'].includes(a.status)) throw forbidden('Chat opens after the doctor accepts the appointment', 'CHAT_CLOSED');
  await Message.updateMany({ appointment: a._id, sender: { $ne: req.user._id }, readAt: null }, { readAt: new Date() });
  const recent = await Message.find({ appointment: a._id }).sort({ createdAt: -1 }).limit(300);
  const me = String(req.user._id);
  res.json({
    status: a.status, canSend: a.status === 'accepted',
    messages: recent.reverse().map((m) => ({ id: m._id, mine: String(m.sender) === me, senderRole: m.senderRole, text: m.text, createdAt: m.createdAt, readAt: m.readAt })),
  });
});

router.post('/:id/messages', validate(idParam, 'params'), validate(z.object({ text: z.string().trim().min(1).max(2000) })), async (req, res) => {
  const a = await participantAppointment(req, req.valid.params.id);
  if (a.status !== 'accepted') throw forbidden(a.status === 'completed' ? 'This visit is complete, so the chat is read-only' : 'Chat opens after the doctor accepts the appointment', 'CHAT_CLOSED');
  const { text } = req.valid.body;
  const m = await Message.create({ appointment: a._id, sender: req.user._id, senderRole: req.user.role, text });
  const other = String(a.patient) === String(req.user._id) ? a.doctor : a.patient;
  // one notification per two minutes per conversation, not one per message
  const recent = await Notification.findOne({ user: other, type: 'chat_message', 'data.appointmentId': a._id, createdAt: { $gt: new Date(Date.now() - 120_000) } });
  if (!recent) notify(other, { type: 'chat_message', title: `New message from ${req.user.name}`, body: text.slice(0, 80), data: { appointmentId: a._id } });
  res.status(201).json({ id: m._id, mine: true, senderRole: m.senderRole, text: m.text, createdAt: m.createdAt, readAt: null });
});

// ---------------------------------------------------------------- video call: ring the doctor
const RING_FROM_MS = 30 * 60_000;        // the doctor can be rung from 30 minutes before the visit...
const RING_UNTIL_MS = 2 * 3600_000;      // ...until 2 hours after it should have ended

/** The patient opened the call. Returns { sent, message }; the app shows message when no phone was alerted. */
router.post('/:id/call-started', requireRole('patient'), validate(idParam, 'params'), async (req, res) => {
  const a = await participantAppointment(req, req.valid.params.id);
  if (a.status !== 'accepted' || !a.videoRoom) throw bad('This appointment has no active video call', 'NO_CALL');
  const now = Date.now(), start = a.startAt.getTime();
  if (now < start - RING_FROM_MS) return res.json({ sent: 0, message: 'It is too early to call the doctor. They can be alerted from 30 minutes before your appointment.' });
  if (now > start + (a.durationMin || 20) * 60_000 + RING_UNTIL_MS) return res.json({ sent: 0, message: 'This appointment time has passed, so the doctor was not alerted. Send a chat message instead.' });
  // ring every time, but list it once per two minutes in the in-app notifications
  const recent = await Notification.findOne({ user: a.doctor, type: 'video_call', 'data.appointmentId': a._id, createdAt: { $gt: new Date(now - 120_000) } });
  const sent = await notify(
    a.doctor,
    { type: 'video_call', title: 'Patient is waiting', body: 'A patient has started a video call. Tap to join.', data: { appointmentId: a._id } },
    { save: !recent, push: { channelId: 'doctor_calls', ttlMs: 60_000, tag: `call-${a._id}` } },
  );
  res.json({ sent, message: sent ? 'The doctor has been alerted.' : 'We could not reach the doctor’s phone. Send a chat message too.' });
});

/** Doctor only: AI drafts a consultation note from the chat. The doctor edits and decides. */
router.post('/:id/summary', requireRole('doctor'), validate(idParam, 'params'), async (req, res) => {
  const a = await participantAppointment(req, req.valid.params.id);
  if (!['accepted', 'completed'].includes(a.status)) throw forbidden('The appointment must be accepted first', 'CHAT_CLOSED');
  const msgs = await Message.find({ appointment: a._id }).sort({ createdAt: 1 }).limit(200);
  if (!msgs.length) throw bad('There is no conversation to summarise yet', 'NO_MESSAGES');
  const p = await User.findById(a.patient).select('patient.dob patient.gender patient.allergies patient.conditions');
  const dob = p?.patient?.dob;
  await aiStream(res, '/consultation/summary', {
    reason: a.reason,
    patient: { age: dob ? Math.floor((Date.now() - dob) / 31557600000) : undefined, gender: p?.patient?.gender, allergies: p?.patient?.allergies || [], conditions: p?.patient?.conditions || [] },
    transcript: msgs.map((m) => ({ from: m.senderRole, text: m.text })),
  });
});

export default router;
