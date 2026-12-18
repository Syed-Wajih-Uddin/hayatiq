import { Router } from 'express';
import path from 'node:path';
import { Prediction } from '../models/Prediction.js';
import { Report } from '../models/Report.js';
import { Appointment } from '../models/Appointment.js';
import { config } from '../config.js';
import { notFound, forbidden } from '../utils/ApiError.js';

const router = Router();
const NAME = /^[A-Za-z0-9-]+\.(jpg|png|webp|pdf)$/;

router.get('/:kind/:name', async (req, res) => {
  const { kind, name } = req.params;
  if (!['images', 'heatmaps', 'reports'].includes(kind) || !NAME.test(name)) throw notFound();
  const doc = kind === 'reports'
    ? await Report.findOne({ file: name }).select('patient')
    : await Prediction.findOne({ $or: [{ imageFile: name }, { heatmapFile: name }] }).select('patient');
  if (!doc) throw notFound();
  const u = req.user;
  let allowed = u.role === 'admin' || String(doc.patient) === String(u._id);
  if (!allowed && u.role === 'doctor') {
    allowed = !!(await Appointment.exists({ doctor: u._id, patient: doc.patient, status: { $in: ['accepted', 'completed'] } }));
  }
  if (!allowed) throw forbidden();
  res.setHeader('Cache-Control', 'private, max-age=3600');
  res.sendFile(path.join(config.uploadDir, kind, name));
});
export default router;
