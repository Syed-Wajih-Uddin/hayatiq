// Shared test harness: real MongoDB (separate test database), a fake AI service, in-memory mailbox.
import os from 'node:os';
import path from 'node:path';
import fs from 'node:fs';
import http from 'node:http';
import bcrypt from 'bcryptjs';

const TINY_PNG = 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR4nGP4z8DwHwAFAAH/q842iQAAAABJRU5ErkJggg==';
export const JPEG = Buffer.concat([Buffer.from([0xff, 0xd8, 0xff, 0xe0, 0x00, 0x10]), Buffer.alloc(200, 1)]);
export const PDF = Buffer.concat([Buffer.from('%PDF-1.4\n'), Buffer.alloc(100, 32)]);

/** A stand-in for the Python AI service so tests need no models, Tesseract or Ollama. */
function startMockAi() {
  const state = { calls: [], last: {} };
  const server = http.createServer((req, res) => {
    const chunks = [];
    req.on('data', (c) => chunks.push(c));
    req.on('end', () => {
      const raw = Buffer.concat(chunks);
      let json = null;
      if ((req.headers['content-type'] || '').includes('application/json')) { try { json = JSON.parse(raw.toString()); } catch { /* ignore */ } }
      state.calls.push(req.url);
      state.last[req.url] = json ?? { bytes: raw.length };
      const send = (obj, status = 200) => { res.writeHead(status, { 'Content-Type': 'application/json' }); res.end(JSON.stringify(obj)); };
      const stream = async (events) => {
        res.writeHead(200, { 'Content-Type': 'application/x-ndjson' });
        for (const e of events) { res.write(JSON.stringify(e) + '\n'); await new Promise((r) => setTimeout(r, 5)); }
        res.end();
      };
      const url = req.url;
      if (url.startsWith('/predict/')) {
        const task = url.split('/')[2];
        return send({ task, prediction: { label: 'mel', name: 'Melanoma', confidence: 0.81 }, probabilities: [{ label: 'mel', name: 'Melanoma', probability: 0.81 }, { label: 'nv', name: 'Nevus', probability: 0.19 }], risk_level: 'high', key_metric: { name: 'skin_cancer_concern_probability', value: 0.82 }, recommendation: 'See a dermatologist soon.', warnings: [], heatmap_png_base64: TINY_PNG, model: { arch: 'efficientnet_b2', dataset: 'HAM10000', test_metrics: { accuracy: 0.81, auc_macro_ovr: 0.94 } }, disclaimer: 'test', latency_ms: 5 });
      }
      if (url === '/report/analyze') {
        return send({ findings: [{ test: 'Hemoglobin', value: 9.5, unit: 'g/dL', reference: [12, 15.5], reference_source: 'typical adult range', status: 'low', urgent: false, note: 'Below the usual range.' }, { test: 'WBC', value: 7.8, unit: 'x10^3/uL', reference: [4, 11], reference_source: 'typical adult range', status: 'normal', urgent: false, note: 'Within the usual range.' }], summary: { tests_found: 2, abnormal: 1, urgent: false }, warnings: [] });
      }
      if (url === '/report/explain') return stream([{ type: 'token', text: 'Your hemoglobin ' }, { type: 'token', text: 'is low.' }, { type: 'done' }]);
      if (url.startsWith('/risk/')) return send({ model: url.split('/')[2], risk_probability: 0.8, risk_level: 'high', recommendation: 'See a doctor.', flags: [], model_info: { algorithm: 'rf', test_auc: 0.87, n_train: 241 }, notes: [] });
      if (url === '/assistant/chat') {
        const last = [...(json?.messages || [])].reverse().find((m) => m.role === 'user')?.content || '';
        if (/chest pain/i.test(last)) return stream([{ type: 'emergency', category: 'heart_attack', title: 'Possible heart emergency', message: 'Call 1122 now.', numbers: [{ name: 'Rescue 1122', number: '1122' }], actions: ['call_emergency'] }, { type: 'done' }]);
        return stream([{ type: 'sources', sources: ['fever.md'] }, { type: 'token', text: 'Rest and ' }, { type: 'token', text: 'drink fluids.' }, { type: 'done' }]);
      }
      if (url === '/doctor/summary') return stream([{ type: 'token', text: 'Patient summary.' }, { type: 'done' }]);
      if (url === '/consultation/summary') return stream([{ type: 'token', text: 'Draft ' }, { type: 'token', text: 'note.' }, { type: 'done' }]);
      send({ detail: 'not found' }, 404);
    });
  });
  return new Promise((resolve) => server.listen(0, '127.0.0.1', () => resolve({ url: `http://127.0.0.1:${server.address().port}`, state, close: () => new Promise((r) => { server.closeAllConnections?.(); server.close(r); }) })));
}

