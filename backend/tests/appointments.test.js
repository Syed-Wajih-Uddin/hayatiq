import test, { before, after } from 'node:test';
import assert from 'node:assert/strict';
import { bootstrap, newPatient, newDoctor, ndjson, events, nextWeekday, JPEG } from './helpers.js';

let ctx, doc, doc2, pendingDoc, pat, pat2, monday, tuesday, slots, apptId;
const MON = [{ day: 1, start: '10:00', end: '12:00', slotMinutes: 30 }];
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

before(async () => {
  ctx = await bootstrap('appointments');
  doc = await newDoctor(ctx, 'doc@test.com', { name: 'Dr. Skin', specialty: 'Dermatology', availability: MON });
  doc2 = await newDoctor(ctx, 'doc2@test.com', { name: 'Dr. Heart', specialty: 'Cardiology', availability: MON });
  pendingDoc = await newDoctor(ctx, 'pend@test.com', { name: 'Dr. Pending', approved: false, availability: MON });
  pat = await newPatient(ctx, 'p1@test.com', { name: 'Patient One' });
  pat2 = await newPatient(ctx, 'p2@test.com', { name: 'Patient Two' });
  monday = nextWeekday(1);
  tuesday = nextWeekday(2);
});
after(async () => { await ctx.close(); });

test('doctor directory: only verified doctors, filters work, no secrets leak', async () => {
  const all = await pat.api.get('/api/doctors');
  assert.equal(all.status, 200);
  assert.deepEqual(all.body.items.map((d) => d.name).sort(), ['Dr. Heart', 'Dr. Skin']);
  const txt = JSON.stringify(all.body);
  for (const k of ['passwordHash', 'email', 'licenseNo', 'verification']) assert.ok(!txt.includes(k), `${k} must not be public`);
  assert.equal((await pat.api.get('/api/doctors?specialty=dermatology')).body.items.length, 1);
  assert.equal((await pat.api.get('/api/doctors?q=heart')).body.items[0].name, 'Dr. Heart');
  assert.equal((await pat.api.get('/api/doctors?q=(')).status, 200, 'regex characters in search are escaped');
  assert.deepEqual((await pat.api.get('/api/doctors/specialties')).body.items, ['Cardiology', 'Dermatology']);
  assert.equal((await pat.api.get(`/api/doctors/${pendingDoc.id}`)).status, 404);
  const one = await pat.api.get(`/api/doctors/${doc.id}`);
  assert.equal(one.body.specialty, 'Dermatology');
  assert.equal(one.body.id, doc.id);
  assert.equal((await ctx.req.get('/api/doctors')).status, 401);
});

test('slots follow the doctor schedule in Pakistan time', async () => {
  const r = await pat.api.get(`/api/doctors/${doc.id}/slots?date=${monday}`);
  assert.equal(r.status, 200);
  slots = r.body.slots;
  assert.equal(slots.length, 4);
  assert.equal(new Date(slots[0].startAt).toISOString(), `${monday}T05:00:00.000Z`, '10:00 PKT = 05:00 UTC');
  assert.ok(slots.every((s) => s.available));
  assert.equal((await pat.api.get(`/api/doctors/${doc.id}/slots?date=${tuesday}`)).body.slots.length, 0, 'not working on Tuesday');
  assert.equal((await pat.api.get(`/api/doctors/${doc.id}/slots?date=bad`)).status, 400);
  assert.equal((await pat.api.get(`/api/doctors/${pendingDoc.id}/slots?date=${monday}`)).status, 404);
});

test('booking: valid slot works; invalid, past and unverified are refused', async () => {
  const bad1 = await pat.api.post('/api/appointments').send({ doctorId: doc.id, startAt: `${monday}T05:10:00.000Z` });
  assert.equal(bad1.status, 400); assert.equal(bad1.body.code, 'BAD_SLOT');
  assert.equal((await pat.api.post('/api/appointments').send({ doctorId: doc.id, startAt: `${tuesday}T05:00:00.000Z` })).status, 400);
  assert.equal((await pat.api.post('/api/appointments').send({ doctorId: doc.id, startAt: '2020-01-06T05:00:00.000Z' })).status, 400, 'past');
  assert.equal((await pat.api.post('/api/appointments').send({ doctorId: pendingDoc.id, startAt: slots[0].startAt })).status, 404);
  assert.equal((await pat.api.post('/api/appointments').send({ doctorId: 'nope', startAt: slots[0].startAt })).status, 400);
  assert.equal((await doc.api.post('/api/appointments').send({ doctorId: doc2.id, startAt: slots[0].startAt })).status, 403, 'doctors do not book');

  const ok = await pat.api.post('/api/appointments').send({ doctorId: doc.id, startAt: slots[0].startAt, mode: 'chat', reason: 'Skin rash' });
  assert.equal(ok.status, 201, JSON.stringify(ok.body));
  assert.equal(ok.body.status, 'pending');
  apptId = ok.body._id;
  await sleep(100);
  const notes = (await doc.api.get('/api/notifications')).body.items;
  assert.ok(notes.some((n) => n.type === 'appointment_request' && n.body.includes('Patient One')));
});

