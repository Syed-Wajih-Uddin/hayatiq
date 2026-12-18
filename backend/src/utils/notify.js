import { Notification } from '../models/Notification.js';
import { User } from '../models/User.js';
import { sendPush } from './fcm.js';

/**
 * Save an in-app notification and (if configured) send a push. Never throws.
 * Returns how many phones the push was sent to. `push` holds sendPush options; save: false skips the in-app entry.
 */
export async function notify(userId, { type, title, body, data = {} }, { push, save = true } = {}) {
  try {
    if (save) await Notification.create({ user: userId, type, title, body, data });
    const u = await User.findById(userId).select('fcmTokens');
    if (!u?.fcmTokens?.length) return 0;
    const { sent, dead } = await sendPush(u.fcmTokens, { title, body, data: { type, ...data } }, push);
    if (dead.length) await User.updateOne({ _id: userId }, { $pull: { fcmTokens: { $in: dead } } });
    return sent;
  } catch (e) {
    console.error('notify failed:', e.message);
    return 0;
  }
}
export const notifyMany = (ids, payload) => Promise.all(ids.map((id) => notify(id, payload)));
