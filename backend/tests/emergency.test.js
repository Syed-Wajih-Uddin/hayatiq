import test, { before, after } from 'node:test';
import assert from 'node:assert/strict';
import { bootstrap, newPatient, HYDERABAD } from './helpers.js';

let ctx, p;
const at = (dLat, dLng) => ({ type: 'Point', coordinates: [HYDERABAD.lng + dLng, HYDERABAD.lat + dLat] });

before(async () => {
  ctx = await bootstrap('emergency');
  p = await newPatient(ctx, 'sos@test.com', { name: 'Ali Ahmed' });
  await p.api.put('/api/patient/profile').send({
    bloodGroup: 'B+', allergies: ['Penicillin'], conditions: ['Asthma'],
    emergencyContacts: [{ name: 'Father', phone: '03111234567', email: 'dad@test.com' }, { name: 'Brother', phone: '03221234567' }],
  });
  const H = ctx.models.Hospital;
  await H.create([
    { name: 'Near Good', city: 'Hyderabad', location: at(0.01, 0), hasEmergency: true, departments: ['Emergency', 'Cardiology'], beds: { total: 100, available: 15 }, crowdLevel: 'low' },
    { name: 'Near No ER', city: 'Hyderabad', location: at(0.012, 0), hasEmergency: false, departments: ['Dermatology'], beds: { total: 20, available: 5 }, crowdLevel: 'low' },
    { name: 'Near Crowded Full', city: 'Hyderabad', location: at(0.011, 0), hasEmergency: true, departments: ['Emergency'], beds: { total: 100, available: 0 }, crowdLevel: 'high' },
    { name: 'Far Good', city: 'Hyderabad', location: at(0.27, 0), hasEmergency: true, departments: ['Emergency', 'Cardiology'], beds: { total: 200, available: 30 }, crowdLevel: 'low' },
    { name: 'Inactive', city: 'Hyderabad', location: at(0.005, 0), hasEmergency: true, departments: ['Emergency'], beds: { total: 50, available: 50 }, crowdLevel: 'low', isActive: false },
  ]);
  await ctx.models.Ambulance.create([
    { name: 'Rescue Near', phone: '1122', location: at(0.004, 0.002) },
    { name: 'Edhi Mid', phone: '115', location: at(0.03, 0) },
    { name: 'Offline Van', phone: '999', location: at(0.001, 0), isActive: false },
  ]);
});
after(async () => { await ctx.close(); });

test('hospitals are ranked: close + emergency + beds + low crowd first, inactive hidden', async () => {
  const r = await p.api.get(`/api/emergency/hospitals?lat=${HYDERABAD.lat}&lng=${HYDERABAD.lng}`);
  assert.equal(r.status, 200);
  const names = r.body.items.map((h) => h.name);
  assert.equal(names[0], 'Near Good');
  assert.ok(!names.includes('Inactive'));
  assert.ok(names.indexOf('Near Good') < names.indexOf('Near Crowded Full'));
  assert.ok(names.indexOf('Near Good') < names.indexOf('Near No ER'));
  const top = r.body.items[0];
  assert.equal(top.recommended, true);
  assert.equal(top.rank, 1);
  assert.ok(top.distanceKm > 0.5 && top.distanceKm < 2);
  assert.ok(top.reasons.length >= 4, 'explains why it was recommended');
  assert.ok(top.mapsUrl.includes('google.com/maps'));
  assert.ok(r.body.items.every((h, i, a) => i === 0 || a[i - 1].score >= h.score), 'sorted by score');
});

test('emergency department alone decides between otherwise identical hospitals', async () => {
  const base = { city: 'Hyderabad', location: at(0.02, 0), departments: ['Medicine'], beds: { total: 50, available: 10 }, crowdLevel: 'medium' };
  const [noEr, er] = await ctx.models.Hospital.create([{ ...base, name: 'Twin Without ER', hasEmergency: false }, { ...base, name: 'Twin With ER', hasEmergency: true }]);
  const r = await p.api.get(`/api/emergency/hospitals?lat=${HYDERABAD.lat}&lng=${HYDERABAD.lng}`);
  const names = r.body.items.map((h) => h.name);
  assert.ok(names.indexOf('Twin With ER') < names.indexOf('Twin Without ER'));
  const score = (n) => r.body.items.find((h) => h.name === n).score;
  assert.ok(score('Twin With ER') > score('Twin Without ER'), 'the emergency department must raise the score');
  await ctx.models.Hospital.deleteMany({ _id: { $in: [er._id, noEr._id] } });
});