test('double booking is impossible, even when two patients click at once', async () => {
  const again = await pat2.api.post('/api/appointments').send({ doctorId: doc.id, startAt: slots[0].startAt });
  assert.equal(again.status, 409);
  assert.equal(again.body.code, 'SLOT_TAKEN');
  const view = (await pat2.api.get(`/api/doctors/${doc.id}/slots?date=${monday}`)).body.slots;
  assert.equal(view[0].available, false);
  assert.equal(view[1].available, true);
  const [a, b] = await Promise.all([
    pat.api.post('/api/appointments').send({ doctorId: doc2.id, startAt: slots[1].startAt }),
    pat2.api.post('/api/appointments').send({ doctorId: doc2.id, startAt: slots[1].startAt }),
  ]);
  assert.deepEqual([a.status, b.status].sort(), [201, 409], 'exactly one wins the race');
});

test('listing: patient and doctor see the appointment with the right people', async () => {
  const mine = (await pat.api.get('/api/appointments')).body.items;
  assert.ok(mine.some((a) => a._id === apptId && a.doctor.name === 'Dr. Skin' && a.doctor.doctor.specialty === 'Dermatology'));
  const theirs = (await doc.api.get('/api/appointments?status=pending')).body.items;
  assert.equal(theirs.length, 1);
  assert.equal(theirs[0].patient.name, 'Patient One');
  assert.equal(theirs[0].patient._id, pat.id);
  assert.ok(!JSON.stringify(theirs).includes('passwordHash'));
  assert.equal((await pat2.api.get('/api/appointments')).body.items.every((a) => a.patient.name === 'Patient Two'), true, 'patients only see their own');
});

test('privacy: doctor cannot see the patient before accepting', async () => {
  assert.equal((await doc.api.get(`/api/doctor/patients/${pat.id}/record`)).status, 403);
  assert.equal((await doc.api.get('/api/doctor/patients')).body.items.length, 0);
});

test('status rules: only valid transitions by the right person', async () => {
  const set = (who, status, extra = {}) => who.api.patch(`/api/appointments/${apptId}/status`).send({ status, ...extra });
  assert.equal((await set(pat, 'accepted')).status, 400, 'patients cannot accept');
  assert.equal((await set(pat2, 'cancelled')).status, 403, 'not their appointment');
  assert.equal((await set(doc2, 'accepted')).status, 403, 'another doctor');
  assert.equal((await set(doc, 'completed')).status, 400, 'cannot complete before accepting');
  const acc = await set(doc, 'accepted');
  assert.equal(acc.status, 200);
  assert.equal(acc.body.status, 'accepted');
  await sleep(100);
  assert.ok((await pat.api.get('/api/notifications')).body.items.some((n) => n.type === 'appointment_update' && n.title === 'Appointment accepted'));
  assert.equal((await set(doc, 'accepted')).status, 400, 'already accepted');
});

test('after accepting, the doctor can see the patient record, AI summary and files', async () => {
  await pat.api.put('/api/patient/profile').send({ gender: 'male', bloodGroup: 'O+', allergies: ['Latex'], dob: '1990-03-03' });
  const shot = await pat.api.post('/api/ai/screen/skin').attach('file', JPEG, { filename: 'a.jpg', contentType: 'image/jpeg' });
  assert.equal(shot.status, 201);
  const rec = await doc.api.get(`/api/doctor/patients/${pat.id}/record`);
  assert.equal(rec.status, 200);
  assert.equal(rec.body.patient.patient.bloodGroup, 'O+');
  assert.deepEqual(rec.body.patient.patient.allergies, ['Latex']);
  assert.equal(rec.body.predictions.length, 1);
  assert.ok(rec.body.predictions[0].imageUrl);
  assert.ok(!JSON.stringify(rec.body).includes('passwordHash'));
  assert.equal((await doc2.api.get(`/api/doctor/patients/${pat.id}/record`)).status, 403, 'a different doctor has no access');
  assert.equal((await doc.api.get(`/api/doctor/patients/${pat2.id}/record`)).status, 403, 'a different patient');
  assert.equal((await doc.api.get(shot.body.imageUrl)).status, 200, 'treating doctor can open the photo');
  assert.equal((await doc2.api.get(shot.body.imageUrl)).status, 403);

  const sum = await ndjson(doc.api.post(`/api/doctor/patients/${pat.id}/summary`).send({ recentIssue: 'itchy rash' }));
  assert.equal(sum.status, 200);
  assert.equal(events(sum).filter((e) => e.type === 'token').map((e) => e.text).join(''), 'Patient summary.');
  const sent = ctx.mock.state.last['/doctor/summary'];
  assert.deepEqual(sent.patient.allergies, ['Latex']);
  assert.equal(sent.recentIssueReportedByPatient, 'itchy rash');
  assert.equal(sent.recentAiScreenings.length, 1);
  assert.ok(!JSON.stringify(sent).includes('@test.com'), 'no email addresses are sent to the AI');

  const list = (await doc.api.get('/api/doctor/patients')).body.items;
  assert.equal(list.length, 1);
  assert.equal(list[0].name, 'Patient One');
  const stats = (await doc.api.get('/api/doctor/stats')).body;
  assert.equal(stats.totalPatients, 1);
});

