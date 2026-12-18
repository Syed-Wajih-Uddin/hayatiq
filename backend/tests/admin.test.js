import test, { before, after } from 'node:test';
import assert from 'node:assert/strict';
import { bootstrap, newPatient, newAdmin, newDoctor, newBloodBank, signIn, PASSWORD, HYDERABAD } from './helpers.js';

let ctx, admin, pat;
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

before(async () => {
  ctx = await bootstrap('admin');
  admin = await newAdmin(ctx);
  pat = await newPatient(ctx, 'someone@test.com', { name: 'Some One' });
});
after(async () => { await ctx.close(); });

async function registerDoctor(email, name) {
  const r = await ctx.req.post('/api/auth/register').send({ email, password: PASSWORD, name, role: 'doctor', specialty: 'Cardiology', licenseNo: 'PMDC-777', qualification: 'MBBS, FCPS', city: 'Hyderabad' });
  assert.equal(r.status, 201, JSON.stringify(r.body));
  assert.equal(r.body.requiresApproval, true);
  await ctx.req.post('/api/auth/verify-email').send({ email, code: r.body.devOtp });
  return signIn(ctx, email);
}

test('only admins can use the admin API', async () => {
  for (const [m, u] of [['get', '/api/admin/users'], ['get', '/api/admin/analytics'], ['get', '/api/admin/hospitals'], ['post', '/api/admin/hospitals'], ['get', '/api/admin/doctors']])
    assert.equal((await pat.api[m](u)).status, 403, `${m} ${u}`);
  assert.equal((await ctx.req.get('/api/admin/users')).status, 401);
});

test('doctor approval flow: pending -> approved -> can work; rejected -> locked out', async () => {
  const d = await registerDoctor('newdoc@test.com', 'Dr. New');
  assert.equal((await d.api.get('/api/doctor/stats')).status, 403, 'blocked until approved');
  const pending = (await admin.api.get('/api/admin/doctors?status=pending')).body.items;
  const mine = pending.find((x) => x.email === 'newdoc@test.com');
  assert.ok(mine);
  assert.equal(mine.doctor.licenseNo, 'PMDC-777');
  assert.ok(!JSON.stringify(pending).includes('passwordHash'));
  assert.equal((await admin.api.post(`/api/admin/doctors/${mine._id}/verify`).send({ decision: 'maybe' })).status, 400);
  assert.equal((await admin.api.post(`/api/admin/doctors/${mine._id}/verify`).send({ decision: 'approved' })).status, 200);
  assert.equal((await d.api.get('/api/doctor/stats')).status, 200, 'works right away, no re-login needed');
  assert.equal((await pat.api.get('/api/doctors?q=New')).body.items.length, 1, 'now listed for patients');
  await sleep(100);
  assert.ok((await d.api.get('/api/notifications')).body.items.some((n) => n.type === 'verification' && /verified/i.test(n.title)));

  const bad = await registerDoctor('baddoc@test.com', 'Dr. Fake');
  const bm = (await admin.api.get('/api/admin/doctors?status=pending')).body.items.find((x) => x.email === 'baddoc@test.com');
  assert.equal((await admin.api.post(`/api/admin/doctors/${bm._id}/verify`).send({ decision: 'rejected', notes: 'License not found' })).status, 200);
  const l = await ctx.req.post('/api/auth/login').send({ email: 'baddoc@test.com', password: PASSWORD });
  assert.equal(l.status, 403, 'a rejected account cannot sign in');
  assert.equal((await bad.api.get('/api/doctor/profile')).status, 403, 'and the old token stops working');
  assert.equal((await pat.api.get('/api/doctors?q=Fake')).body.items.length, 0);
  assert.equal((await admin.api.get('/api/admin/doctors?status=rejected')).body.items.length, 1);
});

