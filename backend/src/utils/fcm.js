import { readFileSync } from 'node:fs';
import { config } from '../config.js';

let client;   // promise of the messaging client, or of null when push is off

async function init() {
  if (!config.firebaseServiceAccount) return null;
  // firebase-admin 14 removed admin.credential / admin.messaging(); these imports work in 13 and 14
  const { initializeApp, cert } = await import('firebase-admin/app');
  const { getMessaging } = await import('firebase-admin/messaging');
  const app = initializeApp({ credential: cert(JSON.parse(readFileSync(config.firebaseServiceAccount, 'utf8'))) });
  console.log('✅ Firebase push enabled');
  return getMessaging(app);
}

/** The messaging client, or null if Firebase is not configured or its key cannot be read. */
export const getPushClient = () => (client ??= init().catch((e) => { console.warn('Firebase not enabled:', e.message); return null; }));
export const setPushClientForTests = (c) => { client = Promise.resolve(c); };

/**
 * Returns how many phones Firebase accepted the message for, and the tokens that are dead so the caller can delete them.
 * options: channelId (Android channel created by the app), ttlMs (drop it if not delivered by then), tag (replaces an older one)
 */
export async function sendPush(tokens, { title, body, data = {} }, { channelId = 'hayatiq_alerts', ttlMs, tag } = {}) {
  const m = await getPushClient();
  if (!m || !tokens?.length) return { sent: 0, dead: [] };
  const res = await m.sendEachForMulticast({
    tokens, notification: { title, body },
    data: Object.fromEntries(Object.entries(data).map(([k, v]) => [k, String(v)])),
    // private: health details stay hidden on a locked screen when the phone is set to hide them
    android: { priority: 'high', ...(ttlMs && { ttl: ttlMs }), notification: { channelId, visibility: 'private', ...(tag && { tag }) } },
    apns: { headers: { 'apns-priority': '10', ...(ttlMs && { 'apns-expiration': String(Math.floor((Date.now() + ttlMs) / 1000)) }) }, payload: { aps: { sound: 'default' } } },
  });
  const dead = [];
  res.responses.forEach((r, i) => {
    if (r.success) return;
    if (r.error?.code === 'messaging/registration-token-not-registered') dead.push(tokens[i]);
    else console.warn('Push failed:', r.error?.code, r.error?.message);
  });
  return { sent: res.successCount, dead };
}
