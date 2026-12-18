import fs from 'node:fs/promises';
import path from 'node:path';
import { config } from '../config.js';
import { ApiError } from './ApiError.js';

const headers = (extra = {}) => ({ ...(config.aiKey ? { 'X-API-Key': config.aiKey } : {}), ...extra });
const down = () => new ApiError(503, 'The AI service is not reachable. Make sure it is running.', 'AI_DOWN');

async function handle(r) {
  if (r.ok) return r.json();
  let detail = ''; try { detail = (await r.json()).detail; } catch {}
  const status = [400, 413, 422].includes(r.status) ? r.status : 502;
  throw new ApiError(status, typeof detail === 'string' && detail ? detail : 'AI service error', 'AI_ERROR');
}

export async function aiFile(route, filePath, mime, fields = {}) {
  const fd = new FormData();
  fd.append('file', new Blob([await fs.readFile(filePath)], { type: mime }), path.basename(filePath));
  for (const [k, v] of Object.entries(fields)) if (v != null) fd.append(k, String(v));
  let r;
  try { r = await fetch(config.aiUrl + route, { method: 'POST', body: fd, headers: headers(), signal: AbortSignal.timeout(120_000) }); }
  catch (e) { throw e.name === 'TimeoutError' ? new ApiError(504, 'The AI service took too long to respond', 'AI_TIMEOUT') : down(); }
  return handle(r);
}

export async function aiJson(route, body) {
  let r;
  try { r = await fetch(config.aiUrl + route, { method: 'POST', body: JSON.stringify(body), headers: headers({ 'Content-Type': 'application/json' }), signal: AbortSignal.timeout(60_000) }); }
  catch { throw down(); }
  return handle(r);
}

/** Pass the AI service's NDJSON stream through to the client; onEvent sees each parsed event. */
export async function aiStream(res, route, body, onEvent) {
  const ac = new AbortController();
  res.on('close', () => ac.abort());
  let r;
  try { r = await fetch(config.aiUrl + route, { method: 'POST', body: JSON.stringify(body), headers: headers({ 'Content-Type': 'application/json' }), signal: ac.signal }); }
  catch (e) { if (ac.signal.aborted) return; throw down(); }
  if (!r.ok) { await handle(r); return; }
  res.status(200);
  res.setHeader('Content-Type', 'application/x-ndjson; charset=utf-8');
  res.setHeader('Cache-Control', 'no-cache');
  res.setHeader('X-Accel-Buffering', 'no');
  res.flushHeaders();
  const dec = new TextDecoder();
  let buf = '';
  try {
    for await (const chunk of r.body) {
      buf += dec.decode(chunk, { stream: true });
      let i;
      while ((i = buf.indexOf('\n')) >= 0) {
        const line = buf.slice(0, i).trim(); buf = buf.slice(i + 1);
        if (!line) continue;
        try { onEvent?.(JSON.parse(line)); } catch {}
        res.write(line + '\n');
      }
    }
  } catch (e) {
    if (!ac.signal.aborted) res.write(JSON.stringify({ type: 'error', message: 'The AI stream was interrupted.' }) + '\n');
  }
  res.end();
}
