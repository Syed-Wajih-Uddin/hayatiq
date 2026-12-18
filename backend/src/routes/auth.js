import { Router } from 'express';
import bcrypt from 'bcryptjs';
import { z } from 'zod';
import { User } from '../models/User.js';
import { BloodBank } from '../models/BloodBank.js';
import { config } from '../config.js';
import { validate } from '../middleware/validate.js';
import { requireAuth } from '../middleware/auth.js';
import { ApiError, bad, unauthorized, forbidden } from '../utils/ApiError.js';
import { makeOtp, hashOtp, safeEqual, sha256, randomToken, signAccess, signChallenge, verifyChallenge } from '../utils/crypto.js';
import { sendMail, otpEmail } from '../utils/mailer.js';
import { email, password, phone, bloodGroup, lat, lng, code6 } from '../utils/schemas.js';
import { point } from '../utils/geo.js';
import { authLimiter } from '../middleware/limits.js';

const router = Router();
const COST = config.bcryptCost;
const DUMMY_HASH = bcrypt.hashSync('dummy-password-1', COST);

// ---------------------------------------------------------------- helpers
async function issueOtp(user, purpose) {
  const code = makeOtp();
  user.otp = { purpose, hash: hashOtp(code), expiresAt: new Date(Date.now() + 10 * 60_000), attempts: 0 };
  await user.save();
  const m = otpEmail(user.name, code, purpose);
  await sendMail({ to: user.email, ...m });
  return config.exposeDevOtp ? { devOtp: code } : {};
}

function checkOtp(user, purpose, code) {
  const o = user.otp;
  if (!o?.hash || o.purpose !== purpose) throw bad('No active code. Request a new one.', 'OTP_MISSING');
  if (o.expiresAt < new Date()) throw bad('This code has expired. Request a new one.', 'OTP_EXPIRED');
  if (o.attempts >= 5) throw new ApiError(429, 'Too many wrong attempts. Request a new code.', 'OTP_LOCKED');
  if (!safeEqual(hashOtp(code), o.hash)) { user.otp.attempts += 1; return false; }
  user.otp = undefined;
  return true;
}

async function startSession(user, req) {
  const refresh = randomToken();
  const tokens = (user.refreshTokens || []).filter((t) => t.expiresAt > new Date()).slice(-4);
  tokens.push({ hash: sha256(refresh), expiresAt: new Date(Date.now() + config.refreshTtlDays * 864e5), device: (req.headers['user-agent'] || '').slice(0, 80) });
  user.refreshTokens = tokens;
  user.lastLogin = new Date();
  await user.save();
  return { accessToken: signAccess(user), refreshToken: refresh, user: user.toSafe() };
}

// ---------------------------------------------------------------- register
const registerSchema = z.object({
  email, password, name: z.string().trim().min(2).max(80), phone: phone.optional(),
  role: z.enum(['patient', 'doctor', 'bloodbank']),
  dob: z.coerce.date().optional(), gender: z.enum(['male', 'female', 'other']).optional(), bloodGroup: bloodGroup.optional(),
  specialty: z.string().trim().max(60).optional(), licenseNo: z.string().trim().max(40).optional(),
  qualification: z.string().trim().max(120).optional(), experienceYears: z.coerce.number().min(0).max(70).optional(), city: z.string().trim().max(60).optional(),
  orgName: z.string().trim().max(100).optional(), address: z.string().trim().max(200).optional(), lat: lat.optional(), lng: lng.optional(),
});

