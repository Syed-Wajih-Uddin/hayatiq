import { Router } from 'express';
import fs from 'node:fs/promises';
import path from 'node:path';
import crypto from 'node:crypto';
import { z } from 'zod';
import { Prediction } from '../models/Prediction.js';
import { Report } from '../models/Report.js';
import { ChatLog } from '../models/Misc.js';
import { validate } from '../middleware/validate.js';
import { aiLimiter } from '../middleware/limits.js';
import { aiFile, aiJson, aiStream } from '../utils/ai.js';
import { uploader, checkUpload } from '../utils/upload.js';
import { notFound, bad } from '../utils/ApiError.js';
import { config } from '../config.js';
import { objectId } from '../utils/schemas.js';

const router = Router();
router.use(aiLimiter);

const ageOf = (dob) => (dob ? Math.floor((Date.now() - new Date(dob)) / 31557600000) : undefined);
export const profileForAi = (u) => ({
  age: ageOf(u.patient?.dob), gender: u.patient?.gender, bloodGroup: u.patient?.bloodGroup,
  allergies: u.patient?.allergies || [], conditions: u.patient?.conditions || [],
});

async function saveHeatmap(b64) {
  if (!b64) return undefined;
  const dir = path.join(config.uploadDir, 'heatmaps'); await fs.mkdir(dir, { recursive: true });
  const name = crypto.randomUUID() + '.png';
  await fs.writeFile(path.join(dir, name), Buffer.from(b64, 'base64'));
  return name;
}

// ---------------------------------------------------------------- image screening
router.post('/screen/:task', validate(z.object({ task: z.enum(['skin', 'chest', 'eye']) }), 'params'),
  (req, res, next) => uploader('images')(req, res, next),
  async (req, res) => {
    const mime = checkUpload(req);
    const task = req.valid.params.task;
    let r;
    try { r = await aiFile(`/predict/${task}`, req.file.path, mime); }
    catch (e) { fs.unlink(req.file.path).catch(() => {}); throw e; }
    const heatmapFile = await saveHeatmap(r.heatmap_png_base64);
    const doc = await Prediction.create({
      patient: req.user._id, task, imageFile: req.file.filename, heatmapFile,
      label: r.prediction.label, labelName: r.prediction.name, confidence: r.prediction.confidence, riskLevel: r.risk_level,
      keyMetric: r.key_metric, recommendation: r.recommendation, warnings: r.warnings, probabilities: r.probabilities, modelInfo: r.model,
    });
    res.status(201).json({ id: doc._id, createdAt: doc.createdAt, imageUrl: `/api/files/images/${doc.imageFile}`, heatmapUrl: heatmapFile ? `/api/files/heatmaps/${heatmapFile}` : null, ...r });
  });

router.get('/predictions', async (req, res) => {
  const q = { patient: req.user._id }; if (req.query.task) q.task = String(req.query.task);
  const items = await Prediction.find(q).sort({ createdAt: -1 }).limit(Math.min(Number(req.query.limit) || 30, 100));
  res.json({ items: items.map((p) => ({ ...p.toObject(), imageUrl: p.imageFile && `/api/files/images/${p.imageFile}`, heatmapUrl: p.heatmapFile && `/api/files/heatmaps/${p.heatmapFile}` })) });
});
router.get('/predictions/:id', validate(z.object({ id: objectId }), 'params'), async (req, res) => {
  const p = await Prediction.findOne({ _id: req.valid.params.id, patient: req.user._id });
  if (!p) throw notFound();
  res.json({ ...p.toObject(), imageUrl: p.imageFile && `/api/files/images/${p.imageFile}`, heatmapUrl: p.heatmapFile && `/api/files/heatmaps/${p.heatmapFile}` });
});

// ---------------------------------------------------------------- risk models
router.post('/risk/:model', validate(z.object({ model: z.enum(['diabetes', 'heart']) }), 'params'), async (req, res) => {
  if (typeof req.body !== 'object' || Array.isArray(req.body)) throw bad('Expected a JSON object');
  const m = req.valid.params.model;
  const r = await aiJson(`/risk/${m}`, req.body);
  await Prediction.create({ patient: req.user._id, task: m, label: r.risk_level, labelName: `${m} risk: ${r.risk_level}`, confidence: r.risk_probability, riskLevel: r.risk_level, recommendation: r.recommendation, modelInfo: r.model_info });
  res.json(r);
});

// ---------------------------------------------------------------- reports
router.post('/reports', (req, res, next) => uploader('reports', { pdf: true })(req, res, next), async (req, res) => {
  const mime = checkUpload(req, { pdf: true });
  let r;
  try { r = await aiFile('/report/analyze', req.file.path, mime, { gender: req.user.patient?.gender }); }
  catch (e) { fs.unlink(req.file.path).catch(() => {}); throw e; }
  const doc = await Report.create({ patient: req.user._id, file: req.file.filename, title: String(req.body.title || '').slice(0, 80) || `Report ${new Date().toISOString().slice(0, 10)}`, findings: r.findings, summary: r.summary, warnings: r.warnings });
  res.status(201).json(doc);
});
router.get('/reports', async (req, res) => res.json({ items: await Report.find({ patient: req.user._id }).sort({ createdAt: -1 }).limit(50).select('-findings') }));
router.get('/reports/:id', validate(z.object({ id: objectId }), 'params'), async (req, res) => {
  const r = await Report.findOne({ _id: req.valid.params.id, patient: req.user._id }); if (!r) throw notFound(); res.json(r);
});
router.post('/reports/:id/explain', validate(z.object({ id: objectId }), 'params'), async (req, res) => {
  const r = await Report.findOne({ _id: req.valid.params.id, patient: req.user._id }); if (!r) throw notFound();
  if (r.explanation && req.query.refresh !== 'true') {   // cached: replay in the same streaming format
    res.setHeader('Content-Type', 'application/x-ndjson; charset=utf-8');
    res.write(JSON.stringify({ type: 'token', text: r.explanation }) + '\n' + JSON.stringify({ type: 'done', cached: true }) + '\n'); return res.end();
  }
  let text = '';
  await aiStream(res, '/report/explain', { findings: r.findings, profile: profileForAi(req.user) }, (ev) => {
    if (ev.type === 'token') text += ev.text;
    if (ev.type === 'done' && text) Report.updateOne({ _id: r._id }, { explanation: text }).catch(() => {});
  });
});

// ---------------------------------------------------------------- assistant
const chatSchema = z.object({ messages: z.array(z.object({ role: z.enum(['user', 'assistant']), content: z.string().trim().min(1).max(2000) })).min(1).max(30) });
router.post('/chat', validate(chatSchema), async (req, res) => {
  const msgs = req.valid.body.messages;
  const last = [...msgs].reverse().find((m) => m.role === 'user')?.content || '';
  let reply = '', emergency, sources;
  await aiStream(res, '/assistant/chat', { messages: msgs, profile: profileForAi(req.user) }, (ev) => {
    if (ev.type === 'token') reply += ev.text;
    if (ev.type === 'emergency') emergency = ev.category;
    if (ev.type === 'sources') sources = ev.sources;
    if (ev.type === 'done') ChatLog.create({ patient: req.user._id, userMessage: last.slice(0, 1000), reply: reply.slice(0, 3000), emergencyCategory: emergency, sources }).catch(() => {});
  });
});

export default router;
