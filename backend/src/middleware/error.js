import { config } from '../config.js';
import { ApiError } from '../utils/ApiError.js';

export function notFoundHandler(req, res) {
  res.status(404).json({ message: `Route not found: ${req.method} ${req.path}` });
}

export function errorHandler(err, req, res, next) {
  if (res.headersSent) { try { res.end(); } catch {} return; }
  let status = err.status || 500, message = err.message, code = err.code;
  if (err.name === 'ValidationError') { status = 400; code = 'VALIDATION'; message = Object.values(err.errors).map((e) => e.message).join('; '); }
  else if (err.name === 'CastError') { status = 400; code = 'BAD_ID'; message = 'Invalid identifier'; }
  else if (err.code === 11000) { status = 409; code = 'DUPLICATE'; message = 'This record already exists or the slot is taken'; }
  else if (err.name === 'MulterError') { status = err.code === 'LIMIT_FILE_SIZE' ? 413 : 400; message = err.code === 'LIMIT_FILE_SIZE' ? 'File too large (max 10 MB)' : err.message; }
  else if (err.type === 'entity.parse.failed') { status = 400; message = 'Invalid JSON body'; }
  if (status >= 500) {
    if (err instanceof ApiError) {
      // an expected, explained failure (e.g. the AI service is offline): one line, no stack trace
      if (config.env !== 'test') console.warn(`[${status}] ${err.code || ''} ${err.message}`);
    } else {
      console.error(err);                                        // a real bug: show everything
      if (config.env === 'production') message = 'Internal server error';
    }
  }
  res.status(status).json({ message, code });
}