export async function bootstrap(name) {
  const mock = await startMockAi();
  const uploads = fs.mkdtempSync(path.join(os.tmpdir(), 'hayatiq-uploads-'));
  const base = process.env.TEST_MONGO_URI || 'mongodb://127.0.0.1:27017';
  Object.assign(process.env, {
    NODE_ENV: 'test', MONGO_URI: `${base.replace(/\/$/, '')}/hayatiq_test_${name}`, EMAIL_MODE: 'test', EXPOSE_DEV_OTP: 'true',
    AI_SERVICE_URL: mock.url, AI_API_KEY: '', FIREBASE_SERVICE_ACCOUNT: '', JWT_ACCESS_SECRET: 'test-access', JWT_REFRESH_SECRET: 'test-refresh',
    OTP_SECRET: 'test-otp', BCRYPT_COST: '4', UPLOAD_DIR: uploads, CORS_ORIGINS: '*',
  });
  const { default: mongoose } = await import('mongoose');
  await mongoose.connect(process.env.MONGO_URI, { serverSelectionTimeoutMS: 5000 });
  await mongoose.connection.dropDatabase();
  const { app } = await import('../src/app.js');
  const { default: supertest } = await import('supertest');
  const { outbox } = await import('../src/utils/mailer.js');
  await Promise.all(Object.values(mongoose.models).map((m) => m.syncIndexes()));
  const req = supertest(app);
  const models = mongoose.models;
  return {
    req, mongoose, models, mock, outbox, uploads,
    /** supertest request with a bearer token: ctx.as(token).get('/api/...') */
    as: (token) => Object.fromEntries(['get', 'post', 'put', 'patch', 'delete'].map((m) => [m, (url) => req[m](url).set('Authorization', `Bearer ${token}`)])),
    async close() {
      await mongoose.connection.dropDatabase();
      await mongoose.disconnect();
      await mock.close();
      fs.rmSync(uploads, { recursive: true, force: true });
    },
  };
}

/** Collects a streamed NDJSON response into an array of events. */
export const ndjson = (r) => r.buffer(true).parse((res, cb) => { let d = ''; res.on('data', (c) => { d += c; }); res.on('end', () => cb(null, d)); });
export const events = (res) => String(res.body).split('\n').filter(Boolean).map((l) => JSON.parse(l));

// ---------------------------------------------------------------- accounts
export const PASSWORD = 'Passw0rd1';

/** Full real sign-up flow: register -> email code -> sign in -> 2FA code. */
export async function newPatient(ctx, email, extra = {}) {
  const reg = await ctx.req.post('/api/auth/register').send({ email, password: PASSWORD, name: extra.name || 'Test Patient', role: 'patient', ...extra });
  if (reg.status !== 201) throw new Error(`register failed ${reg.status} ${JSON.stringify(reg.body)}`);
  const ver = await ctx.req.post('/api/auth/verify-email').send({ email, code: reg.body.devOtp });
  if (ver.status !== 200) throw new Error(`verify failed ${JSON.stringify(ver.body)}`);
  return signIn(ctx, email);
}

export async function signIn(ctx, email, password = PASSWORD) {
  const l = await ctx.req.post('/api/auth/login').send({ email, password });
  if (l.status !== 200) throw new Error(`login failed ${l.status} ${JSON.stringify(l.body)}`);
  let tokens = l.body;
  if (l.body.twoFactorRequired) {
    const v = await ctx.req.post('/api/auth/verify-2fa').send({ challengeToken: l.body.challengeToken, code: l.body.devOtp });
    if (v.status !== 200) throw new Error(`2fa failed ${JSON.stringify(v.body)}`);
    tokens = v.body;
  }
  return { token: tokens.accessToken, refresh: tokens.refreshToken, user: tokens.user, id: tokens.user._id, api: ctx.as(tokens.accessToken) };
}

async function directUser(ctx, doc) {
  const passwordHash = await bcrypt.hash(PASSWORD, 4);
  const u = await ctx.models.User.create({ passwordHash, emailVerified: true, twoFactorEnabled: false, ...doc });
  return u;
}

export async function newAdmin(ctx, email = 'admin@test.local') {
  await directUser(ctx, { email, name: 'Admin', role: 'admin' });
  return signIn(ctx, email);
}

export async function newDoctor(ctx, email, { approved = true, specialty = 'Dermatology', availability, name = 'Dr. Test' } = {}) {
  await directUser(ctx, {
    email, name, role: 'doctor', status: approved ? 'active' : 'pending',
    doctor: { specialty, licenseNo: 'LIC-1', city: 'Hyderabad', fee: 1500, availability: availability ?? [], verification: { status: approved ? 'approved' : 'pending' } },
  });
  return signIn(ctx, email);
}

export async function newBloodBank(ctx, email, { approved = true, lat = 25.4, lng = 68.36, inventory = {}, name = 'Test Blood Bank' } = {}) {
  const bank = await ctx.models.BloodBank.create({ name, city: 'Hyderabad', phone: '0221234567', location: { type: 'Point', coordinates: [lng, lat] }, inventory, status: approved ? 'approved' : 'pending' });
  await directUser(ctx, { email, name: `${name} Staff`, role: 'bloodbank', status: approved ? 'active' : 'pending', bloodBank: bank._id });
  const s = await signIn(ctx, email);
  return { ...s, bank };
}

// ---------------------------------------------------------------- dates
/** Next calendar date (YYYY-MM-DD, Pakistan time) that falls on the given weekday (0=Sun..6=Sat), at least 2 days ahead. */
export function nextWeekday(day) {
  const d = new Date(Date.now() + 5 * 3600_000 + 2 * 86400_000);
  while (d.getUTCDay() !== day) d.setUTCDate(d.getUTCDate() + 1);
  return d.toISOString().slice(0, 10);
}

export const HYDERABAD = { lat: 25.396, lng: 68.3578 };
