import { Router } from 'express';
import { z } from 'zod';
import { Notification } from '../models/Notification.js';
import { User } from '../models/User.js';
import { validate } from '../middleware/validate.js';
import { notFound } from '../utils/ApiError.js';
import { objectId } from '../utils/schemas.js';

const router = Router();

router.get('/', async (req, res) => {
  const limit = Math.min(Number(req.query.limit) || 30, 100), page = Math.max(Number(req.query.page) || 1, 1);
  const [items, unread] = await Promise.all([
    Notification.find({ user: req.user._id }).sort({ createdAt: -1 }).skip((page - 1) * limit).limit(limit),
    Notification.countDocuments({ user: req.user._id, read: false }),
  ]);
  res.json({ unread, items });
});
router.post('/read-all', async (req, res) => { await Notification.updateMany({ user: req.user._id, read: false }, { read: true }); res.json({ ok: true }); });
router.patch('/:id/read', validate(z.object({ id: objectId }), 'params'), async (req, res) => {
  const n = await Notification.findOneAndUpdate({ _id: req.valid.params.id, user: req.user._id }, { read: true }, { returnDocument: 'after' });
  if (!n) throw notFound(); res.json(n);
});
router.post('/fcm-token', validate(z.object({ token: z.string().min(20).max(4096) })), async (req, res) => {
  // a phone belongs to whoever signed in last, so nobody receives another person's health alerts
  await User.updateMany({ _id: { $ne: req.user._id }, fcmTokens: req.valid.body.token }, { $pull: { fcmTokens: req.valid.body.token } });
  await User.updateOne({ _id: req.user._id }, { $addToSet: { fcmTokens: req.valid.body.token } }); res.json({ ok: true });
});
router.delete('/fcm-token', validate(z.object({ token: z.string().min(20).max(4096) })), async (req, res) => {
  await User.updateOne({ _id: req.user._id }, { $pull: { fcmTokens: req.valid.body.token } }); res.json({ ok: true });
});
export default router;
