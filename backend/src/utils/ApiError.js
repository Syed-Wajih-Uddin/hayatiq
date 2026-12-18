export class ApiError extends Error {
  constructor(status, message, code) { super(message); this.status = status; this.code = code; }
}
export const bad = (m, c) => new ApiError(400, m, c);
export const unauthorized = (m = 'Unauthorized', c) => new ApiError(401, m, c);
export const forbidden = (m = 'Forbidden', c) => new ApiError(403, m, c);
export const notFound = (m = 'Not found') => new ApiError(404, m);
