import 'dart:async';

import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/theme.dart';
import '../services/reminder_sync.dart';
import 'common.dart';

/// One scheduled dose for today.
class _Dose {
  final Map<String, dynamic> med;
  final String time;
  final bool due;
  final bool taken;
  const _Dose(this.med, this.time, {required this.due, required this.taken});
}

/// The patient's day: doses in time order and the next confirmed visit.
class TodayPlan extends StatefulWidget {
  final VoidCallback onMedicines;
  final VoidCallback onAppointments;
  const TodayPlan({
    super.key,
    required this.onMedicines,
    required this.onAppointments,
  });
  @override
  State<TodayPlan> createState() => _TodayPlanState();
}

class _TodayPlanState extends State<TodayPlan> {
  List<Map<String, dynamic>>? _meds; // null until the first load
  List<Map<String, dynamic>> _visits = [];
  bool _failed = false;
  String? _saving; // the dose being marked
  Timer? _tick;
  Timer? _fetch;

  @override
  void initState() {
    super.initState();
    _load();
    _tick = Timer.periodic(const Duration(seconds: 60), (_) {
      if (mounted) setState(() {});
    });
    _fetch = Timer.periodic(const Duration(minutes: 3), (_) => _load());
  }

  @override
  void dispose() {
    _tick?.cancel();
    _fetch?.cancel();
    super.dispose();
  }

  List<Map<String, dynamic>> _items(Map<String, dynamic> r) =>
      (r['items'] as List? ?? [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();

  Future<void> _load() async {
    try {
      final r = await Future.wait([
        Api.I.get('/patient/medications', query: {'active': 'true'}),
        Api.I.get('/appointments', query: {'status': 'accepted'}),
      ]);
      if (!mounted) return;
      setState(() {
        _meds = _items(r[0]);
        _visits = _items(r[1]);
        _failed = false;
      });
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  List<_Dose> _doses(DateTime now) {
    final today = dateKey(now);
    final out = <_Dose>[];
    for (final m in _meds ?? const <Map<String, dynamic>>[]) {
      final start = DateTime.tryParse('${m['startDate']}')?.toLocal();
      final end = DateTime.tryParse('${m['endDate']}')?.toLocal();
      for (final t in (m['times'] as List? ?? [])) {
        final p = '$t'.split(':');
        if (p.length != 2) continue;
        final at = DateTime(
          now.year,
          now.month,
          now.day,
          int.tryParse(p[0]) ?? 0,
          int.tryParse(p[1]) ?? 0,
        );
        // doses from before the course started or after it ended do not count
        if (start != null && at.isBefore(start)) continue;
        if (end != null && at.isAfter(end)) continue;
        final taken = (m['log'] as List? ?? []).any(
          (l) => l is Map && l['date'] == today && l['time'] == t,
        );
        out.add(_Dose(m, '$t', due: !at.isAfter(now), taken: taken));
      }
    }
    out.sort((a, b) => a.time.compareTo(b.time));
    return out;
  }

  Map<String, dynamic>? _nextVisit(DateTime now) {
    final upcoming = _visits.where((a) {
      final at = DateTime.tryParse('${a['startAt']}')?.toLocal();
      // keep showing a visit for half an hour after it starts
      return at != null && at.isAfter(now.subtract(const Duration(minutes: 30)));
    }).toList()..sort((a, b) => '${a['startAt']}'.compareTo('${b['startAt']}'));
    return upcoming.isEmpty ? null : upcoming.first;
  }

  Future<void> _mark(_Dose d) async {
    final key = '${d.med['_id']}|${d.time}';
    setState(() => _saving = key);
    try {
      await Api.I.post('/patient/medications/${d.med['_id']}/taken', {
        'time': d.time,
        'date': dateKey(DateTime.now()),
      });
      ReminderSync.I.sync();
      await _load();
    } catch (e) {
      if (mounted) snack(context, errText(e), error: true);
    } finally {
      if (mounted) setState(() => _saving = null);
    }
  }

  static const _quiet = Color(0xFFC5DDE1); // 6:1 on the petrol surface

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final now = DateTime.now();
    final doses = _doses(now);
    final taken = doses.where((d) => d.taken).length;
    // What still needs doing comes first; finished doses collapse into the count.
    final open = doses.where((d) => !d.taken).toList();
    final visit = _nextVisit(now);

    String summary;
    if (_meds == null) {
      summary = _failed ? 'Could not load your plan' : 'Loading your plan';
    } else if (doses.isEmpty) {
      summary = visit == null ? 'Nothing scheduled' : 'No medicines today';
    } else if (open.isEmpty) {
      summary = 'All ${doses.length} doses taken';
    } else {
      summary = '$taken of ${doses.length} doses taken';
    }

    return Material(
      color: AppColors.primary,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 12, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Today',
              style: text.headlineSmall?.copyWith(color: Colors.white),
            ),
            Text(summary, style: text.bodyMedium?.copyWith(color: _quiet)),
            if (doses.isNotEmpty) ...[
              const SizedBox(height: 10),
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: LinearProgressIndicator(
                  value: taken / doses.length,
                  minHeight: 6,
                  color: Colors.white,
                  backgroundColor: const Color(0xFF2E707C),
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ],
            if (open.isNotEmpty || visit != null) const SizedBox(height: 8),
            for (final d in open.take(4)) _doseRow(d, text),
            if (open.length > 4)
              _link('See ${open.length - 4} more', widget.onMedicines),
            if (visit != null) _visitRow(visit, text),
            if (_meds != null && doses.isEmpty && visit == null)
              _link('Add a medicine', widget.onMedicines),
            if (_meds == null && _failed) _link('Try again', _load),
          ],
        ),
      ),
    );
  }

  Widget _link(String label, VoidCallback onTap) => TextButton(
    style: TextButton.styleFrom(
      foregroundColor: Colors.white,
      padding: const EdgeInsets.symmetric(horizontal: 4),
    ),
    onPressed: onTap,
    child: Text(label),
  );

  Widget _doseRow(_Dose d, TextTheme text) {
    final dose = '${d.med['dose'] ?? ''}'.trim();
    final busy = _saving == '${d.med['_id']}|${d.time}';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          const Icon(Icons.medication_outlined, color: Colors.white, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  dose.isEmpty ? '${d.med['name']}' : '${d.med['name']} $dose',
                  style: text.titleMedium?.copyWith(color: Colors.white),
                ),
                Text(
                  d.due ? 'Due since ${d.time}' : 'At ${d.time}',
                  style: text.bodySmall?.copyWith(color: _quiet),
                ),
              ],
            ),
          ),
          if (d.due)
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: AppColors.primary,
                disabledBackgroundColor: _quiet,
              ),
              onPressed: _saving != null ? null : () => _mark(d),
              child: Text(busy ? 'Saving' : 'Taken'),
            ),
        ],
      ),
    );
  }

  Widget _visitRow(Map<String, dynamic> a, TextTheme text) {
    final doctor = a['doctor'];
    final name = doctor is Map ? '${doctor['name'] ?? ''}' : '';
    final mode = '${a['mode']}';
    return InkWell(
      onTap: widget.onAppointments,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            Icon(modeIcon(mode), color: Colors.white, size: 22),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name.isEmpty ? 'Next visit' : 'Visit with ${drName(name)}',
                    style: text.titleMedium?.copyWith(color: Colors.white),
                  ),
                  Text(
                    '${fmtApptTime(a['startAt'])}, ${modeLabel(mode).toLowerCase()}',
                    style: text.bodySmall?.copyWith(color: _quiet),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: Colors.white),
          ],
        ),
      ),
    );
  }
}
