import nodemailer from 'nodemailer';
import { config } from '../config.js';

let transporter;
function getTransporter() {
  if (!transporter) {
    transporter = nodemailer.createTransport({
      host: config.smtp.host, port: config.smtp.port, secure: config.smtp.port === 465,
      auth: { user: config.smtp.user, pass: config.smtp.pass },
    });
  }
  return transporter;
}

/** In EMAIL_MODE=test every email is kept here so tests can read it. */
export const outbox = [];

export async function sendMail({ to, subject, text, html }) {
  if (config.emailMode === 'test') {
    outbox.push({ to, subject, text, html });
    return { test: true };
  }
  if (config.emailMode !== 'smtp') {
    console.log(`\n📧 [EMAIL:console] to=${to}\n   subject=${subject}\n   ${text}\n`);
    return { console: true };
  }
  try {
    return await getTransporter().sendMail({ from: config.emailFrom, to, subject, text, html });
  } catch (e) {
    console.error('Email send failed:', e.message);
    return { error: e.message };
  }
}

export const otpEmail = (name, code, purpose) => {
  const what = { verify: 'verify your email address', login: 'complete your sign-in', reset: 'reset your password' }[purpose] || 'continue';
  const text = `Hello ${name || ''},\n\nYour HayatIQ code to ${what} is: ${code}\nIt expires in 10 minutes. If you did not request it, ignore this email.\n\n- HayatIQ`;
  const html = `<div style="font-family:Arial,sans-serif;max-width:480px"><h2 style="color:#0f766e">HayatIQ</h2><p>Hello ${name || ''},</p><p>Your code to ${what}:</p><p style="font-size:32px;letter-spacing:6px;font-weight:bold">${code}</p><p style="color:#666">Expires in 10 minutes. If you did not request this, ignore this email.</p></div>`;
  return { subject: `HayatIQ code: ${code}`, text, html };
};
