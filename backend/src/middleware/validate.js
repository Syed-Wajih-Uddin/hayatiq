import { ApiError } from '../utils/ApiError.js';

export const validate = (schema, source = 'body') => (req, res, next) => {
  const r = schema.safeParse(req[source]);
  if (!r.success) {
    const msg = r.error.issues.map((i) => `${i.path.join('.') || source}: ${i.message}`).join('; ');
    return next(new ApiError(400, msg, 'VALIDATION'));
  }
  req.valid = { ...(req.valid || {}), [source]: r.data };
  next();
};
