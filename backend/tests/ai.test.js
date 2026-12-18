import test, { before, after } from 'node:test';
import assert from 'node:assert/strict';
import { bootstrap, newPatient, newDoctor, ndjson, events, JPEG, PDF } from './helpers.js';

let ctx, p, other;
before(async () => {
  ctx = await bootstrap('ai');
  p = await newPatient(ctx, 'ai@test.com');
  await p.api.put('/api/patient/profile').send({ gender: 'female', dob: '1990-01-01', allergies: ['Penicillin'], conditions: ['Diabetes'] });
  other = await newPatient(ctx, 'ai-other@test.com');
});
after(async () => { await ctx.close(); });

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
async function until(fn, ms = 2000) { const t = Date.now(); while (Date.now() - t < ms) { const v = await fn(); if (v) return v; await sleep(25); } return null; }

test('image screening: upload, AI result is stored, files are served only to the owner', async () => {
  const r = await p.api.post('/api/ai/screen/skin').attach('file', JPEG, { filename: 'mole.jpg', contentType: 'image/jpeg' });
  assert.equal(r.status, 201, JSON.stringify(r.body));
  assert.equal(r.body.prediction.label, 'mel');
  assert.equal(r.body.risk_level, 'high');
  assert.ok(r.body.imageUrl.startsWith('/api/files/images/'));
  assert.ok(r.body.heatmapUrl.startsWith('/api/files/heatmaps/'));
  assert.ok(ctx.mock.state.calls.includes('/predict/skin'));

  const img = await p.api.get(r.body.imageUrl);
  assert.equal(img.status, 200);
  assert.match(img.headers['content-type'], /image\/jpeg/);
  const heat = await p.api.get(r.body.heatmapUrl);
  assert.equal(heat.status, 200);
  assert.match(heat.headers['content-type'], /image\/png/);
  assert.equal((await ctx.req.get(r.body.imageUrl)).status, 401, 'no token');
  assert.equal((await other.api.get(r.body.imageUrl)).status, 403, 'another patient');
  assert.equal((await p.api.get('/api/files/images/..%2F..%2Fetc%2Fpasswd')).status, 404);
  assert.equal((await p.api.get('/api/files/images/nonexistent.jpg')).status, 404);

  const hist = await p.api.get('/api/ai/predictions?task=skin');
  assert.equal(hist.body.items.length, 1);
  assert.equal(hist.body.items[0].labelName, 'Melanoma');
  const one = await p.api.get(`/api/ai/predictions/${hist.body.items[0]._id}`);
  assert.equal(one.status, 200);
  assert.equal((await other.api.get(`/api/ai/predictions/${hist.body.items[0]._id}`)).status, 404);
  const tl = (await p.api.get('/api/patient/timeline')).body.items;
  assert.ok(tl.some((i) => i.type === 'ai_screening' && i.risk === 'high'), 'screening appears in the health timeline');
});

test('image screening: bad uploads are rejected', async () => {
  const text = await p.api.post('/api/ai/screen/skin').attach('file', Buffer.from('this is not an image at all'), { filename: 'x.jpg', contentType: 'image/jpeg' });
  assert.equal(text.status, 400, 'a text file pretending to be a JPEG');
  const pdf = await p.api.post('/api/ai/screen/skin').attach('file', PDF, { filename: 'x.pdf', contentType: 'application/pdf' });
  assert.equal(pdf.status, 400, 'PDF is not an image');
  const exe = await p.api.post('/api/ai/screen/skin').attach('file', Buffer.from('MZ'), { filename: 'x.exe', contentType: 'application/octet-stream' });
  assert.equal(exe.status, 400);
  assert.equal((await p.api.post('/api/ai/screen/skin')).status, 400, 'no file');
  assert.equal((await p.api.post('/api/ai/screen/liver').attach('file', JPEG, { filename: 'a.jpg', contentType: 'image/jpeg' })).status, 400, 'unknown task');
  const big = Buffer.concat([JPEG, Buffer.alloc(11 * 1024 * 1024)]);
  assert.equal((await p.api.post('/api/ai/screen/skin').attach('file', big, { filename: 'big.jpg', contentType: 'image/jpeg' })).status, 413);
});

