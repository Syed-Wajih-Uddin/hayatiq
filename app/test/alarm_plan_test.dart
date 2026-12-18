import 'package:flutter_test/flutter_test.dart';
import 'package:hayatiq/core/alarm_plan.dart';

void main() {
  final now = DateTime(2026, 12, 15, 9, 0); // Tuesday, 09:00

  List<PlannedAlarm> plan({
    List<Map<String, dynamic>> meds = const [],
    List<Map<String, dynamic>> appts = const [],
    int max = 60,
  }) => planAlarms(medicines: meds, appointments: appts, now: now, max: max);

  Map<String, dynamic> med(List<String> times, [Map<String, dynamic>? extra]) =>
      {'name': 'Panadol', 'dose': '500 mg', 'times': times, ...?extra};

  test('a medicine without an end date repeats daily from its next time', () {
    final a = plan(meds: [med(['08:00', '20:00'])]);
    expect(a.map((x) => x.when), [
      DateTime(2026, 12, 15, 20),
      DateTime(2026, 12, 16, 8),
    ]);
    expect(a.every((x) => x.daily), isTrue);
    expect(a.first.body, 'Panadol, 500 mg');
  });

  test('a prescription rings exactly as many times as prescribed', () {
    // 5 days, 2 times a day, prescribed at 08:30 today = 10 doses
    final a = plan(
      meds: [
        med(['08:00', '20:00'], {
          'startDate': '2026-12-15T08:30:00',
          'endDate': '2026-12-20T08:30:00',
        }),
      ],
    );
    expect(a.length, 10);
    expect(a.last.when, DateTime(2026, 12, 20, 8));
  });

  test('a course stops at its end date', () {
    final a = plan(
      meds: [
        med(['10:00'], {'endDate': '2026-12-17T09:00:00'}),
      ],
    );
    expect(a.map((x) => x.when.day), [15, 16]);
    expect(a.any((x) => x.daily), isFalse);
  });

  test('a dose already marked as taken does not ring today', () {
    final a = plan(
      meds: [
        med(['10:00'], {
          'log': [
            {'date': '2026-12-15', 'time': '10:00'},
          ],
        }),
      ],
    );
    expect(a.single.when, DateTime(2026, 12, 16, 10));
  });

  test('finished courses and broken times are ignored', () {
    expect(
      plan(
        meds: [
          med(['10:00'], {'endDate': '2026-12-14T09:00:00'}),
          med(['25:00', 'abc', '']),
        ],
      ),
      isEmpty,
    );
  });

  test('only accepted, future appointments ring, 10 minutes before', () {
    Map<String, dynamic> appt(String status, String at) => {
      'status': status,
      'startAt': at,
      'doctor': {'name': 'Ayesha'},
    };
    final a = plan(
      appts: [
        appt('accepted', '2026-12-15T11:00:00'),
        appt('pending', '2026-12-15T12:00:00'),
        appt('cancelled', '2026-12-15T13:00:00'),
        appt('accepted', '2026-12-15T08:00:00'),
      ],
    );
    expect(a.single.when, DateTime(2026, 12, 15, 10, 50));
    expect(a.single.title, 'Appointment at 11:00');
    expect(a.single.body, contains('Dr. Ayesha'));
  });

  test('medicines ring like a clock alarm, appointments sound once', () {
    final a = plan(
      meds: [
        med(['20:00'], {'_id': 'm1'}),
      ],
      appts: [
        {'status': 'accepted', 'startAt': '2026-12-15T11:00:00'},
      ],
    );
    expect(a.first.rings, isTrue);
    expect(a.first.medicineId, 'm1');
    expect(a.first.time, '20:00');
    expect(a.last.rings, isFalse);
  });

  test('a dose answered after midnight belongs to the day before', () {
    expect(doseDate('23:55', DateTime(2026, 12, 16, 0, 5)), '2026-12-15');
    expect(doseDate('08:00', DateTime(2026, 12, 16, 8, 1)), '2026-12-16');
  });

  test('at the phone limit, repeating alarms are kept first', () {
    final a = plan(
      meds: [
        med(['10:00'], {'endDate': '2027-01-30T00:00:00'}),
        med(['22:00']),
      ],
      max: 3,
    );
    expect(a.length, 3);
    expect(a.first.daily, isTrue);
    expect(a[1].when, DateTime(2026, 12, 15, 10));
  });
}
