import { config } from '../config.js';

const toMin = (hhmm) => { const [h, m] = hhmm.split(':').map(Number); return h * 60 + m; };
const pad = (n) => String(n).padStart(2, '0');

/** Build ISO start times for a doctor on a calendar date (YYYY-MM-DD, Pakistan time). */
export function slotsForDate(availability = [], dateStr) {
  const dow = new Date(`${dateStr}T12:00:00${config.tzOffset}`).getUTCDay();
  const out = [];
  for (const a of availability.filter((x) => x.day === dow)) {
    const step = a.slotMinutes || 20;
    for (let t = toMin(a.start); t + step <= toMin(a.end); t += step) {
      out.push(new Date(`${dateStr}T${pad(Math.floor(t / 60))}:${pad(t % 60)}:00${config.tzOffset}`));
    }
  }
  return out.sort((a, b) => a - b);
}

export const isValidSlot = (availability, startAt) => {
  const d = new Date(startAt);
  if (isNaN(d)) return false;
  const local = new Date(d.getTime() + 5 * 3600 * 1000).toISOString().slice(0, 10);
  return slotsForDate(availability, local).some((s) => s.getTime() === d.getTime());
};
