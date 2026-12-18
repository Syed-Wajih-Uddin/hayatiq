// Push notifications and the doctor call alert. Needs NO database and NO Firebase: models and Firebase are stand-ins.
import test, { beforeEach } from 'node:test';
import assert from 'node:assert/strict';
process.env.NODE_ENV = 'test';
process.env.FIREBASE_SERVICE_ACCOUNT = '';
const { app } = await import('../src/app.js');
const { default: request } = await import('supertest');
const { signAccess } = await import('../src/utils/crypto.js');
const { setPushClientForTests } = await import('../src/utils/fcm.js');
const { User } = await import('../src/models/User.js');
const { Appointment } = await import('../src/models/Appointment.js');
const { Notification } = await import('../src/models/Notification.js');

const oid = (c) => c.repeat(24);
const mk = (id, role) => new User({ _id: id, email: `${role}${id[0]}@t.co`, role, name: role, passwordHash: 'x', fcmTokens: [] });
const T1 = 'phone-one-'.padEnd(30, 'x'), T2 = 'phone-two-'.padEnd(30, 'y');
let users, appt, saved, pushed, fail;

User.findById = (id) => { const u = users[String(id)] ?? null; return Object.assign(Promise.resolve(u), { select: async () => u }); };
User.updateOne = async (q, u) => {
  const t = users[String(q._id)];
  if (u.$addToSet && !t.fcmTokens.includes(u.$addToSet.fcmTokens)) t.fcmTokens.push(u.$addToSet.fcmTokens);
  if (u.$pull) { const p = u.$pull.fcmTokens; t.fcmTokens = t.fcmTokens.filter((x) => !(p.$in ?? [p]).includes(x)); }
};
User.updateMany = async (q, u) => { for (const t of Object.values(users)) if (String(t._id) !== String(q._id.$ne)) t.fcmTokens = t.fcmTokens.filter((x) => x !== u.$pull.fcmTokens); };
Appointment.findById = async (id) => (String(id) === String(appt._id) ? appt : null);
Notification.create = async (n) => { saved.push(n); };
Notification.findOne = async () => saved.find((n) => n.type === 'video_call') ?? null;

beforeEach(() => {
  users = { [oid('a')]: mk(oid('a'), 'patient'), [oid('b')]: mk(oid('b'), 'doctor'), [oid('c')]: mk(oid('c'), 'patient') };
  appt = new Appointment({ _id: oid('d'), patient: oid('a'), doctor: oid('b'), startAt: new Date(Date.now() + 5 * 60_000), mode: 'video', status: 'accepted', videoRoom: 'HayatIQ-x' });
  saved = []; pushed = []; fail = {};
  setPushClientForTests({ sendEachForMulticast: async (m) => {
    pushed.push(m);
    const responses = m.tokens.map((t) => (fail[t] ? { success: false, error: { code: fail[t] } } : { success: true }));
    return { responses, successCount: responses.filter((r) => r.success).length };
  } });
});
const as = (id, method, url, body) => request(app)[method](url).set('Authorization', `Bearer ${signAccess(users[id])}`).send(body);
const ring = (id = oid('a'), appointment = oid('d')) => as(id, 'post', `/api/appointments/${appointment}/call-started`);

test('a phone moves to whoever signed in last, and can be removed', async () => {
  assert.equal((await as(oid('b'), 'post', '/api/notifications/fcm-token', { token: T1 })).status, 200);
  assert.equal((await as(oid('a'), 'post', '/api/notifications/fcm-token', { token: T1 })).status, 200);
  assert.deepEqual([...users[oid('b')].fcmTokens], []); assert.deepEqual([...users[oid('a')].fcmTokens], [T1]);
  assert.equal((await as(oid('a'), 'delete', '/api/notifications/fcm-token', { token: T1 })).status, 200);
  assert.deepEqual([...users[oid('a')].fcmTokens], []);
});

test('starting the call rings the doctor without naming the patient', async () => {
  users[oid('b')].fcmTokens = [T1];
  const r = await ring();
  assert.equal(r.status, 200); assert.equal(r.body.sent, 1);
  const [m] = pushed;
  assert.deepEqual(m.tokens, [T1]);
  assert.deepEqual(m.data, { type: 'video_call', appointmentId: oid('d') });
  assert.equal(m.android.notification.channelId, 'doctor_calls');
  assert.equal(m.android.ttl, 60_000);
  assert.equal(JSON.stringify(m).includes('HayatIQ-x'), false, 'the room is not in the push');
  assert.equal(String(saved[0].user), oid('b'));
});

test('ringing again pushes again but lists it once', async () => {
  users[oid('b')].fcmTokens = [T1];
  await ring(); await ring();
  assert.equal(pushed.length, 2); assert.equal(saved.length, 1);
});

test('only the patient of an accepted video visit can ring', async () => {
  users[oid('b')].fcmTokens = [T1];
  assert.equal((await ring(oid('c'))).status, 404, 'another patient');
  assert.equal((await ring(oid('b'))).status, 403, 'the doctor');
  assert.equal((await ring(oid('a'), 'nope')).status, 400, 'bad id');
  appt.status = 'completed'; assert.equal((await ring()).status, 400);
  appt.status = 'accepted'; appt.videoRoom = undefined; assert.equal((await ring()).status, 400, 'not a video visit');
  assert.equal(pushed.length, 0);
});

test('the doctor is not rung far outside the appointment time', async () => {
  users[oid('b')].fcmTokens = [T1];
  appt.startAt = new Date(Date.now() + 31 * 60_000);
  assert.match((await ring()).body.message, /too early/);
  appt.startAt = new Date(Date.now() - 5 * 3600_000);
  assert.match((await ring()).body.message, /passed/);
  assert.equal(pushed.length, 0);
});

test('no phone, a dead phone, or Firebase being down is reported as not alerted', async () => {
  assert.equal((await ring()).body.sent, 0);
  users[oid('b')].fcmTokens = [T1, T2]; fail[T1] = 'messaging/registration-token-not-registered';
  assert.equal((await ring()).body.sent, 1);
  assert.deepEqual([...users[oid('b')].fcmTokens], [T2], 'dead token removed');
  setPushClientForTests({ sendEachForMulticast: async () => { throw new Error('offline'); } });
  const r = await ring(); assert.equal(r.status, 200); assert.equal(r.body.sent, 0);
  setPushClientForTests(null);
  assert.equal((await ring()).body.sent, 0, 'Firebase not configured');
});
