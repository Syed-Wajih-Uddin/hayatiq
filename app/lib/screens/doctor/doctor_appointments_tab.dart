import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../widgets/ui.dart';
import '../../core/theme.dart';
import '../../core/api.dart';
import '../../core/launch.dart';
import '../shared/chat_screen.dart';
import '../../widgets/common.dart';
import 'complete_visit_screen.dart';
import 'patient_record_screen.dart';

class DoctorAppointmentsTab extends StatefulWidget {
  const DoctorAppointmentsTab({super.key});
  @override
  State<DoctorAppointmentsTab> createState() => _DoctorAppointmentsTabState();
}

class _DoctorAppointmentsTabState extends State<DoctorAppointmentsTab> {
  String _view = 'pending'; // pending | accepted | completed
  List<Map<String, dynamic>> _items = [];
  Map<String, dynamic>? _stats;
  Map<String, int> _unread = {};
  bool _loading = true;
  String? _error;
  Timer? _timer;
  final Set<String> _seenPending = {};
  bool _first = true;

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(
      const Duration(seconds: 15),
      (_) => _load(silent: true),
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
      });
    }
    try {
      final q = <String, dynamic>{'status': _view};
      if (_view == 'accepted') q['upcoming'] = 'true';
      final results = await Future.wait([
        Api.I.get('/appointments', query: q),
        Api.I.get('/doctor/stats'),
        Api.I.get('/appointments/unread-counts'),
      ]);
      final items = (results[0]['items'] as List? ?? [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      if (!mounted) return;
      if (_view == 'pending') {
        final fresh = items
            .where((i) => !_seenPending.contains('${i['_id']}'))
            .toList();
        if (!_first && fresh.isNotEmpty) {
          HapticFeedback.mediumImpact();
          final p = Map<String, dynamic>.from(
            (fresh.first['patient'] ?? {}) as Map,
          );
          snack(
            context,
            'New appointment request from ${p['name'] ?? 'a patient'}',
          );
        }
        _seenPending.addAll(items.map((i) => '${i['_id']}'));
        _first = false;
      }
      setState(() {
        _items = items;
        _stats = results[1];
        _unread = {
          for (final e in ((results[2]['counts'] ?? {}) as Map).entries)
            '${e.key}': (e.value as num).toInt(),
        };
        _error = null;
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          if (!silent || _items.isEmpty) _error = errText(e);
        });
      }
    }
  }

  Future<void> _accept(Map<String, dynamic> a) async {
    final r = await withLoading<Map<String, dynamic>>(
      context,
      'Accepting…',
      () => Api.I.patch('/appointments/${a['_id']}/status', {
        'status': 'accepted',
      }),
    );
    if (r != null) _load(silent: true);
  }

  Future<void> _reject(Map<String, dynamic> a) async {
    final c = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Decline this request?'),
        content: TextField(
          controller: c,
          maxLength: 200,
          decoration: const InputDecoration(
            labelText: 'Reason / message to patient (optional)',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Back'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Decline'),
          ),
        ],
      ),
    );
    final reason = c.text.trim();
    c.dispose();
    if (ok != true || !mounted) return;
    final body = <String, dynamic>{'status': 'rejected'};
    if (reason.isNotEmpty) body['rejectReason'] = reason;
    final r = await withLoading<Map<String, dynamic>>(
      context,
      'Declining…',
      () => Api.I.patch('/appointments/${a['_id']}/status', body),
    );
    if (r != null) _load(silent: true);
  }

  Future<void> _complete(Map<String, dynamic> a) async {
    final done = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => CompleteVisitScreen(appointment: a)),
    );
    if (done == true) _load(silent: true);
  }

  void _record(Map<String, dynamic> a) {
    final p = Map<String, dynamic>.from((a['patient'] ?? {}) as Map);
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PatientRecordScreen(
          patientId: '${p['_id']}',
          patientName: '${p['name']}',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = _stats;
    return Column(
      children: [
        if (s != null)
          Padding(
            padding: pagePadding(context, bottom: 0),
            child: Row(
              children: [
                _stat(
                  'Requests',
                  '${s['pendingRequests']}',
                  AppColors.caution,
                ),
                _stat(
                  'Today',
                  '${s['todayAppointments']}',
                  AppColors.positive,
                ),
                _stat(
                  'Patients',
                  '${s['totalPatients']}',
                  AppColors.info,
                ),
              ],
            ),
          ),
        Padding(
          padding: pagePadding(context, bottom: 4),
          child: SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'pending', label: Text('Requests')),
              ButtonSegment(value: 'accepted', label: Text('Upcoming')),
              ButtonSegment(value: 'completed', label: Text('Done')),
            ],
            selected: {_view},
            onSelectionChanged: (v) {
              setState(() {
                _view = v.first;
              });
              _load();
            },
          ),
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
              ? ErrorRetry(message: _error!, onRetry: _load)
              : _items.isEmpty
              ? EmptyState(
                  icon: Icons.event_note_outlined,
                  title: _view == 'pending'
                      ? 'No pending requests'
                      : _view == 'accepted'
                      ? 'No upcoming appointments'
                      : 'No completed visits yet',
                )
              : RefreshIndicator(
                  onRefresh: () => _load(silent: true),
                  child: ListView.builder(
                    padding: pagePadding(context),
                    itemCount: _items.length,
                    itemBuilder: (_, i) => _card(_items[i]),
                  ),
                ),
        ),
      ],
    );
  }

  Widget _stat(String label, String value, Color c) => Expanded(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Panel(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: Theme.of(context).textTheme.bodySmall),
            Text(
              value,
              style: Theme.of(context).textTheme.headlineSmall
                  ?.copyWith(color: c),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _card(Map<String, dynamic> a) {
    final p = Map<String, dynamic>.from((a['patient'] ?? {}) as Map);
    final pp = Map<String, dynamic>.from((p['patient'] ?? {}) as Map);
    final status = '${a['status']}';
    final mode = '${a['mode']}';
    final name = '${p['name'] ?? 'Patient'}';
    final text = Theme.of(context).textTheme;
    final facts = [
      if (pp['gender'] != null) '${pp['gender']}',
      if (pp['bloodGroup'] != null) 'blood group ${pp['bloodGroup']}',
    ].join(', ');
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
                      Text(name, style: text.titleMedium),
                      if (facts.isNotEmpty) Text(facts, style: text.bodySmall),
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
            const SizedBox(height: 8),
            if (status == 'accepted' || status == 'completed')
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Wrap(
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
                              title: '${p['name'] ?? 'Patient'}',
                              videoUrl: a['videoUrl'] as String?,
                            ),
                          ),
                        );
                        _load(silent: true);
                      },
                      icon: Badge(
                        isLabelVisible: (_unread['${a['_id']}'] ?? 0) > 0,
                        label: Text('${_unread['${a['_id']}'] ?? 0}'),
                        child: const Icon(Icons.chat_outlined),
                      ),
                      label: Text(
                        status == 'completed' ? 'Chat history' : 'Chat',
                      ),
                    ),
                    if (a['videoUrl'] != null)
                      FilledButton.icon(
                        onPressed: () =>
                            openLink(context, a['videoUrl'] as String),
                        icon: const Icon(Icons.videocam),
                        label: const Text('Video call'),
                      ),
                  ],
                ),
              ),
            if (status == 'pending')
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => _reject(a),
                      child: const Text('Decline'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      onPressed: () => _accept(a),
                      child: const Text('Accept'),
                    ),
                  ),
                ],
              ),
            if (status == 'accepted')
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _record(a),
                      icon: const Icon(Icons.folder_open),
                      label: const Text('Patient record'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () => _complete(a),
                      icon: const Icon(Icons.check),
                      label: const Text('Complete'),
                    ),
                  ),
                ],
              ),
            if (status == 'completed')
              OutlinedButton.icon(
                onPressed: () => _record(a),
                icon: const Icon(Icons.folder_open),
                label: const Text('Patient record'),
              ),
          ],
        ),
      ),
    );
  }
}
