import express from 'express';
import helmet from 'helmet';
import cors from 'cors';
import morgan from 'morgan';
import { config } from './config.js';
import { requireAuth, requireRole } from './middleware/auth.js';
import { globalLimiter } from './middleware/limits.js';
import { errorHandler, notFoundHandler } from './middleware/error.js';
import authRoutes from './routes/auth.js';
import notificationRoutes from './routes/notifications.js';
import patientRoutes from './routes/patient.js';
import aiRoutes from './routes/ai.js';
import filesRoutes from './routes/files.js';
import { publicRouter as doctorsPublic, doctorRouter } from './routes/doctors.js';
import appointmentRoutes from './routes/appointments.js';
import emergencyRoutes from './routes/emergency.js';
import bloodRoutes from './routes/blood.js';
import bloodbankRoutes from './routes/bloodbank.js';
import adminRoutes from './routes/admin.js';

export const app = express();
app.disable('x-powered-by');
app.use(helmet({ crossOriginResourcePolicy: { policy: 'cross-origin' } }));
app.use(cors({ origin: config.corsOrigins === '*' ? true : config.corsOrigins.split(',').map((s) => s.trim()), allowedHeaders: ['Content-Type', 'Authorization'], methods: ['GET', 'POST', 'PUT', 'PATCH', 'DELETE'] }));
if (config.env !== 'test') app.use(morgan('dev'));
app.use(express.json({ limit: '1mb' }));
app.use('/api', globalLimiter);

app.get('/api/health', (req, res) => res.json({ status: 'ok', service: 'hayatiq-backend', time: new Date().toISOString() }));

app.use('/api/auth', authRoutes);
app.use('/api/notifications', requireAuth, notificationRoutes);
app.use('/api/files', requireAuth, filesRoutes);
app.use('/api/patient', requireAuth, requireRole('patient'), patientRoutes);
app.use('/api/ai', requireAuth, requireRole('patient'), aiRoutes);
app.use('/api/doctors', requireAuth, doctorsPublic);
app.use('/api/doctor', requireAuth, doctorRouter);
app.use('/api/appointments', requireAuth, appointmentRoutes);
app.use('/api/emergency', requireAuth, requireRole('patient'), emergencyRoutes);
app.use('/api/blood', requireAuth, bloodRoutes);
app.use('/api/bloodbank', requireAuth, bloodbankRoutes);
app.use('/api/admin', requireAuth, adminRoutes);

app.use(notFoundHandler);
app.use(errorHandler);
