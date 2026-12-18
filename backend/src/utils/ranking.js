// Transparent hospital ranking so the app can show *why* a hospital was recommended.
const CROWD = { low: 1, medium: 0.55, high: 0.15 };

export function scoreHospital(h, { km, department, maxKm = 50 }) {
  const dist = 1 / (1 + km / 5);                                   // 0km=1, 5km=0.5, 20km=0.2
  const emergency = h.hasEmergency ? 1 : 0;
  const dept = !department ? 0.5 : (h.departments || []).some((d) => d.toLowerCase() === department.toLowerCase()) ? 1 : 0;
  const beds = h.beds?.total ? Math.min(1, (h.beds.available || 0) / 10) : 0;
  const crowd = CROWD[h.crowdLevel] ?? 0.5;
  const score = 0.40 * dist + 0.20 * emergency + 0.15 * dept + 0.15 * beds + 0.10 * crowd;
  const reasons = [];
  reasons.push(`${km.toFixed(1)} km away`);
  reasons.push(h.hasEmergency ? 'Emergency department available' : 'No emergency department');
  if (department) reasons.push(dept === 1 ? `Has ${department}` : `No ${department} listed`);
  reasons.push(`${h.beds?.available ?? 0} beds available`);
  reasons.push(`Crowd: ${h.crowdLevel || 'unknown'}`);
  return { score: Math.round(score * 1000) / 1000, reasons };
}
