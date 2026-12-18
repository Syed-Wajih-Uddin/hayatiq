import test, { before, after } from 'node:test';
import assert from 'node:assert/strict';
import { bootstrap, newPatient, HYDERABAD } from './helpers.js';

let ctx, p;
before(async () => { ctx = await bootstrap('patient'); p = await newPatient(ctx, 'pat@test.com', { name: 'Ali Ahmed' }); });
after(async () => { await ctx.close(); });

test('profile: update and read back', async () => {
  const r = await p.api.put('/api/patient/profile').send({
    name: 'Ali Ahmed Khan', phone: '03001234567', gender: 'male', dob: '1995-05-05', bloodGroup: 'B+',
    allergies: ['Penicillin'], conditions: ['Asthma'],
    emergencyContacts: [{ name: 'Father', relation: 'father', phone: '03111234567', email: 'dad@test.com' }],
    isDonor: true, donorAvailable: true, location: HYDERABAD,
  });
  assert.equal(r.status, 200, JSON.stringify(r.body));
  const u = (await p.api.get('/api/patient/profile')).body.user;
  assert.equal(u.name, 'Ali Ahmed Khan');
  assert.equal(u.patient.bloodGroup, 'B+');
  assert.deepEqual(u.patient.allergies, ['Penicillin']);
  assert.equal(u.patient.emergencyContacts[0].email, 'dad@test.com');
  assert.equal(u.patient.isDonor, true);
  assert.deepEqual(u.patient.location.coordinates, [HYDERABAD.lng, HYDERABAD.lat]);
});

test('profile: validation', async () => {
  assert.equal((await p.api.put('/api/patient/profile').send({ bloodGroup: 'Z+' })).status, 400);
  assert.equal((await p.api.put('/api/patient/profile').send({ phone: 'abc' })).status, 400);
  assert.equal((await p.api.put('/api/patient/profile').send({ emergencyContacts: [{ name: 'X', phone: '1' }] })).status, 400);
  assert.equal((await p.api.put('/api/patient/profile').send({ location: { lat: 200, lng: 10 } })).status, 400);
  const off = await p.api.put('/api/patient/profile').send({ isDonor: false });
  assert.equal(off.body.user.patient.donorAvailable, false, 'turning donor off also turns availability off');
  await p.api.put('/api/patient/profile').send({ isDonor: true, donorAvailable: true });
});

test('a patient cannot change role or email through the profile', async () => {
  const r = await p.api.put('/api/patient/profile').send({ role: 'admin', email: 'evil@test.com', status: 'active' });
  assert.equal(r.status, 200);
  const me = (await p.api.get('/api/auth/me')).body.user;
  assert.equal(me.role, 'patient');
  assert.equal(me.email, 'pat@test.com');
});

test('medications: create, list, mark taken (idempotent), update, delete', async () => {
  const c = await p.api.post('/api/patient/medications').send({ name: 'Paracetamol', dose: '500 mg', times: ['08:00', '20:00'] });
  assert.equal(c.status, 201);
  const id = c.body._id;
  assert.equal((await p.api.post('/api/patient/medications').send({ name: 'Bad', times: ['8pm'] })).status, 400);
  assert.equal((await p.api.post('/api/patient/medications').send({ name: 'NoTimes', times: [] })).status, 400);

  const t1 = await p.api.post(`/api/patient/medications/${id}/taken`).send({ time: '08:00', date: '2026-12-09' });
  assert.equal(t1.status, 200);
  const t2 = await p.api.post(`/api/patient/medications/${id}/taken`).send({ time: '08:00', date: '2026-12-09' });
  assert.equal(t2.body.log.length, 1, 'marking the same dose twice must not duplicate');
  await p.api.post(`/api/patient/medications/${id}/taken`).send({ time: '20:00', date: '2026-12-09' });
  const list = (await p.api.get('/api/patient/medications?active=true')).body.items;
  assert.equal(list.length, 1);
  assert.equal(list[0].log.length, 2);

  const up = await p.api.put(`/api/patient/medications/${id}`).send({ dose: '1 g' });
  assert.equal(up.body.dose, '1 g');
  assert.equal((await p.api.delete(`/api/patient/medications/${id}`)).status, 200);
  assert.equal((await p.api.get('/api/patient/medications')).body.items.length, 0);
});

test('medications belong to their owner only', async () => {
  const other = await newPatient(ctx, 'other@test.com');
  const c = await p.api.post('/api/patient/medications').send({ name: 'Private', times: ['09:00'] });
  assert.equal((await other.api.delete(`/api/patient/medications/${c.body._id}`)).status, 404);
  assert.equal((await other.api.put(`/api/patient/medications/${c.body._id}`).send({ dose: 'x' })).status, 404);
  assert.equal((await other.api.post(`/api/patient/medications/${c.body._id}/taken`).send({ time: '09:00' })).status, 404);
  assert.equal((await other.api.get('/api/patient/medications')).body.items.length, 0);
  assert.equal((await p.api.delete('/api/patient/medications/not-an-id')).status, 400);
});

test('notifications: list, unread count, mark read', async () => {
  const { notify } = await import('../src/utils/notify.js');
  await notify(p.id, { type: 'test', title: 'Hello', body: 'World' });
  await notify(p.id, { type: 'test', title: 'Second', body: 'One' });
  const l = await p.api.get('/api/notifications');
  assert.equal(l.status, 200);
  assert.equal(l.body.unread, 2);
  const one = l.body.items[0]._id;
  assert.equal((await p.api.patch(`/api/notifications/${one}/read`)).status, 200);
  assert.equal((await p.api.get('/api/notifications')).body.unread, 1);
  assert.equal((await p.api.post('/api/notifications/read-all')).status, 200);
  assert.equal((await p.api.get('/api/notifications')).body.unread, 0);
  const other = await newPatient(ctx, 'notif-other@test.com');
  assert.equal((await other.api.patch(`/api/notifications/${one}/read`)).status, 404, "cannot touch someone else's notification");
  const tok = 'x'.repeat(40);
  assert.equal((await p.api.post('/api/notifications/fcm-token').send({ token: tok })).status, 200);
  assert.equal((await p.api.post('/api/notifications/fcm-token').send({ token: tok })).status, 200);
  const doc = await ctx.models.User.findById(p.id);
  assert.equal(doc.fcmTokens.length, 1, 'same device token is stored once');
});
