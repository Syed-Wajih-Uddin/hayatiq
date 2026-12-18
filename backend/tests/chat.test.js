import test, { before, after } from 'node:test';
import assert from 'node:assert/strict';
import { bootstrap, newPatient, newDoctor, newAdmin, ndjson, events } from './helpers.js';

let ctx, doc, doc2, pat, other, admin, chatAppt, videoAppt;
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const soon = (days = 3) => new Date(Date.now() + days * 864e5);

async function book(mode, patient = pat, doctor = doc, days = 3) {
  const a = await ctx.models.Appointment.create({ patient: patient.id, doctor: doctor.id, startAt: soon(days), mode, reason: 'Fever and rash for 3 days', status: 'pending' });
  return a._id.toString();
}
const accept = (id, who = doc) => who.api.patch(`/api/appointments/${id}/status`).send({ status: 'accepted' });

before(async () => {
  ctx = await bootstrap('chat');
  doc = await newDoctor(ctx, 'chatdoc@test.com', { name: 'Dr. Chat' });
  doc2 = await newDoctor(ctx, 'chatdoc2@test.com', { name: 'Dr. Other' });
  pat = await newPatient(ctx, 'chatpat@test.com', { name: 'Chat Patient' });
  other = await newPatient(ctx, 'chatother@test.com', { name: 'Other Patient' });
  admin = await newAdmin(ctx);
  await pat.api.put('/api/patient/profile').send({ gender: 'female', dob: '1995-01-01', allergies: ['Penicillin'], conditions: ['Asthma'] });
  chatAppt = await book('chat');
});
after(async () => { await ctx.close(); });

test('chat is closed until the doctor accepts', async () => {
  const g = await pat.api.get(`/api/appointments/${chatAppt}/messages`);
  assert.equal(g.status, 403); assert.equal(g.body.code, 'CHAT_CLOSED');
  const p = await pat.api.post(`/api/appointments/${chatAppt}/messages`).send({ text: 'Hello?' });
  assert.equal(p.status, 403); assert.equal(p.body.code, 'CHAT_CLOSED');
  assert.equal((await doc.api.post(`/api/appointments/${chatAppt}/messages`).send({ text: 'Hi' })).status, 403);
  assert.equal((await accept(chatAppt)).status, 200);
});

test('patient and doctor can talk; read receipts and unread counts work', async () => {
  const id = chatAppt;
  const send = await pat.api.post(`/api/appointments/${id}/messages`).send({ text: '  Hello doctor, I have a fever  ' });
  assert.equal(send.status, 201);
  assert.equal(send.body.text, 'Hello doctor, I have a fever', 'text is trimmed');
  assert.equal(send.body.mine, true);

  assert.equal((await doc.api.get('/api/appointments/unread-counts')).body.counts[id], 1);
  assert.equal((await pat.api.get('/api/appointments/unread-counts')).body.counts[id], undefined, 'own messages are not unread');

  const docView = await doc.api.get(`/api/appointments/${id}/messages`);
  assert.equal(docView.status, 200);
  assert.equal(docView.body.messages.length, 1);
  assert.equal(docView.body.messages[0].mine, false);
  assert.equal(docView.body.messages[0].senderRole, 'patient');
  assert.equal(docView.body.canSend, true);
  assert.equal((await doc.api.get('/api/appointments/unread-counts')).body.counts[id], undefined, 'reading clears the count');

  await doc.api.post(`/api/appointments/${id}/messages`).send({ text: 'How high is the temperature?' });
  assert.equal((await pat.api.get('/api/appointments/unread-counts')).body.counts[id], 1);
  const patView = await pat.api.get(`/api/appointments/${id}/messages`);
  assert.deepEqual(patView.body.messages.map((m) => [m.mine, m.text]), [[true, 'Hello doctor, I have a fever'], [false, 'How high is the temperature?']], 'oldest first');
  assert.ok(patView.body.messages[0].readAt, "the doctor has read the patient's message");
  const docAgain = await doc.api.get(`/api/appointments/${id}/messages`);
  assert.ok(docAgain.body.messages.find((m) => m.mine).readAt, "the patient has now read the doctor's reply");
});

test('message validation', async () => {
  const url = `/api/appointments/${chatAppt}/messages`;
  assert.equal((await pat.api.post(url).send({ text: '' })).status, 400);
  assert.equal((await pat.api.post(url).send({ text: '    ' })).status, 400);
  assert.equal((await pat.api.post(url).send({ text: 'a'.repeat(2001) })).status, 400);
  assert.equal((await pat.api.post(url).send({})).status, 400);
  assert.equal((await pat.api.post(url).send({ text: { $gt: '' } })).status, 400);
  assert.equal((await pat.api.post(url).send({ text: 'a'.repeat(2000) })).status, 201);
  assert.equal((await pat.api.get('/api/appointments/not-an-id/messages')).status, 400);
});

