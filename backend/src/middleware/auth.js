import { User } from '../models/User.js';
import { BloodBank } from '../models/BloodBank.js';
import { verifyAccess } from '../utils/crypto.js';
import { unauthorized, forbidden } from '../utils/ApiError.js';

export async function requireAuth(req, res, next) {
  const h = req.headers.authorization || '';
  const token = h.startsWith('Bearer ') ? h.slice(7) : null;
  if (!token) throw unauthorized('Missing token', 'NO_TOKEN');
  let payload;
  try { payload = verifyAccess(token); } catch { throw unauthorized('Invalid or expired token', 'TOKEN_EXPIRED'); }
  const user = await User.findById(payload.sub);
  if (!user) throw unauthorized('Account not found');
  if (['suspended', 'rejected'].includes(user.status)) throw forbidden('This account is disabled', 'ACCOUNT_DISABLED');
  req.user = user;
  next();
}

export const requireRole = (...roles) => (req, res, next) =>
  roles.includes(req.user.role) ? next() : next(forbidden('You do not have access to this resource'));

/** Doctors and blood banks must be approved by an admin before using their dashboards. */
export async function requireApproved(req, res, next) {
  const u = req.user;
  if (u.role === 'doctor' && u.doctor?.verification?.status !== 'approved') throw forbidden('Your doctor account is awaiting admin verification', 'PENDING_APPROVAL');
  if (u.role === 'bloodbank') {
    const bank = await BloodBank.findById(u.bloodBank);
    if (!bank || bank.status !== 'approved') throw forbidden('Your blood bank is awaiting admin approval', 'PENDING_APPROVAL');
    req.bank = bank;
  }
  next();
}
