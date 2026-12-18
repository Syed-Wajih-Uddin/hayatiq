import 'dotenv/config';
import { fileURLToPath } from 'node:url';

const req = (k, d) => process.env[k] ?? d;
export const config = {
  env: req('NODE_ENV', 'development'),
  port: Number(req('PORT', 5000)),
  mongoUri: req('MONGO_URI', 'mongodb://127.0.0.1:27017/hayatiq'),
  jwtAccessSecret: req('JWT_ACCESS_SECRET', 'dev-access-secret'),
  jwtRefreshSecret: req('JWT_REFRESH_SECRET', 'dev-refresh-secret'),
  otpSecret: req('OTP_SECRET', 'dev-otp-secret'),
  accessTtl: '1h',
  refreshTtlDays: 30,
  aiUrl: req('AI_SERVICE_URL', 'http://127.0.0.1:8000'),
  aiKey: req('AI_API_KEY', ''),
  emailMode: req('EMAIL_MODE', 'console'),
  smtp: { host: req('SMTP_HOST', 'smtp.gmail.com'), port: Number(req('SMTP_PORT', 465)), user: req('SMTP_USER', ''), pass: req('SMTP_PASS', '') },
  emailFrom: req('EMAIL_FROM', 'HayatIQ <no-reply@hayatiq.local>'),
  exposeDevOtp: req('EXPOSE_DEV_OTP', 'false') === 'true' && req('NODE_ENV', 'development') !== 'production',
  admin: { email: req('ADMIN_EMAIL', 'admin@hayatiq.local'), password: req('ADMIN_PASSWORD', 'Admin#12345'), name: req('ADMIN_NAME', 'HayatIQ Admin') },
  firebaseServiceAccount: req('FIREBASE_SERVICE_ACCOUNT', ''),
  corsOrigins: req('CORS_ORIGINS', '*'),
  emergencyNumbers: [{ name: 'Rescue 1122', number: '1122' }, { name: 'Edhi', number: '115' }, { name: 'Chhipa', number: '1020' }],
  videoBase: req('VIDEO_BASE_URL', 'https://meet.jit.si'),   // any Jitsi server; rooms are unguessable
  tzOffset: '+05:00',      // Pakistan Standard Time
  uploadDir: process.env.UPLOAD_DIR || fileURLToPath(new URL('../uploads', import.meta.url)),
  bcryptCost: Number(req('BCRYPT_COST', 12)),
};

export const ROLES = ['patient', 'doctor', 'admin', 'bloodbank'];
export const BLOOD_GROUPS = ['A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-'];