test('outsiders cannot read, write or summarise', async () => {
  const url = `/api/appointments/${chatAppt}/messages`;
  for (const who of [other, doc2, admin]) {
    assert.equal((await who.api.get(url)).status, 404);
    assert.equal((await who.api.post(url).send({ text: 'spy' })).status, 404);
  }
  assert.equal((await doc2.api.post(`/api/appointments/${chatAppt}/summary`)).status, 404);
  assert.equal((await ctx.req.get(url)).status, 401);
  assert.equal(await ctx.models.Message.countDocuments({ text: 'spy' }), 0);
});

test('only one notification per two minutes per conversation', async () => {
  await sleep(150);
  const notes = (await doc.api.get('/api/notifications')).body.items.filter((n) => n.type === 'chat_message');
  assert.equal(notes.length, 1, 'several messages, one notification');
  assert.match(notes[0].title, /Chat Patient/);
  assert.equal(String(notes[0].data.appointmentId), chatAppt);
});

test('AI drafts a consultation note from the chat (doctor only)', async () => {
  assert.equal((await pat.api.post(`/api/appointments/${chatAppt}/summary`)).status, 403, 'patients cannot request it');
  const r = await ndjson(doc.api.post(`/api/appointments/${chatAppt}/summary`));
  assert.equal(r.status, 200);
  assert.equal(events(r).filter((e) => e.type === 'token').map((e) => e.text).join(''), 'Draft note.');
  const sent = ctx.mock.state.last['/consultation/summary'];
  assert.equal(sent.reason, 'Fever and rash for 3 days');
  assert.deepEqual(sent.patient.allergies, ['Penicillin']);
  assert.equal(sent.patient.gender, 'female');
  assert.ok(sent.transcript.length >= 3);
  assert.deepEqual(sent.transcript.slice(0, 2).map((t) => t.from), ['patient', 'doctor'], 'transcript is labelled and in order');
  assert.ok(!JSON.stringify(sent).includes('@test.com'), 'no e-mail addresses reach the AI');

  const empty = await book('chat', pat, doc, 4);
  await accept(empty);
  const none = await doc.api.post(`/api/appointments/${empty}/summary`);
  assert.equal(none.status, 400); assert.equal(none.body.code, 'NO_MESSAGES');
  const pending = await book('chat', pat, doc, 5);
  assert.equal((await doc.api.post(`/api/appointments/${pending}/summary`)).status, 403);
});

test('completed visits keep the chat readable but not writable', async () => {
  const done = await doc.api.patch(`/api/appointments/${chatAppt}/status`).send({ status: 'completed', doctorNote: 'Viral fever.' });
  assert.equal(done.status, 200);
  const g = await pat.api.get(`/api/appointments/${chatAppt}/messages`);
  assert.equal(g.status, 200);
  assert.equal(g.body.canSend, false);
  assert.ok(g.body.messages.length >= 3);
  const p = await pat.api.post(`/api/appointments/${chatAppt}/messages`).send({ text: 'One more thing' });
  assert.equal(p.status, 403);
  assert.match(p.body.message, /read-only/);
  assert.equal((await ndjson(doc.api.post(`/api/appointments/${chatAppt}/summary`))).status, 200, 'the doctor can still draft the note after the visit');
});

test('video visits get a private join link only while accepted', async () => {
  videoAppt = await book('video', pat, doc, 6);
  const chatOnly = await book('chat', pat, doc, 7);
  const find = async (who, id) => (await who.api.get('/api/appointments')).body.items.find((a) => a._id === id);

  assert.equal((await find(pat, videoAppt)).videoUrl, undefined, 'no link while pending');
  assert.equal((await accept(videoAppt)).status, 200);
  assert.equal((await accept(chatOnly)).status, 200);

  const mine = await find(pat, videoAppt), theirs = await find(doc, videoAppt);
  assert.match(mine.videoUrl, /^https:\/\/meet\.jit\.si\/HayatIQ-[A-Za-z0-9_-]{12}$/);
  assert.equal(mine.videoUrl, theirs.videoUrl, 'both sides join the same room');
  assert.equal(mine.videoRoom, undefined, 'the raw room name is not exposed');
  assert.equal((await find(pat, chatOnly)).videoUrl, undefined, 'chat visits have no video link');
  assert.equal((await other.api.get('/api/appointments')).body.items.length, 0, "other patients cannot see it");

  const second = await book('video', pat, doc, 8);
  await accept(second);
  assert.notEqual((await find(pat, second)).videoUrl, mine.videoUrl, 'every visit has its own room');

  await doc.api.patch(`/api/appointments/${videoAppt}/status`).send({ status: 'completed' });
  assert.equal((await find(pat, videoAppt)).videoUrl, undefined, 'link disappears after the visit');
  await pat.api.patch(`/api/appointments/${second}/status`).send({ status: 'cancelled' });
  assert.equal((await find(pat, second)).videoUrl, undefined, 'and after cancelling');
});