test('lab report: upload -> findings -> streamed explanation is cached', async () => {
  const r = await p.api.post('/api/ai/reports').field('title', 'CBC Dec').attach('file', PDF, { filename: 'cbc.pdf', contentType: 'application/pdf' });
  assert.equal(r.status, 201, JSON.stringify(r.body));
  assert.equal(r.body.findings.length, 2);
  assert.equal(r.body.title, 'CBC Dec');
  assert.equal(ctx.mock.state.last['/report/analyze'].bytes > 0, true);
  const id = r.body._id;
  assert.equal((await p.api.get(`/api/files/reports/${r.body.file}`)).status, 200);
  assert.equal((await other.api.get(`/api/files/reports/${r.body.file}`)).status, 403);

  const before = ctx.mock.state.calls.filter((c) => c === '/report/explain').length;
  const ex = await ndjson(p.api.post(`/api/ai/reports/${id}/explain`));
  assert.equal(ex.status, 200);
  assert.match(ex.headers['content-type'], /ndjson/);
  const ev = events(ex);
  assert.equal(ev.filter((e) => e.type === 'token').map((e) => e.text).join(''), 'Your hemoglobin is low.');
  assert.equal(ev.at(-1).type, 'done');
  assert.ok(ctx.mock.state.last['/report/explain'].profile.allergies.includes('Penicillin'), 'patient profile is passed to the AI');
  const saved = await until(async () => (await p.api.get(`/api/ai/reports/${id}`)).body.explanation);
  assert.equal(saved, 'Your hemoglobin is low.');
  const again = events(await ndjson(p.api.post(`/api/ai/reports/${id}/explain`)));
  assert.equal(again.find((e) => e.type === 'token').text, 'Your hemoglobin is low.');
  assert.equal(ctx.mock.state.calls.filter((c) => c === '/report/explain').length, before + 1, 'second call served from cache');
  assert.equal((await other.api.post(`/api/ai/reports/${id}/explain`)).status, 404);
  assert.ok((await p.api.get('/api/ai/reports')).body.items.length >= 1);
});

test('risk models are proxied and stored', async () => {
  const d = await p.api.post('/api/ai/risk/diabetes').send({ Glucose: 150, BMI: 31, Age: 40 });
  assert.equal(d.status, 200);
  assert.equal(d.body.risk_level, 'high');
  assert.deepEqual(ctx.mock.state.last['/risk/diabetes'], { Glucose: 150, BMI: 31, Age: 40 });
  assert.equal((await p.api.post('/api/ai/risk/cancer').send({})).status, 400);
  const h = await p.api.get('/api/ai/predictions?task=diabetes');
  assert.equal(h.body.items.length, 1);
});

test('assistant: normal chat streams tokens and passes the patient profile', async () => {
  const r = await ndjson(p.api.post('/api/ai/chat').send({ messages: [{ role: 'user', content: 'I have a fever' }] }));
  assert.equal(r.status, 200);
  const ev = events(r);
  assert.equal(ev.filter((e) => e.type === 'token').map((e) => e.text).join(''), 'Rest and drink fluids.');
  assert.equal(ev.find((e) => e.type === 'sources').sources[0], 'fever.md');
  const sent = ctx.mock.state.last['/assistant/chat'];
  assert.deepEqual(sent.profile.allergies, ['Penicillin']);
  assert.equal(sent.profile.gender, 'female');
  assert.ok(sent.profile.age >= 30);
  const log = await until(() => ctx.models.ChatLog.findOne({ userMessage: 'I have a fever' }));
  assert.ok(log, 'chat exchange is logged');
  assert.equal(log.reply, 'Rest and drink fluids.');
});

test('assistant: client cannot spoof the profile; red flags are surfaced and logged', async () => {
  await ndjson(p.api.post('/api/ai/chat').send({ messages: [{ role: 'user', content: 'hello' }], profile: { allergies: ['FAKE'] } }));
  assert.ok(!JSON.stringify(ctx.mock.state.last['/assistant/chat'].profile).includes('FAKE'), 'profile comes from the database only');
  const r = await ndjson(p.api.post('/api/ai/chat').send({ messages: [{ role: 'user', content: 'I have severe chest pain' }] }));
  const ev = events(r);
  assert.equal(ev[0].type, 'emergency');
  assert.equal(ev[0].numbers[0].number, '1122');
  const log = await until(() => ctx.models.ChatLog.findOne({ emergencyCategory: 'heart_attack' }));
  assert.ok(log, 'emergency is recorded for the admin analytics');
});

test('assistant: validation', async () => {
  assert.equal((await p.api.post('/api/ai/chat').send({ messages: [] })).status, 400);
  assert.equal((await p.api.post('/api/ai/chat').send({ messages: [{ role: 'system', content: 'x' }] })).status, 400, 'role "system" cannot be injected');
  assert.equal((await p.api.post('/api/ai/chat').send({ messages: [{ role: 'user', content: 'a'.repeat(2001) }] })).status, 400);
  assert.equal((await p.api.post('/api/ai/chat').send({})).status, 400);
});

test('doctor cannot use patient-only AI endpoints', async () => {
  const d = await newDoctor(ctx, 'ai-doc@test.com');
  assert.equal((await d.api.post('/api/ai/chat').send({ messages: [{ role: 'user', content: 'hi' }] })).status, 403);
  assert.equal((await d.api.post('/api/ai/screen/skin').attach('file', JPEG, { filename: 'a.jpg', contentType: 'image/jpeg' })).status, 403);
});

test('AI service down gives a clear 503 (and nothing is saved)', async () => {
  const count = await ctx.models.Prediction.countDocuments();
  await ctx.mock.close();
  const r = await p.api.post('/api/ai/screen/chest').attach('file', JPEG, { filename: 'x.jpg', contentType: 'image/jpeg' });
  assert.equal(r.status, 503);
  assert.equal(r.body.code, 'AI_DOWN');
  assert.equal(await ctx.models.Prediction.countDocuments(), count);
  const chat = await p.api.post('/api/ai/chat').send({ messages: [{ role: 'user', content: 'hi' }] });
  assert.equal(chat.status, 503);
});
