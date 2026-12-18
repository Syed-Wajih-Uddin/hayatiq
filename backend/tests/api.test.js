// Tests that need NO database: validation, auth guards, routing.
import test from 'node:test';
import assert from 'node:assert/strict';
process.env.NODE_ENV = 'test';
const { app } = await import('../src/app.js');
const { default: request } = await import('supertest');
const { signAccess } = await import('../src/utils/crypto.js');

test('health', async () => { const r = await request(app).get('/api/health'); assert.equal(r.status, 200); assert.equal(r.body.status, 'ok'); });
test('protected routes need a token', async () => {
  for (const p of ['/api/patient/profile', '/api/admin/users', '/api/appointments', '/api/blood/requests/mine', '/api/notifications'])
    assert.equal((await request(app).get(p)).status, 401, p);
});
test('garbage token rejected', async () => { assert.equal((await request(app).get('/api/patient/profile').set('Authorization', 'Bearer abc.def.ghi')).status, 401); });
test('register validation', async () => {
  let r = await request(app).post('/api/auth/register').send({ email: 'nope', password: 'x', name: 'A', role: 'admin' });
  assert.equal(r.status, 400); assert.equal(r.body.code, 'VALIDATION');
  r = await request(app).post('/api/auth/register').send({ email: 'a@b.com', password: 'longpasswordnodigits', name: 'Ali', role: 'patient' });
  assert.equal(r.status, 400); assert.match(r.body.message, /letters and numbers/);
});
test('operator injection in login is rejected', async () => {
  const r = await request(app).post('/api/auth/login').send({ email: { $gt: '' }, password: { $gt: '' } });
  assert.equal(r.status, 400);
});
test('unknown route is 404 JSON', async () => { const r = await request(app).get('/api/nope'); assert.equal(r.status, 404); assert.ok(r.body.message); });
test('bad JSON is 400', async () => { const r = await request(app).post('/api/auth/login').set('Content-Type', 'application/json').send('{bad'); assert.equal(r.status, 400); });