router.post('/register', authLimiter, validate(registerSchema), async (req, res) => {
  const b = req.valid.body;
  if (await User.exists({ email: b.email })) throw new ApiError(409, 'An account with this email already exists', 'EMAIL_TAKEN');
  const doc = { email: b.email, passwordHash: await bcrypt.hash(b.password, COST), name: b.name, phone: b.phone, role: b.role };
  if (b.role === 'patient') {
    doc.patient = { dob: b.dob, gender: b.gender, bloodGroup: b.bloodGroup, city: b.city };
  } else if (b.role === 'doctor') {
    if (!b.specialty || !b.licenseNo) throw bad('Doctors must provide specialty and license number');
    doc.status = 'pending';
    doc.doctor = { specialty: b.specialty, licenseNo: b.licenseNo, qualification: b.qualification, experienceYears: b.experienceYears, city: b.city, verification: { status: 'pending' } };
  } else {
    if (!b.orgName || b.lat == null || b.lng == null) throw bad('Blood banks must provide orgName, lat and lng');
    doc.status = 'pending';
  }
  const user = await User.create(doc);
  if (b.role === 'bloodbank') {
    const bank = await BloodBank.create({ name: b.orgName, city: b.city, address: b.address, phone: b.phone, email: b.email, licenseNo: b.licenseNo, location: point(b.lat, b.lng), status: 'pending' });
    user.bloodBank = bank._id; await user.save();
  }
  const dev = await issueOtp(user, 'verify');
  res.status(201).json({ message: 'Account created. Enter the code sent to your email.', email: user.email, requiresApproval: b.role !== 'patient', ...dev });
});

router.post('/resend-code', authLimiter, validate(z.object({ email, purpose: z.enum(['verify', 'reset']).default('verify') })), async (req, res) => {
  const user = await User.findOne({ email: req.valid.body.email });
  let dev = {};
  if (user && (req.valid.body.purpose === 'reset' || !user.emailVerified)) dev = await issueOtp(user, req.valid.body.purpose);
  res.json({ message: 'If the account exists, a new code has been sent.', ...dev });
});

router.post('/verify-email', authLimiter, validate(z.object({ email, code: code6 })), async (req, res) => {
  const user = await User.findOne({ email: req.valid.body.email }).select('+otp');
  if (!user) throw bad('Invalid code', 'OTP_INVALID');
  const ok = checkOtp(user, 'verify', req.valid.body.code);
  if (!ok) { await user.save(); throw bad('Invalid code', 'OTP_INVALID'); }
  user.emailVerified = true; await user.save();
  res.json({ message: 'Email verified. You can now sign in.' });
});

// ---------------------------------------------------------------- login + 2FA
router.post('/login', authLimiter, validate(z.object({ email, password: z.string().min(1).max(100) })), async (req, res) => {
  const { email: em, password: pw } = req.valid.body;
  const user = await User.findOne({ email: em }).select('+passwordHash +otp +refreshTokens');
  const invalid = unauthorized('Invalid email or password', 'INVALID_CREDENTIALS');
  if (!user) { await bcrypt.compare(pw, DUMMY_HASH); throw invalid; }
  if (user.lockUntil && user.lockUntil > new Date()) throw new ApiError(423, 'Too many failed attempts. Try again in a few minutes.', 'LOCKED');
  if (!(await bcrypt.compare(pw, user.passwordHash))) {
    user.failedLogins += 1;
    if (user.failedLogins >= 5) { user.lockUntil = new Date(Date.now() + 15 * 60_000); user.failedLogins = 0; }
    await user.save(); throw invalid;
  }
  user.failedLogins = 0; user.lockUntil = undefined;
  if (['suspended', 'rejected'].includes(user.status)) throw forbidden('This account is disabled', 'ACCOUNT_DISABLED');
  if (!user.emailVerified) {
    const dev = await issueOtp(user, 'verify');
    return res.status(403).json({ message: 'Please verify your email first. A new code was sent.', code: 'EMAIL_NOT_VERIFIED', email: user.email, ...dev });
  }
  if (user.twoFactorEnabled) {
    const dev = await issueOtp(user, 'login');
    return res.json({ twoFactorRequired: true, challengeToken: signChallenge(user), message: 'Enter the verification code sent to your email.', ...dev });
  }
  res.json(await startSession(user, req));
});

