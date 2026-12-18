import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../core/api.dart';
import '../../state/auth_state.dart';
import '../../widgets/common.dart';

class _Slot {
  int day;
  String start;
  String end;
  int minutes;
  _Slot(this.day, this.start, this.end, this.minutes);
}

class DoctorProfileTab extends StatefulWidget {
  final Map<String, dynamic> user;
  final void Function(Map<String, dynamic>) onUpdated;
  const DoctorProfileTab({
    super.key,
    required this.user,
    required this.onUpdated,
  });
  @override
  State<DoctorProfileTab> createState() => _DoctorProfileTabState();
}

class _DoctorProfileTabState extends State<DoctorProfileTab> {
  final _qual = TextEditingController();
  final _exp = TextEditingController();
  final _bio = TextEditingController();
  final _city = TextEditingController();
  final _clinic = TextEditingController();
  final _fee = TextEditingController();
  String? _specialty;
  final List<_Slot> _slots = [];

  @override
  void initState() {
    super.initState();
    final d = Map<String, dynamic>.from((widget.user['doctor'] ?? {}) as Map);
    _specialty = d['specialty'] as String?;
    _qual.text = '${d['qualification'] ?? ''}';
    _exp.text = d['experienceYears'] == null ? '' : '${d['experienceYears']}';
    _bio.text = '${d['bio'] ?? ''}';
    _city.text = '${d['city'] ?? ''}';
    _clinic.text = '${d['clinicName'] ?? ''}';
    _fee.text = d['fee'] == null ? '' : '${d['fee']}';
    for (final a in (d['availability'] as List? ?? [])) {
      final m = Map<String, dynamic>.from(a as Map);
      _slots.add(
        _Slot(
          (m['day'] as num).toInt(),
          '${m['start']}',
          '${m['end']}',
          (m['slotMinutes'] as num?)?.toInt() ?? 20,
        ),
      );
    }
  }

  @override
  void dispose() {
    for (final c in [_qual, _exp, _bio, _city, _clinic, _fee]) {
      c.dispose();
    }
    super.dispose();
  }

  String _fmt(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  Future<void> _pickTime(_Slot s, bool isStart) async {
    final cur = (isStart ? s.start : s.end).split(':');
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: int.tryParse(cur[0]) ?? 10,
        minute: int.tryParse(cur[1]) ?? 0,
      ),
    );
    if (t == null) return;
    setState(() {
      if (isStart) {
        s.start = _fmt(t);
      } else {
        s.end = _fmt(t);
      }
    });
  }

  Future<void> _save() async {
    for (final s in _slots) {
      if (s.start.compareTo(s.end) >= 0) {
        snack(
          context,
          'Each availability row needs a start time before the end time',
          error: true,
        );
        return;
      }
    }
    final body = <String, dynamic>{
      if (_specialty != null) 'specialty': _specialty,
      'qualification': _qual.text.trim(),
      'bio': _bio.text.trim(),
      'city': _city.text.trim(),
      'clinicName': _clinic.text.trim(),
      'availability': [
        for (final s in _slots)
          {
            'day': s.day,
            'start': s.start,
            'end': s.end,
            'slotMinutes': s.minutes,
          },
      ],
    };
    final exp = int.tryParse(_exp.text.trim());
    if (exp != null) body['experienceYears'] = exp;
    final fee = int.tryParse(_fee.text.trim());
    if (fee != null) body['fee'] = fee;
    try {
      final r = await Api.I.put('/doctor/profile', body);
      if (!mounted) return;
      widget.onUpdated(Map<String, dynamic>.from(r['user'] as Map));
      snack(context, 'Profile saved. Patients now see your new availability.');
    } catch (e) {
      if (mounted) snack(context, errText(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.read<AuthState>();
    return ListView(
      padding: pagePadding(context),
      children: [
        DropdownButtonFormField<String>(
          isExpanded: true,
          initialValue: specialties.contains(_specialty) ? _specialty : null,
          decoration: const InputDecoration(labelText: 'Specialty'),
          items: [
            for (final s in specialties)
              DropdownMenuItem(
                value: s,
                child: Text(s, overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: (v) {
            setState(() {
              _specialty = v;
            });
          },
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _qual,
          decoration: const InputDecoration(labelText: 'Qualification'),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _exp,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Experience (years)',
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: _fee,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Fee (Rs)'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _clinic,
          decoration: const InputDecoration(labelText: 'Clinic / hospital'),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _city,
          decoration: const InputDecoration(labelText: 'City'),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _bio,
          maxLength: 600,
          minLines: 2,
          maxLines: 5,
          decoration: const InputDecoration(
            labelText: 'About you (shown to patients)',
          ),
        ),
        const SectionTitle('Weekly availability'),
        const Text('Patients can book slots inside these hours.'),
        const SizedBox(height: 8),
        for (var i = 0; i < _slots.length; i++) _slotRow(i),
        OutlinedButton.icon(
          onPressed: () {
            setState(() {
              _slots.add(_Slot(1, '10:00', '14:00', 20));
            });
          },
          icon: const Icon(Icons.add),
          label: const Text('Add availability'),
        ),
        const SizedBox(height: 16),
        BusyButton(label: 'Save profile', icon: Icons.save, onPressed: _save),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: () => auth.logout(),
          icon: const Icon(Icons.logout),
          label: const Text('Sign out'),
        ),
        const SizedBox(height: 20),
      ],
    );
  }

  Widget _slotRow(int i) {
    final s = _slots[i];
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<int>(
                    isExpanded: true,
                    initialValue: s.day,
                    decoration: const InputDecoration(
                      labelText: 'Day',
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                    ),
                    items: [
                      for (var d = 0; d < 7; d++)
                        DropdownMenuItem(
                          value: d,
                          child: Text(
                            weekdayLong[d],
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (v) {
                      setState(() {
                        s.day = v ?? 1;
                      });
                    },
                  ),
                ),
                const SizedBox(width: 10),
                SizedBox(
                  width: 112,
                  child: DropdownButtonFormField<int>(
                    isExpanded: true,
                    initialValue: s.minutes,
                    decoration: const InputDecoration(
                      labelText: 'Slot',
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                    ),
                    items: [
                      for (final m in [10, 15, 20, 30, 45, 60])
                        DropdownMenuItem(value: m, child: Text('$m min')),
                    ],
                    onChanged: (v) {
                      setState(() {
                        s.minutes = v ?? 20;
                      });
                    },
                  ),
                ),
                IconButton(
                  tooltip: 'Remove',
                  onPressed: () {
                    setState(() {
                      _slots.removeAt(i);
                    });
                  },
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _pickTime(s, true),
                      icon: const Icon(Icons.schedule, size: 18),
                      label: Text('From ${s.start}'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _pickTime(s, false),
                      icon: const Icon(Icons.schedule, size: 18),
                      label: Text('To ${s.end}'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