test('blood bank approval flow', async () => {
  const email = 'newbank@test.com';
  const r = await ctx.req.post('/api/auth/register').send({ email, password: PASSWORD, name: 'Owner', role: 'bloodbank', orgName: 'New Life Blood Bank', address: 'Main Road', city: 'Hyderabad', ...HYDERABAD, phone: '0221111111' });
  assert.equal(r.status, 201, JSON.stringify(r.body));
  await ctx.req.post('/api/auth/verify-email').send({ email, code: r.body.devOtp });
  const b = await signIn(ctx, email);
  assert.equal((await b.api.get('/api/bloodbank/stats')).status, 403);
  const me = (await b.api.get('/api/bloodbank/me')).body.bank;
  assert.equal(me.status, 'pending');
  assert.equal(me.name, 'New Life Blood Bank');
  assert.deepEqual(me.location.coordinates, [HYDERABAD.lng, HYDERABAD.lat]);
  const pend = (await admin.api.get('/api/admin/bloodbanks?status=pending')).body.items;
  assert.equal(pend.length, 1);
  assert.equal((await admin.api.post(`/api/admin/bloodbanks/${pend[0]._id}/review`).send({ decision: 'approved' })).status, 200);
  assert.equal((await b.api.get('/api/bloodbank/stats')).status, 200);
  assert.equal((await admin.api.post(`/api/admin/bloodbanks/${pend[0]._id}/review`).send({ decision: 'suspended' })).status, 200);
  assert.equal((await ctx.req.post('/api/auth/login').send({ email, password: PASSWORD })).status, 403, 'suspended bank owner is locked out');
});

test('users: search, filter, paginate, suspend and reactivate', async () => {
  for (let i = 0; i < 4; i++) await newPatient(ctx, `bulk${i}@test.com`, { name: `Bulk ${i}` });
  const all = (await admin.api.get('/api/admin/users')).body;
  assert.ok(all.total >= 8);
  assert.ok(!JSON.stringify(all).includes('passwordHash'));
  assert.equal((await admin.api.get('/api/admin/users?role=patient&limit=2&page=1')).body.items.length, 2);
  const p2 = (await admin.api.get('/api/admin/users?role=patient&limit=2&page=2')).body.items;
  assert.equal(p2.length, 2);
  assert.equal((await admin.api.get('/api/admin/users?q=bulk2')).body.items.length, 1);
  assert.equal((await admin.api.get('/api/admin/users?q=.*')).body.items.length, 0, 'search text is escaped, not treated as a regex');
  assert.ok((await admin.api.get('/api/admin/users?role=admin')).body.items.every((u) => u.role === 'admin'));

  const victim = await newPatient(ctx, 'victim@test.com');
  assert.equal((await victim.api.get('/api/patient/profile')).status, 200);
  assert.equal((await admin.api.patch(`/api/admin/users/${victim.id}/status`).send({ status: 'suspended' })).status, 200);
  assert.equal((await victim.api.get('/api/patient/profile')).status, 403, 'existing token stops working immediately');
  assert.equal((await ctx.req.post('/api/auth/refresh').send({ refreshToken: victim.refresh })).status, 401, 'sessions are revoked');
  assert.equal((await ctx.req.post('/api/auth/login').send({ email: 'victim@test.com', password: PASSWORD })).status, 403);
  assert.equal((await admin.api.patch(`/api/admin/users/${victim.id}/status`).send({ status: 'active' })).status, 200);
  assert.equal((await signIn(ctx, 'victim@test.com')).api !== undefined, true, 'can sign in again');
  assert.equal((await admin.api.patch(`/api/admin/users/${admin.id}/status`).send({ status: 'suspended' })).status, 403, 'admins cannot be suspended');
  assert.equal((await admin.api.patch(`/api/admin/users/${victim.id}/status`).send({ status: 'banana' })).status, 400);
});

