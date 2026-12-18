import test, { before, after } from 'node:test';
import assert from 'node:assert/strict';
import { bootstrap, newPatient, newBloodBank, newAdmin, HYDERABAD } from './helpers.js';

let ctx, patient, bank, farBank, pendingBank, donor, wrongDonor, recentDonor, nonDonor, requestId;
const near = (d = 0.01) => ({ lat: HYDERABAD.lat + d, lng: HYDERABAD.lng });
const payload = (over = {}) => ({ bloodGroup: 'B+', units: 2, urgency: 'emergency', hospitalName: 'City Hospital', contactPhone: '03001234567', ...HYDERABAD, ...over });

before(async () => {
  ctx = await bootstrap('blood');
  bank = await newBloodBank(ctx, 'bank1@test.com', { name: 'Near Bank', ...near(0.01), inventory: { 'B+': 5, 'O-': 3 } });
  farBank = await newBloodBank(ctx, 'bank2@test.com', { name: 'Far Bank', lat: 31.5, lng: 74.3, inventory: { 'B+': 50 } });
  pendingBank = await newBloodBank(ctx, 'bank3@test.com', { name: 'Pending Bank', approved: false, ...near(0.005), inventory: { 'B+': 9 } });
  patient = await newPatient(ctx, 'needy@test.com', { name: 'Needy Patient' });
  const donorProfile = (bloodGroup, extra = {}) => ({ bloodGroup, isDonor: true, donorAvailable: true, location: near(0.02), ...extra });
  donor = await newPatient(ctx, 'donor@test.com', { name: 'Good Donor' });
  await donor.api.put('/api/patient/profile').send(donorProfile('B+', { phone: '03331234567' }));
  wrongDonor = await newPatient(ctx, 'wrong@test.com', { name: 'Wrong Group' });
  await wrongDonor.api.put('/api/patient/profile').send(donorProfile('A+'));
  recentDonor = await newPatient(ctx, 'recent@test.com', { name: 'Recent Donor' });
  await recentDonor.api.put('/api/patient/profile').send(donorProfile('O-', { lastDonationDate: new Date(Date.now() - 10 * 864e5).toISOString() }));
  nonDonor = await newPatient(ctx, 'nodonor@test.com', { name: 'Not A Donor' });
  await nonDonor.api.put('/api/patient/profile').send({ bloodGroup: 'B+' });
});
after(async () => { await ctx.close(); });

test('request validation', async () => {
  assert.equal((await patient.api.post('/api/blood/requests').send(payload({ units: 0 }))).status, 400);
  assert.equal((await patient.api.post('/api/blood/requests').send(payload({ units: 21 }))).status, 400);
  assert.equal((await patient.api.post('/api/blood/requests').send(payload({ bloodGroup: 'C+' }))).status, 400);
  assert.equal((await patient.api.post('/api/blood/requests').send(payload({ contactPhone: 'abc' }))).status, 400);
  assert.equal((await patient.api.post('/api/blood/requests').send(payload({ lat: 500 }))).status, 400);
  assert.equal((await bank.api.post('/api/blood/requests').send(payload())).status, 403, 'only patients can request blood');
});

test('creating a request alerts the right banks and donors', async () => {
  const r = await patient.api.post('/api/blood/requests').send(payload());
  assert.equal(r.status, 201, JSON.stringify(r.body));
  requestId = r.body.request._id;
  assert.equal(r.body.banks.length, 1, 'only the approved bank within 100 km is matched');
  assert.equal(r.body.banks[0].name, 'Near Bank');
  assert.equal(r.body.banks[0].exactStock, 5);
  assert.equal(r.body.banks[0].readyForRequest, true);
  assert.equal(r.body.donorsNotified, 1, 'only the compatible, available donor who is not in the 90-day rest period');
  assert.equal(r.body.request.status, 'open');
  assert.ok(new Date(r.body.request.expiresAt) > new Date(), 'emergency requests expire in hours');

  await new Promise((res) => setTimeout(res, 150));   // notifications are fire-and-forget
  const bankNotes = (await bank.api.get('/api/notifications')).body.items;
  assert.ok(bankNotes.some((n) => n.type === 'blood_request' && n.data.requestId === requestId));
  const donorNotes = (await donor.api.get('/api/notifications')).body.items;
  assert.ok(donorNotes.some((n) => n.type === 'blood_donor_call'));
  assert.equal((await wrongDonor.api.get('/api/notifications')).body.items.length, 0, 'A+ donor cannot give to B+');
  assert.equal((await recentDonor.api.get('/api/notifications')).body.items.length, 0, 'donated 10 days ago');
  assert.equal((await farBank.api.get('/api/notifications')).body.items.length, 0);
});

