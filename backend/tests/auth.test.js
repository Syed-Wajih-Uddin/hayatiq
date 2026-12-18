import test, { before, after } from 'node:test';
import assert from 'node:assert/strict';
import { bootstrap, newPatient, signIn, newDoctor, newAdmin, PASSWORD } from './helpers.js';

let ctx;
before(async () => { ctx = await bootstrap('auth'); });
after(async () => { await ctx.close(); });

test('register validates input and rejects duplicates', async () => {
  let r = await ctx.req.post('/api/auth/register').send({ email: 'bad', password: 'x', name: 'A', role: 'patient' });
  assert.equal(r.status, 400);
  r = await ctx.req.post('/api/auth/register').send({ email: 'a@test.com', password: 'nodigitshere', name: 'Ali', role: 'patient' });
  assert.equal(r.status, 400);
  r = await ctx.req.post('/api/auth/register').send({ email: 'a@test.com', password: PASSWORD, name: 'Ali', role: 'admin' });
  assert.equal(r.status, 400, 'admin accounts must not be self-registrable');
  r = await ctx.req.post('/api/auth/register').send({ email: 'doc@test.com', password: PASSWORD, name: 'Dr X', role: 'doctor' });
  assert.equal(r.status, 400, 'doctor needs specialty and license');
  r = await ctx.req.post('/api/auth/register').send({ email: 'bank@test.com', password: PASSWORD, name: 'B', role: 'bloodbank' });
  assert.equal(r.status, 400, 'blood bank needs name and location');
  const ok = await ctx.req.post('/api/auth/register').send({ email: 'Dup@Test.com', password: PASSWORD, name: 'Dup', role: 'patient' });
  assert.equal(ok.status, 201);
  const dup = await ctx.req.post('/api/auth/register').send({ email: 'dup@test.com', password: PASSWORD, name: 'Dup2', role: 'patient' });
  assert.equal(dup.status, 409, 'email match must be case-insensitive');
});

test('verification email is sent and login is blocked until verified', async () => {
  const before = ctx.outbox.length;
  const reg = await ctx.req.post('/api/auth/register').send({ email: 'unv@test.com', password: PASSWORD, name: 'Unv', role: 'patient' });
  assert.equal(reg.status, 201);
  assert.equal(ctx.outbox.length, before + 1);
  assert.equal(ctx.outbox.at(-1).to, 'unv@test.com');
  assert.ok(ctx.outbox.at(-1).text.includes(reg.body.devOtp));
  const l = await ctx.req.post('/api/auth/login').send({ email: 'unv@test.com', password: PASSWORD });
  assert.equal(l.status, 403);
  assert.equal(l.body.code, 'EMAIL_NOT_VERIFIED');
  const wrong = await ctx.req.post('/api/auth/verify-email').send({ email: 'unv@test.com', code: '000000' === l.body.devOtp ? '111111' : '000000' });
  assert.equal(wrong.status, 400);
  const good = await ctx.req.post('/api/auth/verify-email').send({ email: 'unv@test.com', code: l.body.devOtp });
  assert.equal(good.status, 200);
});

