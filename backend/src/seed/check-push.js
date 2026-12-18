// npm run check-push               checks firebase-admin and the service-account key (sends nothing)
// npm run check-push -- <TOKEN>    also sends a real test push to that phone
import { config } from '../config.js';
import { getPushClient, sendPush } from '../utils/fcm.js';
import { SDK_VERSION } from 'firebase-admin/app';

console.log('firebase-admin', SDK_VERSION, '| node', process.version);
if (!config.firebaseServiceAccount) { console.error('❌ FIREBASE_SERVICE_ACCOUNT is empty in .env'); process.exit(1); }
const m = await getPushClient();
if (!m) process.exit(1);
try {
  await m.send({ topic: 'setup-check', notification: { title: 'check' } }, true);   // true = validate only
  console.log('✅ Credentials OK');
  const token = process.argv[2];
  if (token) console.log('Test push:', await sendPush([token], { title: 'HayatIQ test', body: 'Push notifications work.' }));
} catch (e) { console.error('❌', e.code || '', e.message); process.exitCode = 1; }