test('each ranking factor matters on its own (beds, crowd, distance, department)', async () => {
  const base = { city: 'Hyderabad', location: at(0.02, 0), hasEmergency: true, departments: ['Medicine'], beds: { total: 50, available: 10 }, crowdLevel: 'medium' };
  const pairs = {
    beds: [{ ...base, name: 'Beds Empty', beds: { total: 50, available: 0 } }, { ...base, name: 'Beds Free', beds: { total: 50, available: 10 } }],
    crowd: [{ ...base, name: 'Crowd High', crowdLevel: 'high' }, { ...base, name: 'Crowd Low', crowdLevel: 'low' }],
    distance: [{ ...base, name: 'Dist Far', location: at(0.09, 0) }, { ...base, name: 'Dist Near', location: at(0.021, 0) }],
  };
  const created = [];
  for (const docs of Object.values(pairs)) created.push(...(await ctx.models.Hospital.create(docs)));
  const r = await p.api.get(`/api/emergency/hospitals?lat=${HYDERABAD.lat}&lng=${HYDERABAD.lng}&limit=20`);
  const score = (n) => r.body.items.find((h) => h.name === n).score;
  assert.ok(score('Beds Free') > score('Beds Empty'), 'free beds raise the score');
  assert.ok(score('Crowd Low') > score('Crowd High'), 'a calmer hospital scores higher');
  assert.ok(score('Dist Near') > score('Dist Far'), 'closer scores higher');
  const d = await p.api.get(`/api/emergency/hospitals?lat=${HYDERABAD.lat}&lng=${HYDERABAD.lng}&department=Cardiology&limit=20`);
  await ctx.models.Hospital.updateOne({ _id: created.find((h) => h.name === 'Beds Free')._id }, { departments: ['Cardiology'] });
  const d2 = await p.api.get(`/api/emergency/hospitals?lat=${HYDERABAD.lat}&lng=${HYDERABAD.lng}&department=Cardiology&limit=20`);
  const sc = (res, n) => res.body.items.find((h) => h.name === n).score;
  assert.ok(sc(d2, 'Beds Free') > sc(d, 'Beds Free'), 'having the requested department raises the score');
  await ctx.models.Hospital.deleteMany({ _id: { $in: created.map((h) => h._id) } });
});

test('department filter prefers hospitals that have it', async () => {
  const r = await p.api.get(`/api/emergency/hospitals?lat=${HYDERABAD.lat}&lng=${HYDERABAD.lng}&department=Dermatology&maxKm=50`);
  const rank = (n) => r.body.items.findIndex((h) => h.name === n);
  assert.ok(rank('Near No ER') < rank('Near Crowded Full'), 'derm clinic beats a crowded full ER for a skin problem');
});

test('distance limit and automatic widening', async () => {
  const near = await p.api.get(`/api/emergency/hospitals?lat=${HYDERABAD.lat}&lng=${HYDERABAD.lng}&maxKm=10`);
  assert.ok(!near.body.items.some((h) => h.name === 'Far Good'), '30 km away is outside a 10 km search');
  const karachi = await p.api.get('/api/emergency/hospitals?lat=24.86&lng=67.0&maxKm=50');
  assert.equal(karachi.status, 200);
  assert.ok(karachi.body.items.length > 0 && karachi.body.widened === true, 'nothing within 50 km, so the search widens');
  const nowhere = await p.api.get('/api/emergency/hospitals?lat=-40&lng=100');
  assert.equal(nowhere.body.items.length, 0);
});

test('ambulances: nearest first, inactive hidden', async () => {
  const r = await p.api.get(`/api/emergency/ambulances?lat=${HYDERABAD.lat}&lng=${HYDERABAD.lng}`);
  assert.equal(r.status, 200);
  assert.deepEqual(r.body.items.map((a) => a.name), ['Rescue Near', 'Edhi Mid']);
  assert.equal(r.body.items[0].phone, '1122');
});

test('location validation', async () => {
  assert.equal((await p.api.get('/api/emergency/hospitals?lat=abc&lng=68')).status, 400);
  assert.equal((await p.api.get('/api/emergency/hospitals?lat=95&lng=68')).status, 400);
  assert.equal((await p.api.get('/api/emergency/hospitals')).status, 400);
  assert.equal((await p.api.post('/api/emergency/sos').send({ lat: 999, lng: 1 })).status, 400);
});

test('SOS: returns help, emails contacts a map link, stores the event', async () => {
  const mails = ctx.outbox.length;
  const r = await p.api.post('/api/emergency/sos').send({ lat: HYDERABAD.lat, lng: HYDERABAD.lng, note: 'Chest pain' });
  assert.equal(r.status, 201, JSON.stringify(r.body));
  assert.equal(r.body.hospitals[0].name, 'Near Good');
  assert.equal(r.body.ambulances[0].name, 'Rescue Near');
  assert.deepEqual(r.body.nationalNumbers.map((n) => n.number), ['1122', '115', '1020']);
  assert.equal(r.body.contacts.length, 2);
  assert.equal(r.body.contactsEmailed, 1, 'only the contact that has an email is emailed');
  assert.equal(r.body.medicalInfo.bloodGroup, 'B+');
  assert.deepEqual(r.body.medicalInfo.allergies, ['Penicillin']);
  assert.equal(ctx.outbox.length, mails + 1);
  const mail = ctx.outbox.at(-1);
  assert.equal(mail.to, 'dad@test.com');
  assert.ok(mail.text.includes('google.com/maps?q='), 'email contains the location link');
  assert.ok(mail.text.includes('Penicillin') && mail.text.includes('B+'));
  const ev = await ctx.models.SosEvent.findOne({ patient: p.id });
  assert.equal(ev.topHospital, 'Near Good');
  assert.equal(ev.contactsNotified, 1);
});

test('SOS works for a patient with no contacts and no hospitals nearby', async () => {
  const q = await newPatient(ctx, 'sos2@test.com');
  const r = await q.api.post('/api/emergency/sos').send({ lat: -40, lng: 100 });
  assert.equal(r.status, 201);
  assert.equal(r.body.contactsEmailed, 0);
  assert.deepEqual(r.body.hospitals, []);
  assert.equal(r.body.nationalNumbers.length, 3, 'national numbers are always returned');
});
