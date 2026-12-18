import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/api.dart';
import '../../widgets/common.dart';

class _RxRow {
  final medicine = TextEditingController();
  final dose = TextEditingController();
  final days = TextEditingController(text: '5');
  final instructions = TextEditingController();
  int timesPerDay = 2;

  void dispose() {
    medicine.dispose();
    dose.dispose();
    days.dispose();
    instructions.dispose();
  }
}

/// Doctor writes the consultation note and prescription. The prescription becomes
/// medication reminders in the patient's app automatically.
class CompleteVisitScreen extends StatefulWidget {
  final Map<String, dynamic> appointment;
  const CompleteVisitScreen({super.key, required this.appointment});
  @override
  State<CompleteVisitScreen> createState() => _CompleteVisitScreenState();
}

class _CompleteVisitScreenState extends State<CompleteVisitScreen> {
  final _note = TextEditingController();
  final List<_RxRow> _rows = [];
  bool _drafting = false;

  @override
  void dispose() {
    _note.dispose();
    for (final r in _rows) {
      r.dispose();
    }
    super.dispose();
  }

  Future<void> _draftFromChat() async {
    setState(() {
      _drafting = true;
      if (_note.text.trim().isNotEmpty) _note.text = '${_note.text.trim()}\n\n';
    });
    try {
      await for (final ev in Api.I.postStream(
        '/appointments/${widget.appointment['_id']}/summary',
        <String, dynamic>{},
      )) {
        if (!mounted) return;
        if (ev['type'] == 'token') {
          setState(() {
            _note.text = '${_note.text}${ev['text'] ?? ''}';
          });
        } else if (ev['type'] == 'error') {
          snack(context, '${ev['message']}', error: true);
        }
      }
    } catch (e) {
      if (mounted) snack(context, errText(e), error: true);
    } finally {
      if (mounted) {
        setState(() {
          _drafting = false;
        });
      }
    }
  }

  Future<void> _submit() async {
    final rx = <Map<String, dynamic>>[];
    for (final r in _rows) {
      final name = r.medicine.text.trim();
      if (name.isEmpty) continue;
      final days = int.tryParse(r.days.text.trim()) ?? 5;
      rx.add({
        'medicine': name,
        if (r.dose.text.trim().isNotEmpty) 'dose': r.dose.text.trim(),
        'timesPerDay': r.timesPerDay,
        'days': days < 1 ? 1 : days,
        if (r.instructions.text.trim().isNotEmpty)
          'instructions': r.instructions.text.trim(),
      });
    }
    final body = <String, dynamic>{'status': 'completed', 'prescription': rx};
    if (_note.text.trim().isNotEmpty) body['doctorNote'] = _note.text.trim();
    try {
      await Api.I.patch(
        '/appointments/${widget.appointment['_id']}/status',
        body,
      );
      if (!mounted) return;
      snack(
        context,
        rx.isEmpty
            ? 'Visit completed'
            : 'Visit completed. Prescription sent to the patient.',
      );
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) snack(context, errText(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = Map<String, dynamic>.from(
      (widget.appointment['patient'] ?? {}) as Map,
    );
    return Scaffold(
      appBar: AppBar(title: const Text('Complete visit')),
      body: ListView(
        padding: pagePadding(context),
        children: [
          Text(
            'Patient: ${p['name'] ?? ''}',
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          Text(fmtApptTime(widget.appointment['startAt'])),
          const SizedBox(height: 14),
          OutlinedButton.icon(
            onPressed: _drafting ? null : _draftFromChat,
            icon: _drafting
                ? const SizedBox(
                    height: 16,
                    width: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.auto_awesome),
            label: Text(
              _drafting ? 'Drafting…' : 'Draft note from the chat with AI',
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _note,
            minLines: 4,
            maxLines: 8,
            maxLength: 2000,
            decoration: const InputDecoration(
              labelText: 'Consultation note (diagnosis, advice, follow-up)',
              alignLabelWithHint: true,
            ),
          ),
          const SectionTitle('Prescription'),
          for (var i = 0; i < _rows.length; i++) _rxCard(i),
          OutlinedButton.icon(
            onPressed: () {
              setState(() {
                _rows.add(_RxRow());
              });
            },
            icon: const Icon(Icons.add),
            label: const Text('Add medicine'),
          ),
          const SizedBox(height: 18),
          BusyButton(
            label: 'Complete visit',
            icon: Icons.check_circle_outline,
            onPressed: _submit,
          ),
          const SizedBox(height: 8),
          Text(
            'Each medicine becomes a reminder in the patient’s My medicines list.',
            style: Theme.of(context).textTheme.bodySmall,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 20),
        ],
      ),
    );
  }

  Widget _rxCard(int i) {
    final r = _rows[i];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: r.medicine,
                    decoration: const InputDecoration(labelText: 'Medicine'),
                  ),
                ),
                IconButton(
                  onPressed: () {
                    setState(() {
                      _rows.removeAt(i).dispose();
                    });
                  },
                  icon: const Icon(Icons.delete_outline),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: r.dose,
                    decoration: const InputDecoration(
                      labelText: 'Dose (e.g. 500 mg)',
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: DropdownButtonFormField<int>(
                    isExpanded: true,
                    initialValue: r.timesPerDay,
                    decoration: const InputDecoration(labelText: 'Times / day'),
                    items: [
                      for (final n in [1, 2, 3, 4])
                        DropdownMenuItem(value: n, child: Text('$n times')),
                    ],
                    onChanged: (v) {
                      setState(() {
                        r.timesPerDay = v ?? 1;
                      });
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                SizedBox(
                  width: 110,
                  child: TextField(
                    controller: r.days,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Days'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: r.instructions,
                    decoration: const InputDecoration(
                      labelText: 'Instructions (e.g. after meals)',
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
