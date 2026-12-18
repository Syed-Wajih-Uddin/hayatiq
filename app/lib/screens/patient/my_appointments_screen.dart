import 'package:flutter/material.dart';

import '../../widgets/ui.dart';
import '../../core/theme.dart';
import '../../core/api.dart';
import '../../services/reminder_sync.dart';
import '../../services/video_call.dart';
import '../shared/chat_screen.dart';
import '../../widgets/common.dart';

class MyAppointmentsScreen extends StatefulWidget {
  const MyAppointmentsScreen({super.key});
  @override
  State<MyAppointmentsScreen> createState() => _MyAppointmentsScreenState();
}

class _MyAppointmentsScreenState extends State<MyAppointmentsScreen> {
  bool _upcoming = true;
  Map<String, int> _unread = {};
  late Future<List<Map<String, dynamic>>> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<Map<String, dynamic>>> _load() async {
    final r = await Api.I.get('/appointments');
    ReminderSync.I.sync(); // an appointment may have been accepted or cancelled
    try {
      final u = await Api.I.get('/appointments/unread-counts');
      _unread = {
        for (final e in ((u['counts'] ?? {}) as Map).entries)
          '${e.key}': (e.value as num).toInt(),
      };
    } catch (_) {}
    return (r['items'] as List? ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
  }

  void _reload() {
    setState(() {
      _future = _load();
    });
  }

  Future<void> _cancel(Map<String, dynamic> a) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cancel appointment?'),
        content: Text(
          'Your appointment on ${fmtApptTime(a['startAt'])} will be cancelled.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Keep it'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Cancel it'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final r = await withLoading<Map<String, dynamic>>(
      context,
      'Cancelling…',
      () => Api.I.patch('/appointments/${a['_id']}/status', {
        'status': 'cancelled',
      }),
    );
    if (r != null) _reload();
  }

