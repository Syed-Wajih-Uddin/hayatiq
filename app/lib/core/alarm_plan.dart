import '../widgets/common.dart' show dateKey, drName, fmtTime;

/// One alarm the phone should ring. Plain data, so it can be unit tested.
class PlannedAlarm {
  final DateTime when; // phone's local time
  final bool daily; // repeats every day at this time
  final String title;
  final String body;

  /// Set for medicines only, e.g. the medicine's id and "08:00".
  final String? medicineId;
  final String? time;

  const PlannedAlarm({
    required this.when,
    required this.daily,
    required this.title,
    required this.body,
    this.medicineId,
    this.time,
  });

  /// Medicines ring until stopped, like a clock alarm. Appointments sound once.
  bool get rings => medicineId != null;

  String get key =>
      '${when.toIso8601String()}|$daily|$title|$body|$medicineId|$time';
}

/// The day a dose belongs to when its alarm is answered at [now]. An alarm for 23:55
/// answered at 00:05 is yesterday's dose.
String doseDate(String time, DateTime now) {
  final hm = _parseTime(time);
  if (hm == null) return dateKey(now);
  final due = DateTime(now.year, now.month, now.day, hm.$1, hm.$2);
  return dateKey(
    due.isAfter(now) ? DateTime(now.year, now.month, now.day - 1) : now,
  );
}

const appointmentLead = Duration(minutes: 10);
const _horizonDays = 30;

/// Works out every alarm from the patient's medicines and appointments.
///
/// A medicine without an end date becomes one repeating alarm. One with an end date
/// becomes single alarms, because a repeating alarm would keep ringing after the course.
/// Phones limit how many alarms an app may hold, so only the nearest [max] are kept;
/// the rest are added the next time the app opens.
List<PlannedAlarm> planAlarms({
  required List<Map<String, dynamic>> medicines,
  required List<Map<String, dynamic>> appointments,
  required DateTime now,
  int max = 60,
}) {
  final out = <PlannedAlarm>[];
  final today = dateKey(now);

  for (final m in medicines) {
    final start = DateTime.tryParse('${m['startDate']}')?.toLocal();
    final end = DateTime.tryParse('${m['endDate']}')?.toLocal();
    final repeats = end == null && (start == null || !start.isAfter(now));
    final dose = '${m['dose'] ?? ''}'.trim();

    for (final t in (m['times'] as List? ?? [])) {
      final hm = _parseTime('$t');
      if (hm == null) continue;
      final takenToday = (m['log'] as List? ?? []).any(
        (l) => l is Map && l['date'] == today && l['time'] == t,
      );
      for (var i = 0; i < _horizonDays; i++) {
        final day = DateTime(now.year, now.month, now.day + i);
        final when = DateTime(day.year, day.month, day.day, hm.$1, hm.$2);
        // The exact end, not the end of that day: the server sets it to start + days,
        // so ringing for the rest of the last day would add doses nobody prescribed.
        if (end != null && when.isAfter(end)) break;
        if (!when.isAfter(now)) continue;
        if (start != null && when.isBefore(start)) continue;
        if (i == 0 && takenToday) continue;
        out.add(
          PlannedAlarm(
            when: when,
            daily: repeats,
            title: 'Time to take your medicine',
            body: dose.isEmpty ? '${m['name']}' : '${m['name']}, $dose',
            medicineId: '${m['_id']}',
            time: '$t',
          ),
        );
        if (repeats) break;
      }
    }
  }

  for (final a in appointments) {
    if (a['status'] != 'accepted') continue;
    final startAt = DateTime.tryParse('${a['startAt']}')?.toLocal();
    if (startAt == null) continue;
    final when = startAt.subtract(appointmentLead);
    if (!when.isAfter(now)) continue;
    final doctor = a['doctor'];
    final name = doctor is Map ? '${doctor['name'] ?? ''}' : '';
    out.add(
      PlannedAlarm(
        when: when,
        daily: false,
        title: 'Appointment at ${fmtTime(startAt)}',
        body: name.isEmpty
            ? 'Your appointment starts in 10 minutes.'
            : 'With ${drName(name)}, starting in 10 minutes.',
      ),
    );
  }

  // Repeating alarms first: dropping one would silence that medicine completely.
  out.sort((a, b) {
    if (a.daily != b.daily) return a.daily ? -1 : 1;
    return a.when.compareTo(b.when);
  });
  return out.take(max).toList();
}

(int, int)? _parseTime(String s) {
  final p = s.split(':');
  if (p.length != 2) return null;
  final h = int.tryParse(p[0]), m = int.tryParse(p[1]);
  if (h == null || m == null || h < 0 || h > 23 || m < 0 || m > 59) return null;
  return (h, m);
}
