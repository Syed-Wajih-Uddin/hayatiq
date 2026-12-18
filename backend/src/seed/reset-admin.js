// Resets the admin account: new password, clears the login lock, optionally changes the email.
//
// Run from C:\MAD\hayatiq\backend  (MongoDB must be running):
//   node src/seed/reset-admin.js "Admin#12345"
//   node src/seed/reset-admin.js "Admin#12345" --email=yourname@gmail.com
//   node src/seed/reset-admin.js "Admin#12345" --email=yourname@gmail.com --no-2fa
//
// --email   the address that receives the sign-in code (use your real Gmail)
// --no-2fa  turns two-factor OFF for this admin (handy while developing)
import mongoose from 'mongoose';
import bcrypt from 'bcryptjs';
import { config } from '../config.js';
import { User } from '../models/User.js';

const args = process.argv.slice(2);
const password = args.find((a) => !a.startsWith('--')) ?? config.admin.password;
const emailArg = args.find((a) => a.startsWith('--email='))?.slice('--email='.length).trim().toLowerCase();
const no2fa = args.includes('--no-2fa');

if (password.length < 8 || !/[A-Za-z]/.test(password) || !/\d/.test(password)) {
  console.error('Password must be at least 8 characters and contain letters and numbers.');
  process.exit(1);
}
if (emailArg && !/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(emailArg)) {
  console.error('That email address does not look valid.');
  process.exit(1);
}

await mongoose.connect(config.mongoUri);

let admin = await User.findOne({ role: 'admin' }).select('+passwordHash +refreshTokens');
if (!admin) {
  admin = new User({ email: emailArg || config.admin.email.toLowerCase(), name: config.admin.name, role: 'admin', passwordHash: 'temporary' });
  console.log('No admin found, creating one.');
} else if (emailArg && emailArg !== admin.email) {
  const taken = await User.findOne({ email: emailArg, _id: { $ne: admin._id } });
  if (taken) {
    console.error(`The email ${emailArg} already belongs to another account (${taken.role}). Use a different one.`);
    await mongoose.disconnect();
    process.exit(1);
  }
  admin.email = emailArg;
}

admin.passwordHash = await bcrypt.hash(password, 12);
admin.emailVerified = true;
admin.status = 'active';
admin.failedLogins = 0;
admin.lockUntil = undefined;
admin.refreshTokens = [];
admin.twoFactorEnabled = !no2fa;
await admin.save();

console.log('\nAdmin account is ready:');
console.log('  email    :', admin.email);
console.log('  password :', password, '(case-sensitive)');
console.log('  2FA      :', admin.twoFactorEnabled ? 'ON (code is emailed to the address above)' : 'OFF');
await mongoose.disconnect();
