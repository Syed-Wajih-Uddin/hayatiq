import { Router } from 'express';
import { z } from 'zod';
import { Hospital } from '../models/Hospital.js';
import { Ambulance } from '../models/Ambulance.js';
import { SosEvent } from '../models/Misc.js';
import { validate } from '../middleware/validate.js';
import { scoreHospital } from '../utils/ranking.js';
import { point, mapsLink } from '../utils/geo.js';
import { sendMail } from '../utils/mailer.js';
import { lat, lng } from '../utils/schemas.js';
import { config } from '../config.js';

const router = Router();
const locQuery = z.object({ lat, lng, department: z.string().trim().max(40).optional(), maxKm: z.coerce.number().min(1).max(500).default(50), limit: z.coerce.number().int().min(1).max(20).default(8) });

async function geoNear(Model, lat_, lng_, maxKm, extra = {}) {
  const run = (km) => Model.aggregate([{ $geoNear: { near: point(lat_, lng_), distanceField: 'distM', maxDistance: km * 1000, spherical: true, query: { isActive: true, ...extra } } }, { $limit: 60 }]);
  let rows = await run(maxKm), widened = false;
  if (!rows.length && maxKm < 300) { rows = await run(300); widened = rows.length > 0; }
  return { rows, widened };
}

export async function rankedHospitals(lat_, lng_, { department, maxKm = 50, limit = 8 } = {}) {
  const { rows, widened } = await geoNear(Hospital, lat_, lng_, maxKm);
  const items = rows.map((h) => {
    const km = h.distM / 1000, { score, reasons } = scoreHospital(h, { km, department, maxKm });
    return { id: h._id, name: h.name, city: h.city, address: h.address, phone: h.phone, location: { lat: h.location.coordinates[1], lng: h.location.coordinates[0] },
      distanceKm: Math.round(km * 10) / 10, hasEmergency: h.hasEmergency, departments: h.departments, beds: h.beds, crowdLevel: h.crowdLevel, isDemo: h.isDemo, score, reasons, mapsUrl: mapsLink(h.location.coordinates[1], h.location.coordinates[0]) };
  }).sort((a, b) => b.score - a.score).slice(0, limit).map((h, i) => ({ ...h, rank: i + 1, recommended: i === 0 }));
  return { items, widened };
}

export async function nearbyAmbulances(lat_, lng_, limit = 5) {
  const { rows } = await geoNear(Ambulance, lat_, lng_, 80);
  return rows.slice(0, limit).map((a) => ({ id: a._id, name: a.name, provider: a.provider, phone: a.phone, city: a.city, is24x7: a.is24x7, distanceKm: Math.round((a.distM / 1000) * 10) / 10, isDemo: a.isDemo }));
}

router.get('/hospitals', validate(locQuery, 'query'), async (req, res) => {
  const q = req.valid.query;
  res.json(await rankedHospitals(q.lat, q.lng, q));
});
router.get('/ambulances', validate(locQuery, 'query'), async (req, res) => {
  const q = req.valid.query;
  res.json({ items: await nearbyAmbulances(q.lat, q.lng, q.limit), nationalNumbers: config.emergencyNumbers });
});

router.post('/sos', validate(z.object({ lat, lng, department: z.string().trim().max(40).optional(), note: z.string().trim().max(300).optional() })), async (req, res) => {
  const b = req.valid.body, u = req.user;
  const [h, ambulances] = await Promise.all([rankedHospitals(b.lat, b.lng, { department: b.department, limit: 5 }), nearbyAmbulances(b.lat, b.lng, 3)]);
  const contacts = u.patient?.emergencyContacts || [];
  const link = mapsLink(b.lat, b.lng);
  let notified = 0;
  for (const c of contacts.filter((c) => c.email)) {
    await sendMail({ to: c.email, subject: `EMERGENCY: ${u.name} needs help`, text: `${u.name} pressed the emergency button in HayatIQ.\nLocation: ${link}\n${b.note ? `Note: ${b.note}\n` : ''}Blood group: ${u.patient?.bloodGroup || 'unknown'}. Allergies: ${(u.patient?.allergies || []).join(', ') || 'none recorded'}.\nPlease call them or emergency services (1122) immediately.` });
    notified += 1;
  }
  await SosEvent.create({ patient: u._id, location: point(b.lat, b.lng), note: b.note, department: b.department, topHospital: h.items[0]?.name, contactsNotified: notified });
  res.status(201).json({
    hospitals: h.items, ambulances,
    nationalNumbers: [{ name: 'Rescue 1122', number: '1122' }, { name: 'Edhi', number: '115' }, { name: 'Chhipa', number: '1020' }],
    contacts: contacts.map((c) => ({ name: c.name, relation: c.relation, phone: c.phone })), contactsEmailed: notified,
    medicalInfo: { bloodGroup: u.patient?.bloodGroup, allergies: u.patient?.allergies || [], conditions: u.patient?.conditions || [] }, mapsUrl: link,
  });
});

export default router;
