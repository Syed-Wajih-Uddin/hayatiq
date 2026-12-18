import crypto from 'node:crypto';
import jwt from 'jsonwebtoken';
import { config } from '../config.js';

export const sha256 = (s) => crypto.createHash('sha256').update(s).digest('hex');
export const randomToken = (n = 48) => crypto.randomBytes(n).toString('base64url');

export const makeOtp = () => String(crypto.randomInt(0, 1_000_000)).padStart(6, '0');
export const hashOtp = (code) => crypto.createHmac('sha256', config.otpSecret).update(String(code)).digest('hex');
export const safeEqual = (a, b) => {
  const x = Buffer.from(a), y = Buffer.from(b);
  return x.length === y.length && crypto.timingSafeEqual(x, y);
};

export const signAccess = (user) => jwt.sign({ sub: String(user._id), role: user.role }, config.jwtAccessSecret, { expiresIn: config.accessTtl });
export const verifyAccess = (t) => {
  const p = jwt.verify(t, config.jwtAccessSecret);
  if (p.purpose) throw new Error('not an access token');   // e.g. a 2FA challenge token must never grant access
  return p;
};
const challengeSecret = () => `${config.jwtAccessSecret}.2fa-challenge`;
export const signChallenge = (user) => jwt.sign({ sub: String(user._id), purpose: '2fa' }, challengeSecret(), { expiresIn: '10m' });
export const verifyChallenge = (t) => {
  const p = jwt.verify(t, challengeSecret());
  if (p.purpose !== '2fa') throw new Error('bad purpose');
  return p;
};
