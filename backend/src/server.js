import os from 'node:os';
import mongoose from 'mongoose';
import { config } from './config.js';
import { app } from './app.js';

if (config.env === 'production' && /change-me|dev-/.test(config.jwtAccessSecret + config.jwtRefreshSecret + config.otpSecret)) {
  console.error('Refusing to start: set real JWT/OTP secrets in .env'); process.exit(1);
}

try {
  await mongoose.connect(config.mongoUri, { serverSelectionTimeoutMS: 8000 });
  console.log('✅ MongoDB connected:', mongoose.connection.name);
} catch (e) {
  console.error('❌ Cannot connect to MongoDB at', config.mongoUri, '\n   Is the MongoDB service running?', e.message); process.exit(1);
}

const server = app.listen(config.port, '0.0.0.0', () => {
  console.log(`🚀 HayatIQ API on port ${config.port}`);
  for (const list of Object.values(os.networkInterfaces()))
    for (const i of list || []) if (i.family === 'IPv4' && !i.internal) console.log(`   Use on your phone: http://${i.address}:${config.port}/api`);
  console.log(`   AI service: ${config.aiUrl} | email mode: ${config.emailMode}${config.exposeDevOtp ? ' | DEV OTP exposed' : ''}`);
});

const stop = async () => { server.close(); await mongoose.disconnect(); process.exit(0); };
process.on('SIGINT', stop); process.on('SIGTERM', stop);
