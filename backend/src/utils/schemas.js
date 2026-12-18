import { z } from 'zod';
import { BLOOD_GROUPS } from '../config.js';

export const email = z.string().trim().toLowerCase().email().max(120);
export const password = z.string().min(8, 'at least 8 characters').max(100)
  .refine((p) => /[A-Za-z]/.test(p) && /\d/.test(p), 'must contain letters and numbers');
export const phone = z.string().trim().regex(/^\+?[0-9\s-]{7,16}$/, 'invalid phone number');
export const bloodGroup = z.enum(BLOOD_GROUPS);
export const lat = z.coerce.number().min(-90).max(90);
export const lng = z.coerce.number().min(-180).max(180);
export const objectId = z.string().regex(/^[a-f\d]{24}$/i, 'invalid id');
export const hhmm = z.string().regex(/^([01]\d|2[0-3]):[0-5]\d$/, 'use HH:MM');
export const code6 = z.string().trim().regex(/^\d{6}$/, 'code must be 6 digits');