test('blood bank dashboard: sees the request with contact details', async () => {
  const l = await bank.api.get('/api/bloodbank/requests');
  assert.equal(l.status, 200);
  assert.equal(l.body.items.length, 1);
  const it = l.body.items[0];
  assert.equal(it.bloodGroup, 'B+');
  assert.equal(it.units, 2);
  assert.equal(it.contactPhone, '03001234567');
  assert.equal(it.myResponse, null);
  assert.ok(it.distanceKm < 5);
  assert.equal((await farBank.api.get('/api/bloodbank/requests')).body.items.length, 0, 'far bank sees nothing');
  const stats = await bank.api.get('/api/bloodbank/stats');
  assert.equal(stats.body.openRequests, 1);
});

test('blood bank responds; patient is notified; a second response replaces the first', async () => {
  assert.equal((await bank.api.post(`/api/bloodbank/requests/${requestId}/respond`).send({ status: 'available' })).status, 400, 'units are required when available');
  assert.equal((await bank.api.post(`/api/bloodbank/requests/${requestId}/respond`).send({ status: 'maybe' })).status, 400);
  assert.equal((await farBank.api.post(`/api/bloodbank/requests/${requestId}/respond`).send({ status: 'unavailable' })).status, 404, 'unrelated bank cannot respond');
  const ok = await bank.api.post(`/api/bloodbank/requests/${requestId}/respond`).send({ status: 'available', unitsOffered: 2, message: 'Come to the counter' });
  assert.equal(ok.status, 200);
  await new Promise((res) => setTimeout(res, 100));
  const notes = (await patient.api.get('/api/notifications')).body.items;
  assert.ok(notes.some((n) => n.type === 'blood_response' && n.body.includes('Near Bank')));
  await bank.api.post(`/api/bloodbank/requests/${requestId}/respond`).send({ status: 'partial', unitsOffered: 1 });
  const r = (await patient.api.get(`/api/blood/requests/${requestId}`)).body;
  const bankResponses = r.responses.filter((x) => x.kind === 'bank');
  assert.equal(bankResponses.length, 1);
  assert.equal(bankResponses[0].status, 'partial');
  assert.equal(bankResponses[0].phone, '0221234567', 'patient gets the bank phone number to call');
  const mine = (await bank.api.get('/api/bloodbank/requests')).body.items[0].myResponse;
  assert.equal(mine.status, 'partial');
});

test('donor flow: privacy, compatibility, duplicates', async () => {
  assert.equal((await donor.api.get(`/api/blood/requests/${requestId}`)).status, 403, 'donors do not see request details');
  assert.equal((await nonDonor.api.post(`/api/blood/requests/${requestId}/donor-respond`).send({})).status, 400, 'must be a registered donor');
  assert.equal((await wrongDonor.api.post(`/api/blood/requests/${requestId}/donor-respond`).send({})).status, 400, 'incompatible group');
  assert.equal((await patient.api.post(`/api/blood/requests/${requestId}/donor-respond`).send({})).status, 400, 'cannot answer own request');
  const ok = await donor.api.post(`/api/blood/requests/${requestId}/donor-respond`).send({ message: 'On my way' });
  assert.equal(ok.status, 200, JSON.stringify(ok.body));
  assert.equal((await donor.api.post(`/api/blood/requests/${requestId}/donor-respond`).send({})).status, 409);
  const r = (await patient.api.get(`/api/blood/requests/${requestId}`)).body;
  const d = r.responses.find((x) => x.kind === 'donor');
  assert.equal(d.donorName, 'Good Donor');
  assert.equal(d.phone, '03331234567');
  assert.equal(r.responses.length, 2);
  await new Promise((res) => setTimeout(res, 100));
  assert.ok((await patient.api.get('/api/notifications')).body.items.some((n) => n.title === 'A donor can help'));
});

