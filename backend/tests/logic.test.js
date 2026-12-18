import test from 'node:test';
import assert from 'node:assert/strict';
process.env.NODE_ENV = 'test';
const { compatibleDonors, stockSummary } = await import('../src/utils/bloodCompat.js');
const { slotsForDate, isValidSlot } = await import('../src/utils/slots.js');
const { scoreHospital } = await import('../src/utils/ranking.js');
const { haversineKm } = await import('../src/utils/geo.js');
const c = await import('../src/utils/crypto.js');

test('blood compatibility', () => {
  assert.deepEqual(compatibleDonors('O-'), ['O-']);
  assert.ok(compatibleDonors('AB+').length === 8);
  assert.ok(!compatibleDonors('B+').includes('A+'));
  assert.ok(compatibleDonors('B+').includes('O-'));
  const s = stockSummary({ 'B+': 1, 'O-': 3, 'O+': 0 }, 'B+', 2);
  assert.equal(s.exact, 1); assert.equal(s.compatible, 4); assert.equal(s.exactReady, false); assert.equal(s.compatibleReady, true);
});

test('slot generation in Pakistan time', () => {
  const avail = [{ day: 1, start: '10:00', end: '11:00', slotMinutes: 20 }];     // Monday
  const s = slotsForDate(avail, '2026-12-07');                                   // Mon 7 Dec 2026
  assert.equal(s.length, 3);
  assert.equal(s[0].toISOString(), '2026-12-07T05:00:00.000Z');                 // 10:00 PKT = 05:00 UTC
  assert.equal(slotsForDate(avail, '2026-12-08').length, 0);                    // Tuesday
  assert.ok(isValidSlot(avail, '2026-12-07T05:20:00.000Z'));
  assert.ok(!isValidSlot(avail, '2026-12-07T05:10:00.000Z'));
});

test('hospital ranking prefers near + emergency + beds + low crowd', () => {
  const good = { hasEmergency: true, departments: ['Dermatology'], beds: { total: 100, available: 15 }, crowdLevel: 'low' };
  const bad = { hasEmergency: false, departments: [], beds: { total: 100, available: 0 }, crowdLevel: 'high' };
  const a = scoreHospital(good, { km: 2, department: 'Dermatology' }), b = scoreHospital(bad, { km: 2, department: 'Dermatology' });
  assert.ok(a.score > b.score);
  assert.ok(scoreHospital(good, { km: 2 }).score > scoreHospital(good, { km: 30 }).score);
  assert.ok(a.reasons.length >= 4);
});

test('distance', () => { assert.ok(Math.abs(haversineKm(25.396, 68.3578, 24.8607, 67.0011) - 150) < 15); });

test('otp + jwt helpers', () => {
  const code = c.makeOtp(); assert.match(code, /^\d{6}$/);
  assert.ok(c.safeEqual(c.hashOtp(code), c.hashOtp(code))); assert.ok(!c.safeEqual(c.hashOtp(code), c.hashOtp('000000')));
  const u = { _id: '507f1f77bcf86cd799439011', role: 'patient' };
  assert.equal(c.verifyAccess(c.signAccess(u)).sub, u._id);
  assert.equal(c.verifyChallenge(c.signChallenge(u)).purpose, '2fa');
  assert.throws(() => c.verifyChallenge(c.signAccess(u)));
});
