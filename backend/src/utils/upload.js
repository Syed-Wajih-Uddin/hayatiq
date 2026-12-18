import multer from 'multer';
import crypto from 'node:crypto';
import path from 'node:path';
import fs from 'node:fs';
import { config } from '../config.js';
import { bad } from './ApiError.js';

const EXT = { 'image/jpeg': '.jpg', 'image/png': '.png', 'image/webp': '.webp', 'application/pdf': '.pdf' };

export function uploader(kind, { pdf = false } = {}) {
  const allowed = pdf ? Object.keys(EXT) : Object.keys(EXT).filter((m) => m !== 'application/pdf');
  return multer({
    storage: multer.diskStorage({
      destination: (req, file, cb) => { const d = path.join(config.uploadDir, kind); fs.mkdirSync(d, { recursive: true }); cb(null, d); },
      filename: (req, file, cb) => cb(null, crypto.randomUUID() + EXT[file.mimetype]),
    }),
    limits: { fileSize: 10 * 1024 * 1024, files: 1 },
    fileFilter: (req, file, cb) => (allowed.includes(file.mimetype) ? cb(null, true) : cb(bad(`Unsupported file type. Allowed: ${allowed.map((m) => EXT[m]).join(', ')}`))),
  }).single('file');
}

/** Check real file signature (client-sent mimetype can be faked). Returns the true mime or null. */
export function sniffMime(filePath) {
  const fd = fs.openSync(filePath, 'r'); const b = Buffer.alloc(12); fs.readSync(fd, b, 0, 12, 0); fs.closeSync(fd);
  if (b[0] === 0xff && b[1] === 0xd8 && b[2] === 0xff) return 'image/jpeg';
  if (b.subarray(0, 4).equals(Buffer.from([0x89, 0x50, 0x4e, 0x47]))) return 'image/png';
  if (b.subarray(0, 4).toString() === 'RIFF' && b.subarray(8, 12).toString() === 'WEBP') return 'image/webp';
  if (b.subarray(0, 4).toString() === '%PDF') return 'application/pdf';
  return null;
}

/** Use after multer: validates signature, deletes the file on failure. */
export function checkUpload(req, { pdf = false } = {}) {
  if (!req.file) throw bad('No file uploaded (field name must be "file")');
  const mime = sniffMime(req.file.path);
  if (!mime || (!pdf && mime === 'application/pdf')) { fs.unlink(req.file.path, () => {}); throw bad('The uploaded file is not a valid image'); }
  return mime;
}