test('hospitals: create, edit, list, delete, validate', async () => {
  const body = { name: 'Admin Added Hospital', city: 'Hyderabad', phone: '0221234567', ...HYDERABAD, hasEmergency: true, departments: ['Emergency', 'Cardiology'], beds: { total: 80, available: 12, icuAvailable: 2 }, crowdLevel: 'low' };
  const c = await admin.api.post('/api/admin/hospitals').send(body);
  assert.equal(c.status, 201, JSON.stringify(c.body));
  assert.deepEqual(c.body.location.coordinates, [HYDERABAD.lng, HYDERABAD.lat], 'stored as [lng, lat]');
  assert.equal((await admin.api.post('/api/admin/hospitals').send({ ...body, lat: 120 })).status, 400);
  assert.equal((await admin.api.post('/api/admin/hospitals').send({ ...body, name: 'x' })).status, 400);
  assert.equal((await admin.api.post('/api/admin/hospitals').send({ ...body, phone: 'call me' })).status, 400);
  assert.equal((await admin.api.post('/api/admin/hospitals').send({ ...body, beds: { total: -1, available: 0 } })).status, 400);
  const up = await admin.api.put(`/api/admin/hospitals/${c.body._id}`).send({ beds: { total: 80, available: 3 }, crowdLevel: 'high' });
  assert.equal(up.body.beds.available, 3);
  assert.equal(up.body.crowdLevel, 'high');
  assert.equal((await admin.api.get('/api/admin/hospitals?city=hyder')).body.items.length, 1);
  // what the admin enters is immediately what patients get recommended
  const rec = await pat.api.get(`/api/emergency/hospitals?lat=${HYDERABAD.lat}&lng=${HYDERABAD.lng}`);
  assert.equal(rec.body.items[0].name, 'Admin Added Hospital');
  assert.equal(rec.body.items[0].beds.available, 3);
  assert.equal((await admin.api.delete(`/api/admin/hospitals/${c.body._id}`)).status, 200);
  assert.equal((await pat.api.get(`/api/emergency/hospitals?lat=${HYDERABAD.lat}&lng=${HYDERABAD.lng}`)).body.items.length, 0);
  assert.equal((await admin.api.put('/api/admin/hospitals/not-an-id').send({ crowdLevel: 'low' })).status, 400);
});

test('ambulances and blood banks: admin CRUD', async () => {
  const a = await admin.api.post('/api/admin/ambulances').send({ name: 'Edhi Test', provider: 'Edhi', phone: '115', city: 'Hyderabad', ...HYDERABAD });
  assert.equal(a.status, 201);
  assert.equal((await pat.api.get(`/api/emergency/ambulances?lat=${HYDERABAD.lat}&lng=${HYDERABAD.lng}`)).body.items[0].name, 'Edhi Test');
  assert.equal((await admin.api.put(`/api/admin/ambulances/${a.body._id}`).send({ isActive: false })).body.isActive, false);
  assert.equal((await pat.api.get(`/api/emergency/ambulances?lat=${HYDERABAD.lat}&lng=${HYDERABAD.lng}`)).body.items.length, 0);
  assert.equal((await admin.api.delete(`/api/admin/ambulances/${a.body._id}`)).status, 200);

  const b = await admin.api.post('/api/admin/bloodbanks').send({ name: 'Admin Bank', phone: '0221234567', ...HYDERABAD });
  assert.equal(b.status, 201);
  assert.equal(b.body.status, 'approved', 'admin-created banks are approved');
  assert.equal((await admin.api.post('/api/admin/bloodbanks').send({ name: 'Bad Email', email: 'nope', ...HYDERABAD })).status, 400);
  assert.equal((await admin.api.put(`/api/admin/bloodbanks/${b.body._id}`).send({ city: 'Karachi' })).body.city, 'Karachi');
});

test('analytics reflect real activity', async () => {
  const p = await newPatient(ctx, 'stats@test.com');
  await p.api.post('/api/emergency/sos').send({ ...HYDERABAD });
  const bank = await newBloodBank(ctx, 'statbank@test.com', { name: 'Stat Bank', lat: HYDERABAD.lat, lng: HYDERABAD.lng, inventory: { 'A+': 3 } });
  await p.api.post('/api/blood/requests').send({ bloodGroup: 'A+', units: 1, urgency: 'urgent', contactPhone: '03001234567', ...HYDERABAD });
  const a = (await admin.api.get('/api/admin/analytics?days=7')).body;
  assert.ok(a.users.byRole.patient >= 5);
  assert.ok(a.users.byRole.doctor >= 1);
  assert.ok(a.users.registrationsPerDay.length >= 1);
  assert.ok(a.emergencies.sosTotal >= 1);
  assert.ok(a.blood.requestsByGroup['A+'] >= 1);
  assert.equal(typeof a.pendingApprovals.doctors, 'number');
  assert.equal(typeof a.network.hospitals, 'number');
  assert.ok('screeningsByTask' in a.ai && 'riskLevels' in a.ai && 'topFindings' in a.ai);
  assert.equal((await admin.api.get('/api/admin/analytics?days=abc')).status, 200, 'bad days value falls back safely');
});
