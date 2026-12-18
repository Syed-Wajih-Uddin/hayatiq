import 'package:flutter/material.dart';

import '../../widgets/ui.dart';
import '../../core/theme.dart';
import '../../core/api.dart';
import '../../services/reminder_sync.dart';
import '../../widgets/common.dart';

class MedicationsScreen extends StatefulWidget {
  const MedicationsScreen({super.key});
  @override
  State<MedicationsScreen> createState() => _MedicationsScreenState();
}

class _MedicationsScreenState extends State<MedicationsScreen> {
  late Future<List<Map<String, dynamic>>> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<Map<String, dynamic>>> _load() async {
    final r = await Api.I.get('/patient/medications');
    return (r['items'] as List? ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
  }

  void _reload() {
    ReminderSync.I.sync(); // a medicine was added, removed or taken
    setState(() {
      _future = _load();
    });
  }

  bool _takenToday(Map<String, dynamic> m, String time) {
    final today = dateKey(DateTime.now());
    return (m['log'] as List? ?? []).any(
      (l) => l is Map && l['date'] == today && l['time'] == time,
    );
  }

  Future<void> _markTaken(Map<String, dynamic> m, String time) async {
    if (_takenToday(m, time)) return;
    try {
      await Api.I.post('/patient/medications/${m['_id']}/taken', {
        'time': time,
        'date': dateKey(DateTime.now()),
      });
      if (mounted) {
        snack(context, 'Marked as taken');
        _reload();
      }
    } catch (e) {
      if (mounted) snack(context, errText(e), error: true);
    }
  }

  Future<void> _delete(Map<String, dynamic> m) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Remove ${m['name']}?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Keep'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final r = await withLoading<Map<String, dynamic>>(
      context,
      'Removing…',
      () => Api.I.delete('/patient/medications/${m['_id']}'),
    );
    if (r != null) _reload();
  }

  Future<void> _add() async {
    final added = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const _AddMedicineSheet(),
    );
    if (added == true) _reload();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('My medicines')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _add,
        icon: const Icon(Icons.add),
        label: const Text('Add medicine'),
      ),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done)
            return const Center(child: CircularProgressIndicator());
          if (snap.hasError)
            return ErrorRetry(message: errText(snap.error!), onRetry: _reload);
          final items = snap.data!;
          if (items.isEmpty)
            return const EmptyState(
              icon: Icons.medication_outlined,
              title: 'No medicines yet',
              message:
                  'Prescriptions from your doctor appear here automatically. You can also add your own.',
            );
          return RefreshIndicator(
            onRefresh: () async => _reload(),
            child: ListView.builder(
              padding: pagePadding(context, bottom: 96),
              itemCount: items.length,
              itemBuilder: (context, i) {
                final m = items[i];
                final times = (m['times'] as List? ?? [])
                    .map((e) => '$e')
                    .toList();
                final text = Theme.of(context).textTheme;
                final dose = '${m['dose'] ?? ''}'.trim();
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Panel(
                    padding: const EdgeInsets.fromLTRB(16, 12, 8, 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const IconTile(Icons.medication_outlined),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('${m['name']}', style: text.titleMedium),
                                  if (dose.isNotEmpty)
                                    Text(dose, style: text.bodySmall),
                                ],
                              ),
                            ),
                            IconButton(
                              tooltip: 'Remove ${m['name']}',
                              color: AppColors.muted,
                              icon: const Icon(Icons.delete_outline),
                              onPressed: () => _delete(m),
                            ),
                          ],
                        ),
                        if (m['source'] == 'prescription')
                          const DetailLine(
                            Icons.verified_outlined,
                            'Prescribed by your doctor',
                          ),
                        if ((m['instructions'] ?? '').toString().isNotEmpty)
                          DetailLine(Icons.notes, '${m['instructions']}'),
                        if (m['endDate'] != null)
                          DetailLine(
                            Icons.event_outlined,
                            'Until ${fmtDateTime(m['endDate']).split(',').first}',
                          ),
                        const SizedBox(height: 12),
                        Text(
                          'Today’s doses. Tap one when you have taken it.',
                          style: text.bodySmall,
                        ),
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 8,
                          children: [
                            for (final t in times)
                              FilterChip(
                                label: Text(_takenToday(m, t) ? '$t taken' : t),
                                avatar: _takenToday(m, t)
                                    ? null
                                    : const Icon(Icons.schedule, size: 18),
                                selected: _takenToday(m, t),
                                onSelected: (_) => _markTaken(m, t),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}

class _AddMedicineSheet extends StatefulWidget {
  const _AddMedicineSheet();
  @override
  State<_AddMedicineSheet> createState() => _AddMedicineSheetState();
}

class _AddMedicineSheetState extends State<_AddMedicineSheet> {
  final _name = TextEditingController();
  final _dose = TextEditingController();
  final _days = TextEditingController();
  final List<String> _times = [];

  @override
  void dispose() {
    _name.dispose();
    _dose.dispose();
    _days.dispose();
    super.dispose();
  }

  Future<void> _addTime() async {
    final t = await showTimePicker(
      context: context,
      initialTime: const TimeOfDay(hour: 8, minute: 0),
    );
    if (t == null) return;
    final s =
        '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
    if (!_times.contains(s)) {
      setState(() {
        _times.add(s);
        _times.sort();
      });
    }
  }

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) {
      snack(context, 'Enter the medicine name', error: true);
      return;
    }
    if (_times.isEmpty) {
      snack(context, 'Add at least one time', error: true);
      return;
    }
    final body = <String, dynamic>{'name': _name.text.trim(), 'times': _times};
    if (_dose.text.trim().isNotEmpty) body['dose'] = _dose.text.trim();
    final days = int.tryParse(_days.text.trim());
    if (days != null && days > 0)
      body['endDate'] = DateTime.now()
          .add(Duration(days: days))
          .toUtc()
          .toIso8601String();
    try {
      await Api.I.post('/patient/medications', body);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) snack(context, errText(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        20 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Add a medicine',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _name,
              decoration: const InputDecoration(labelText: 'Medicine name'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _dose,
              decoration: const InputDecoration(
                labelText: 'Dose',
                hintText: '500 mg',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _days,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'For how many days? (optional)',
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              children: [
                for (final t in _times)
                  InputChip(
                    label: Text(t),
                    onDeleted: () {
                      setState(() {
                        _times.remove(t);
                      });
                    },
                  ),
                ActionChip(
                  avatar: const Icon(Icons.add_alarm),
                  label: const Text('Add time'),
                  onPressed: _addTime,
                ),
              ],
            ),
            const SizedBox(height: 14),
            BusyButton(label: 'Add medicine', onPressed: _save),
          ],
        ),
      ),
    );
  }
}