  Future<void> _rate(Map<String, dynamic> a) async {
    var stars = 5;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Text('Rate your visit'),
          content: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 1; i <= 5; i++)
                IconButton(
                  tooltip: '$i out of 5',
                  onPressed: () => setD(() {
                    stars = i;
                  }),
                  icon: Icon(
                    i <= stars
                        ? Icons.star_rounded
                        : Icons.star_outline_rounded,
                    color: AppColors.star,
                    size: 32,
                  ),
                ),
            ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Later'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Save rating'),
            ),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    final r = await withLoading<Map<String, dynamic>>(
      context,
      'Saving…',
      () => Api.I.post('/appointments/${a['_id']}/rate', {'rating': stars}),
    );
    if (r != null) _reload();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('My appointments')),
      body: Column(
        children: [
          Padding(
            padding: pagePadding(context, bottom: 4),
            child: SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: true, label: Text('Upcoming')),
                ButtonSegment(value: false, label: Text('Past')),
              ],
              selected: {_upcoming},
              onSelectionChanged: (s) {
                setState(() {
                  _upcoming = s.first;
                });
              },
            ),
          ),
          Expanded(
            child: FutureBuilder<List<Map<String, dynamic>>>(
              future: _future,
              builder: (context, snap) {
                if (snap.connectionState != ConnectionState.done)
                  return const Center(child: CircularProgressIndicator());
                if (snap.hasError)
                  return ErrorRetry(
                    message: errText(snap.error!),
                    onRetry: _reload,
                  );
                final all = snap.data!;
                final items = all.where((a) {
                  final active =
                      a['status'] == 'pending' || a['status'] == 'accepted';
                  return _upcoming ? active : !active;
                }).toList();
                if (_upcoming)
                  items.sort(
                    (x, y) => '${x['startAt']}'.compareTo('${y['startAt']}'),
                  );
                if (items.isEmpty)
                  return EmptyState(
                    icon: Icons.event_note_outlined,
                    title: _upcoming
                        ? 'No upcoming appointments'
                        : 'No past appointments yet',
                    message: _upcoming
                        ? 'Book a doctor and your visit will show here.'
                        : null,
                  );
                return RefreshIndicator(
                  onRefresh: () async => _reload(),
                  child: ListView.builder(
                    padding: pagePadding(context),
                    itemCount: items.length,
                    itemBuilder: (_, i) => _card(items[i]),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _card(Map<String, dynamic> a) {
    final doc = Map<String, dynamic>.from((a['doctor'] ?? {}) as Map);
    final dd = Map<String, dynamic>.from((doc['doctor'] ?? {}) as Map);
    final status = '${a['status']}';
    final rx = (a['prescription'] as List? ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    final mode = '${a['mode']}';
    final name = '${doc['name'] ?? 'Doctor'}';
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                PersonAvatar(name, size: 44),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(drName(name), style: text.titleMedium),
                      Text('${dd['specialty'] ?? ''}', style: text.bodySmall),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                statusChip(status),
              ],
            ),
            const SizedBox(height: 6),
            DetailLine(Icons.schedule, fmtApptTime(a['startAt'])),
            DetailLine(modeIcon(mode), modeLabel(mode)),
            if ((a['reason'] ?? '').toString().isNotEmpty)
              DetailLine(Icons.notes, '${a['reason']}'),
            if (status == 'rejected' &&
                (a['rejectReason'] ?? '').toString().isNotEmpty)
              DetailLine(Icons.reply, 'Doctor’s reply: ${a['rejectReason']}'),
            if (status == 'completed') ...[
              if ((a['doctorNote'] ?? '').toString().isNotEmpty)
                Fact('Doctor’s note', '${a['doctorNote']}'),
              if (rx.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text('Prescription', style: text.titleMedium),
                Text(
                  'Added to your medicines automatically',
                  style: text.bodySmall,
                ),
                for (final p in rx)
                  DetailLine(
                    Icons.medication_outlined,
                    '${p['medicine']} ${p['dose'] ?? ''}, ${p['timesPerDay'] ?? 1} times a day for ${p['days'] ?? '?'} days${p['instructions'] != null ? ' (${p['instructions']})' : ''}',
                  ),
              ],
              const SizedBox(height: 10),
              if (a['rating'] == null)
                OutlinedButton.icon(
                  onPressed: () => _rate(a),
                  icon: const Icon(Icons.star_outline_rounded),
                  label: const Text('Rate this visit'),
                )
              else
                Row(
                  children: [
                    Text('Your rating', style: text.bodySmall),
                    const SizedBox(width: 8),
                    Stars((a['rating'] as num).toInt()),
                  ],
                ),
            ],
            if (status == 'accepted' || status == 'completed') ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  OutlinedButton.icon(
                    onPressed: () async {
                      await Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => ChatScreen(
                            appointmentId: '${a['_id']}',
                            title: drName('${doc['name'] ?? 'Doctor'}'),
                            videoUrl: a['videoUrl'] as String?,
                          ),
                        ),
                      );
                      _reload();
                    },
                    icon: Badge(
                      isLabelVisible: (_unread['${a['_id']}'] ?? 0) > 0,
                      label: Text('${_unread['${a['_id']}'] ?? 0}'),
                      child: const Icon(Icons.chat_outlined),
                    ),
                    label: Text(
                      status == 'completed'
                          ? 'Chat history'
                          : 'Chat with doctor',
                    ),
                  ),
                  if (a['videoUrl'] != null)
                    FilledButton.icon(
                      onPressed: () => startVideoCall(
                        context,
                        appointmentId: '${a['_id']}',
                        url: a['videoUrl'] as String?,
                      ),
                      icon: const Icon(Icons.videocam),
                      label: const Text('Join video call'),
                    ),
                ],
              ),
            ],
            if (status == 'pending' || status == 'accepted') ...[
              const SizedBox(height: 8),
              Text(
                status == 'pending'
                    ? 'Waiting for the doctor to confirm.'
                    : 'Confirmed. Please be ready on time.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              TextButton.icon(
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.critical,
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                ),
                onPressed: () => _cancel(a),
                icon: const Icon(Icons.close),
                label: const Text('Cancel appointment'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
