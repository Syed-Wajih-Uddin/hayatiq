import mongoose from 'mongoose';
const schema = new mongoose.Schema({
  user: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true, index: true },
  type: String, title: String, body: String, data: mongoose.Schema.Types.Mixed, read: { type: Boolean, default: false },
}, { timestamps: true });
schema.index({ user: 1, createdAt: -1 });
export const Notification = mongoose.model('Notification', schema);
