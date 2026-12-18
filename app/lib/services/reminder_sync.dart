import 'package:flutter/foundation.dart';

import '../core/alarm_plan.dart';
import '../core/api.dart';
import 'push_and_alarms.dart';

/// Keeps the phone's alarms equal to the patient's medicines and appointments.
/// Once set, alarms ring offline and with the app closed.
class ReminderSync {
  ReminderSync._();
  static final I = ReminderSync._();

  bool _enabled = false;
  bool _running = false;
  bool _again = false;
  String? _applied;

  void start() {
    _enabled = true;
    _applied = null;
    sync();
  }

  Future<void> stop() async {
    _enabled = false;
    await PushAndAlarms.I.clearAlarms();
  }

  /// Call after anything that changes medicines or appointments. Never throws.
  Future<void> sync() async {
    if (!_enabled) return;
    if (_running) {
      _again = true;
      return;
    }
    _running = true;
    try {
      do {
        _again = false;
        await _syncOnce();
      } while (_again && _enabled);
    } catch (e) {
      // Offline or server down: the alarms already on the phone stay as they are.
      debugPrint('Alarms not updated: $e');
    } finally {
      _running = false;
    }
  }

  Future<void> _syncOnce() async {
    final r = await Future.wait([
      Api.I.get('/patient/medications', query: {'active': 'true'}),
      Api.I.get('/appointments'),
    ]);
    final alarms = planAlarms(
      medicines: _items(r[0]),
      appointments: _items(r[1]),
      now: DateTime.now(),
      max: defaultTargetPlatform == TargetPlatform.iOS ? 60 : 400,
    );
    final key = alarms.map((a) => a.key).join('\n');
    if (!_enabled || key == _applied) return;
    _applied = null;
    await PushAndAlarms.I.setAlarms(alarms);
    if (_enabled) {
      _applied = key;
    } else {
      await PushAndAlarms.I.clearAlarms(); // signed out while we were scheduling
    }
  }

  List<Map<String, dynamic>> _items(Map<String, dynamic> r) =>
      (r['items'] as List? ?? [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
}