test('completing a visit stores the note and turns the prescription into medicine reminders', async () => {
  const rx = [{ medicine: 'Cetirizine', dose: '10 mg', timesPerDay: 2, days: 5, instructions: 'after meals' }, { medicine: 'Moisturiser', timesPerDay: 1, days: 14 }];
  assert.equal((await doc.api.patch(`/api/appointments/${apptId}/status`).send({ status: 'completed', prescription: [{ medicine: 'X', timesPerDay: 9 }] })).status, 400);
  const done = await doc.api.patch(`/api/appointments/${apptId}/status`).send({ status: 'completed', doctorNote: 'Allergic dermatitis. Review in 1 week.', prescription: rx });
  assert.equal(done.status, 200, JSON.stringify(done.body));
  const meds = (await pat.api.get('/api/patient/medications')).body.items;
  const cet = meds.find((m) => m.name === 'Cetirizine');
  assert.ok(cet, 'prescribed medicine appears for the patient');
  assert.equal(cet.source, 'prescription');
  assert.deepEqual(cet.times, ['08:00', '20:00']);
  assert.equal(cet.dose, '10 mg');
  assert.ok(new Date(cet.endDate) > new Date(Date.now() + 4 * 864e5), 'lasts about 5 days');
  assert.deepEqual(meds.find((m) => m.name === 'Moisturiser').times, ['08:00']);
  const a = (await pat.api.get('/api/appointments')).body.items.find((x) => x._id === apptId);
  assert.equal(a.status, 'completed');
  assert.equal(a.doctorNote, 'Allergic dermatitis. Review in 1 week.');
  assert.equal(a.prescription.length, 2);
  const tl = (await pat.api.get('/api/patient/timeline')).body.items;
  assert.ok(tl.some((i) => i.type === 'appointment' && i.title.includes('Consultation')));
});

test('rating: only completed visits, once, updates the doctor average', async () => {
  assert.equal((await pat2.api.post(`/api/appointments/${apptId}/rate`).send({ rating: 5 })).status, 404, "someone else's visit");
  assert.equal((await pat.api.post(`/api/appointments/${apptId}/rate`).send({ rating: 6 })).status, 400);
  assert.equal((await pat.api.post(`/api/appointments/${apptId}/rate`).send({ rating: 4 })).status, 200);
  assert.equal((await pat.api.post(`/api/appointments/${apptId}/rate`).send({ rating: 5 })).status, 400, 'already rated');
  const d = (await pat.api.get(`/api/doctors/${doc.id}`)).body;
  assert.equal(d.ratingAvg, 4);
  assert.equal(d.ratingCount, 1);
});

test('cancelling frees the slot; rejecting stores the reason', async () => {
  const slot = slots[2].startAt;
  const a = await pat.api.post('/api/appointments').send({ doctorId: doc.id, startAt: slot });
  assert.equal(a.status, 201);
  assert.equal((await pat.api.patch(`/api/appointments/${a.body._id}/status`).send({ status: 'cancelled' })).status, 200);
  const b = await pat2.api.post('/api/appointments').send({ doctorId: doc.id, startAt: slot });
  assert.equal(b.status, 201, 'slot is bookable again after cancelling');
  const rej = await doc.api.patch(`/api/appointments/${b.body._id}/status`).send({ status: 'rejected', rejectReason: 'On leave that day' });
  assert.equal(rej.status, 200);
  const view = (await pat2.api.get('/api/appointments')).body.items.find((x) => x._id === b.body._id);
  assert.equal(view.rejectReason, 'On leave that day');
  assert.equal((await pat.api.patch(`/api/appointments/${a.body._id}/status`).send({ status: 'cancelled' })).status, 400, 'already cancelled');
});

test('doctors can edit their own profile and availability', async () => {
  const bad = await doc.api.put('/api/doctor/profile').send({ availability: [{ day: 1, start: '14:00', end: '10:00', slotMinutes: 20 }] });
  assert.equal(bad.status, 400, 'start must be before end');
  assert.equal((await doc.api.put('/api/doctor/profile').send({ availability: [{ day: 9, start: '10:00', end: '12:00' }] })).status, 400);
  const ok = await doc.api.put('/api/doctor/profile').send({ bio: 'Skin specialist', fee: 2000, availability: [{ day: 2, start: '09:00', end: '10:00', slotMinutes: 20 }] });
  assert.equal(ok.status, 200);
  assert.equal((await pat.api.get(`/api/doctors/${doc.id}/slots?date=${tuesday}`)).body.slots.length, 3, 'new schedule is live immediately');
  assert.equal((await pat.api.get(`/api/doctors/${doc.id}/slots?date=${monday}`)).body.slots.length, 0);
  const pub = (await pat.api.get(`/api/doctors/${doc.id}`)).body;
  assert.equal(pub.fee, 2000);
  assert.equal((await pat.api.put('/api/doctor/profile').send({ fee: 1 })).status, 403);
});