test('two-factor login: password alone gives no tokens, wrong code fails, right code works', async () => {
  await ctx.req.post('/api/auth/register').send({ email: 'tf@test.com', password: PASSWORD, name: 'Tf', role: 'patient' }).then(async (r) => {
    await ctx.req.post('/api/auth/verify-email').send({ email: 'tf@test.com', code: r.body.devOtp });
  });
  const wrongPw = await ctx.req.post('/api/auth/login').send({ email: 'tf@test.com', password: 'Wrong1234' });
  assert.equal(wrongPw.status, 401);
  const unknown = await ctx.req.post('/api/auth/login').send({ email: 'nobody@test.com', password: PASSWORD });
  assert.equal(unknown.status, 401);
  assert.equal(unknown.body.message, wrongPw.body.message, 'must not reveal whether the email exists');

  const step1 = await ctx.req.post('/api/auth/login').send({ email: 'tf@test.com', password: PASSWORD });
  assert.equal(step1.status, 200);
  assert.equal(step1.body.twoFactorRequired, true);
  assert.ok(!step1.body.accessToken, 'no tokens before the 2FA code');
  const mail = ctx.outbox.at(-1);
  assert.equal(mail.to, 'tf@test.com');
  assert.ok(mail.text.includes(step1.body.devOtp));

  const bad = await ctx.req.post('/api/auth/verify-2fa').send({ challengeToken: step1.body.challengeToken, code: step1.body.devOtp === '123456' ? '654321' : '123456' });
  assert.equal(bad.status, 400);
  const forged = await ctx.req.post('/api/auth/verify-2fa').send({ challengeToken: 'x'.repeat(40), code: step1.body.devOtp });
  assert.equal(forged.status, 401);
  const ok = await ctx.req.post('/api/auth/verify-2fa').send({ challengeToken: step1.body.challengeToken, code: step1.body.devOtp });
  assert.equal(ok.status, 200);
  assert.ok(ok.body.accessToken && ok.body.refreshToken);
  const reuse = await ctx.req.post('/api/auth/verify-2fa').send({ challengeToken: step1.body.challengeToken, code: step1.body.devOtp });
  assert.equal(reuse.status, 400, 'a code can be used only once');
});

test('access token works, /me hides secrets, tokens cannot be used across purposes', async () => {
  const p = await newPatient(ctx, 'me@test.com');
  const me = await p.api.get('/api/auth/me');
  assert.equal(me.status, 200);
  assert.equal(me.body.user.email, 'me@test.com');
  const text = JSON.stringify(me.body);
  for (const k of ['passwordHash', 'refreshTokens', '"otp"']) assert.ok(!text.includes(k), `${k} leaked`);
  const step1 = await ctx.req.post('/api/auth/login').send({ email: 'me@test.com', password: PASSWORD });
  const asBearer = await ctx.req.get('/api/auth/me').set('Authorization', `Bearer ${step1.body.challengeToken}`);
  assert.equal(asBearer.status, 401, 'a 2FA challenge token must not work as an access token');
});

test('refresh tokens rotate, logout revokes', async () => {
  const p = await newPatient(ctx, 'rf@test.com');
  const r1 = await ctx.req.post('/api/auth/refresh').send({ refreshToken: p.refresh });
  assert.equal(r1.status, 200);
  assert.notEqual(r1.body.refreshToken, p.refresh);
  const old = await ctx.req.post('/api/auth/refresh').send({ refreshToken: p.refresh });
  assert.equal(old.status, 401, 'old refresh token must stop working after rotation');
  const out = await ctx.req.post('/api/auth/logout').send({ refreshToken: r1.body.refreshToken });
  assert.equal(out.status, 200);
  const after = await ctx.req.post('/api/auth/refresh').send({ refreshToken: r1.body.refreshToken });
  assert.equal(after.status, 401);
});

test('account locks after 5 wrong passwords, even for the right password', async () => {
  await newPatient(ctx, 'lock@test.com');
  for (let i = 0; i < 5; i++) {
    const r = await ctx.req.post('/api/auth/login').send({ email: 'lock@test.com', password: 'Wrong1234' });
    assert.equal(r.status, 401);
  }
  const locked = await ctx.req.post('/api/auth/login').send({ email: 'lock@test.com', password: PASSWORD });
  assert.equal(locked.status, 423);
  await ctx.models.User.updateOne({ email: 'lock@test.com' }, { $unset: { lockUntil: 1 } });
  const ok = await ctx.req.post('/api/auth/login').send({ email: 'lock@test.com', password: PASSWORD });
  assert.equal(ok.status, 200);
});

test('OTP is limited to 5 wrong attempts', async () => {
  const reg = await ctx.req.post('/api/auth/register').send({ email: 'otp@test.com', password: PASSWORD, name: 'Otp', role: 'patient' });
  const wrong = reg.body.devOtp === '999999' ? '888888' : '999999';
  for (let i = 0; i < 5; i++) assert.equal((await ctx.req.post('/api/auth/verify-email').send({ email: 'otp@test.com', code: wrong })).status, 400);
  const blocked = await ctx.req.post('/api/auth/verify-email').send({ email: 'otp@test.com', code: reg.body.devOtp });
  assert.equal(blocked.status, 429, 'even the right code is refused after 5 failures');
});