test('access control on requests', async () => {
  assert.equal((await nonDonor.api.get(`/api/blood/requests/${requestId}`)).status, 403);
  assert.equal((await farBank.api.get(`/api/blood/requests/${requestId}`)).status, 403);
  assert.equal((await bank.api.get(`/api/blood/requests/${requestId}`)).status, 200, 'matched bank can read it');
  assert.equal((await nonDonor.api.patch(`/api/blood/requests/${requestId}/status`).send({ status: 'fulfilled' })).status, 404, 'only the owner can close it');
  assert.equal((await patient.api.get('/api/blood/requests/mine')).body.items.length, 1);
  assert.equal((await nonDonor.api.get('/api/blood/requests/mine')).body.items.length, 0);
});

test('nearby banks list: approved only, with stock and distance', async () => {
  const r = await patient.api.get(`/api/blood/banks?lat=${HYDERABAD.lat}&lng=${HYDERABAD.lng}&group=B%2B`);
  assert.equal(r.status, 200);
  const names = r.body.items.map((b) => b.name);
  assert.deepEqual(names, ['Near Bank']);
  assert.equal(r.body.items[0].inventory['B+'], 5);
  assert.equal(r.body.items[0].hasRequestedGroup, true);
});

test('fulfilling closes the request for banks', async () => {
  const f = await patient.api.patch(`/api/blood/requests/${requestId}/status`).send({ status: 'fulfilled' });
  assert.equal(f.status, 200);
  assert.equal((await bank.api.get('/api/bloodbank/requests?status=open')).body.items.length, 0);
  assert.equal((await bank.api.get('/api/bloodbank/requests?status=fulfilled')).body.items.length, 1);
  assert.equal((await bank.api.post(`/api/bloodbank/requests/${requestId}/respond`).send({ status: 'unavailable' })).status, 404, 'closed requests cannot be answered');
  assert.equal((await patient.api.patch(`/api/blood/requests/${requestId}/status`).send({ status: 'cancelled' })).status, 404, 'already closed');
});

test('requests expire', async () => {
  const r = await patient.api.post('/api/blood/requests').send(payload({ urgency: 'planned' }));
  await ctx.models.BloodRequest.updateOne({ _id: r.body.request._id }, { expiresAt: new Date(Date.now() - 1000) });
  const mine = (await patient.api.get('/api/blood/requests/mine')).body.items;
  assert.equal(mine.find((x) => x._id === r.body.request._id).status, 'expired');
  assert.equal((await bank.api.get('/api/bloodbank/requests?status=expired')).body.items.length, 1);
});

test('compatible stock is used when the exact group is out', async () => {
  const q = await newBloodBank(ctx, 'bank4@test.com', { name: 'O Neg Only', ...near(0.03), inventory: { 'O-': 6 } });
  const r = await patient.api.post('/api/blood/requests').send(payload({ bloodGroup: 'AB+', units: 3 }));
  const b = r.body.banks.find((x) => x.name === 'O Neg Only');
  assert.ok(b, 'matched');
  assert.equal(b.exactStock, 0);
  assert.ok(b.compatibleStock >= 6, 'O- can be given to AB+');
});

test('inventory management and approval gate', async () => {
  const up = await bank.api.put('/api/bloodbank/inventory').send({ 'B+': 9, 'A+': 4 });
  assert.equal(up.status, 200);
  assert.equal(up.body.bank.inventory['B+'], 9);
  assert.equal(up.body.bank.inventory['O-'], 3, 'untouched groups keep their stock');
  assert.ok(up.body.bank.inventoryUpdatedAt);
  assert.equal((await bank.api.put('/api/bloodbank/inventory').send({ 'B+': -1 })).status, 400);
  assert.equal((await bank.api.put('/api/bloodbank/inventory').send({ 'B+': 1.5 })).status, 400);
  const pend = await pendingBank.api.get('/api/bloodbank/requests');
  assert.equal(pend.status, 403);
  assert.equal(pend.body.code, 'PENDING_APPROVAL');
  assert.equal((await pendingBank.api.get('/api/bloodbank/me')).status, 200, 'can still see its own status');
  assert.equal((await pendingBank.api.put('/api/bloodbank/inventory').send({ 'B+': 1 })).status, 403);
  assert.equal((await patient.api.get('/api/bloodbank/me')).status, 403);
});