router.post('/verify-2fa', authLimiter, validate(z.object({ challengeToken: z.string().min(10), code: code6 })), async (req, res) => {
  let p; try { p = verifyChallenge(req.valid.body.challengeToken); } catch { throw unauthorized('Sign-in session expired. Please log in again.', 'CHALLENGE_EXPIRED'); }
  const user = await User.findById(p.sub).select('+otp +refreshTokens');
  if (!user) throw unauthorized();
  const ok = checkOtp(user, 'login', req.valid.body.code);
  if (!ok) { await user.save(); throw bad('Invalid code', 'OTP_INVALID'); }
  res.json(await startSession(user, req));
});

router.post('/refresh', validate(z.object({ refreshToken: z.string().min(20) })), async (req, res) => {
  const h = sha256(req.valid.body.refreshToken);
  const user = await User.findOne({ 'refreshTokens.hash': h }).select('+refreshTokens');
  const tok = user?.refreshTokens.find((t) => t.hash === h);
  if (!user || !tok || tok.expiresAt < new Date()) throw unauthorized('Session expired. Please sign in again.', 'REFRESH_INVALID');
  if (['suspended', 'rejected'].includes(user.status)) throw forbidden('This account is disabled', 'ACCOUNT_DISABLED');
  user.refreshTokens = user.refreshTokens.filter((t) => t.hash !== h);   // rotate
  res.json(await startSession(user, req));
});

router.post('/logout', validate(z.object({ refreshToken: z.string().optional() })), async (req, res) => {
  if (req.valid.body.refreshToken) await User.updateOne({ 'refreshTokens.hash': sha256(req.valid.body.refreshToken) }, { $pull: { refreshTokens: { hash: sha256(req.valid.body.refreshToken) } } });
  res.json({ message: 'Signed out' });
});

// ---------------------------------------------------------------- password reset / change
router.post('/forgot-password', authLimiter, validate(z.object({ email })), async (req, res) => {
  const user = await User.findOne({ email: req.valid.body.email });
  const dev = user ? await issueOtp(user, 'reset') : {};
  res.json({ message: 'If the account exists, a reset code has been sent.', ...dev });
});

router.post('/reset-password', authLimiter, validate(z.object({ email, code: code6, newPassword: password })), async (req, res) => {
  const user = await User.findOne({ email: req.valid.body.email }).select('+otp +passwordHash +refreshTokens');
  if (!user) throw bad('Invalid code', 'OTP_INVALID');
  const ok = checkOtp(user, 'reset', req.valid.body.code);
  if (!ok) { await user.save(); throw bad('Invalid code', 'OTP_INVALID'); }
  user.passwordHash = await bcrypt.hash(req.valid.body.newPassword, COST);
  user.refreshTokens = []; user.emailVerified = true; await user.save();
  res.json({ message: 'Password updated. Please sign in.' });
});

router.post('/change-password', requireAuth, validate(z.object({ currentPassword: z.string().min(1), newPassword: password })), async (req, res) => {
  const user = await User.findById(req.user._id).select('+passwordHash +refreshTokens');
  if (!(await bcrypt.compare(req.valid.body.currentPassword, user.passwordHash))) throw unauthorized('Current password is incorrect', 'INVALID_CREDENTIALS');
  user.passwordHash = await bcrypt.hash(req.valid.body.newPassword, COST); user.refreshTokens = []; await user.save();
  res.json({ message: 'Password changed. Please sign in again.' });
});

router.get('/me', requireAuth, async (req, res) => {
  const u = req.user.toSafe();
  if (u.role === 'bloodbank' && u.bloodBank) u.bloodBankInfo = await BloodBank.findById(u.bloodBank).select('name status city');
  res.json({ user: u });
});

router.patch('/two-factor', requireAuth, validate(z.object({ enabled: z.boolean() })), async (req, res) => {
  if (req.user.role === 'admin' && !req.valid.body.enabled) throw forbidden('Admins must keep two-factor enabled');
  req.user.twoFactorEnabled = req.valid.body.enabled; await req.user.save();
  res.json({ twoFactorEnabled: req.user.twoFactorEnabled });
});

export default router;