test('forgot / reset password, change password', async () => {
  const p = await newPatient(ctx, 'pw@test.com');
  const f = await ctx.req.post('/api/auth/forgot-password').send({ email: 'pw@test.com' });
  assert.equal(f.status, 200);
  const unknown = await ctx.req.post('/api/auth/forgot-password').send({ email: 'ghost@test.com' });
  assert.equal(unknown.status, 200, 'same response for unknown emails');
  const weak = await ctx.req.post('/api/auth/reset-password').send({ email: 'pw@test.com', code: f.body.devOtp, newPassword: 'short' });
  assert.equal(weak.status, 400);
  const reset = await ctx.req.post('/api/auth/reset-password').send({ email: 'pw@test.com', code: f.body.devOtp, newPassword: 'Newpass123' });
  assert.equal(reset.status, 200);
  assert.equal((await ctx.req.post('/api/auth/refresh').send({ refreshToken: p.refresh })).status, 401, 'reset revokes sessions');
  assert.equal((await ctx.req.post('/api/auth/login').send({ email: 'pw@test.com', password: PASSWORD })).status, 401);
  const again = await signIn(ctx, 'pw@test.com', 'Newpass123');
  const wrongCur = await again.api.post('/api/auth/change-password').send({ currentPassword: 'nope12345', newPassword: 'Another123' });
  assert.equal(wrongCur.status, 401);
  const ch = await again.api.post('/api/auth/change-password').send({ currentPassword: 'Newpass123', newPassword: 'Another123' });
  assert.equal(ch.status, 200);
  assert.equal((await ctx.req.post('/api/auth/login').send({ email: 'pw@test.com', password: 'Newpass123' })).status, 401);
});

test('roles are enforced', async () => {
  const p = await newPatient(ctx, 'role@test.com');
  const d = await newDoctor(ctx, 'roledoc@test.com');
  const pending = await newDoctor(ctx, 'pendingdoc@test.com', { approved: false });
  const a = await newAdmin(ctx);
  assert.equal((await p.api.get('/api/admin/users')).status, 403);
  assert.equal((await p.api.get('/api/doctor/stats')).status, 403);
  assert.equal((await p.api.get('/api/bloodbank/me')).status, 403);
  assert.equal((await d.api.get('/api/patient/profile')).status, 403);
  assert.equal((await d.api.get('/api/ai/predictions')).status, 403);
  assert.equal((await d.api.get('/api/emergency/hospitals?lat=25&lng=68')).status, 403);
  assert.equal((await a.api.get('/api/patient/profile')).status, 403);
  const stats = await pending.api.get('/api/doctor/stats');
  assert.equal(stats.status, 403);
  assert.equal(stats.body.code, 'PENDING_APPROVAL');
  assert.equal((await pending.api.get('/api/doctor/profile')).status, 200, 'pending doctors may still edit their profile');
  assert.equal((await d.api.get('/api/doctor/stats')).status, 200);
  assert.equal((await a.api.get('/api/admin/users')).status, 200);
});

test('admins cannot switch two-factor off; users can', async () => {
  const a = await newAdmin(ctx, 'admin2@test.local');
  assert.equal((await a.api.patch('/api/auth/two-factor').send({ enabled: false })).status, 403);
  const p = await newPatient(ctx, 'tfoff@test.com');
  const off = await p.api.patch('/api/auth/two-factor').send({ enabled: false });
  assert.equal(off.status, 200);
  const l = await ctx.req.post('/api/auth/login').send({ email: 'tfoff@test.com', password: PASSWORD });
  assert.ok(l.body.accessToken, 'no 2FA step when disabled');
});

test('NoSQL operator injection is rejected', async () => {
  const r = await ctx.req.post('/api/auth/login').send({ email: { $gt: '' }, password: { $gt: '' } });
  assert.equal(r.status, 400);
  const p = await newPatient(ctx, 'inj@test.com');
  const q = await p.api.get('/api/doctors?specialty[$ne]=x&q[$regex]=.*');
  assert.ok(q.status === 200 || q.status === 400, 'must not crash');
});
