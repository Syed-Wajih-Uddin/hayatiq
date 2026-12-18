import rateLimit from 'express-rate-limit';
import { config } from '../config.js';
const skip = () => config.env === 'test';
const mk = (windowMin, max, message) => rateLimit({ windowMs: windowMin * 60_000, limit: max, standardHeaders: 'draft-7', legacyHeaders: false, skip, message: { message, code: 'RATE_LIMIT' } });
export const globalLimiter = mk(15, 600, 'Too many requests. Please slow down.');
export const authLimiter = mk(15, 30, 'Too many attempts. Please try again in 15 minutes.');
export const aiLimiter = rateLimit({
  windowMs: 60_000, limit: 20, standardHeaders: 'draft-7', legacyHeaders: false, skip,
  keyGenerator: (req) => (req.user ? String(req.user._id) : 'anon'), validate: { keyGeneratorIpFallback: false },
  message: { message: 'You are sending requests too quickly. Wait a moment.', code: 'RATE_LIMIT' },
});
