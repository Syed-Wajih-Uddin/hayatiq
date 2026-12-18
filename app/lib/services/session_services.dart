import 'package:flutter/material.dart';

import '../core/alarm_plan.dart';
import '../core/api.dart';
import '../core/launch.dart';
import '../screens/patient/medications_screen.dart';
import '../screens/shared/notifications_screen.dart';
import '../state/auth_state.dart';
import '../widgets/common.dart';
import 'push_and_alarms.dart';
import 'reminder_sync.dart';

/// Lets notifications open screens when there is no BuildContext at hand.
final navigatorKey = GlobalKey<NavigatorState>();

/// Starts and stops push (everyone) and alarms (patients) as people sign in and out.
class SessionServices with WidgetsBindingObserver {
  SessionServices._();
  static final I = SessionServices._();

  late AuthState _auth;
  String? _current; // "role:id" of the signed-in user
  String? _pendingCall; // call alert tapped while signed out
  String? _sentToken;
  bool _dialogOpen = false;

  bool get _isDoctor => _auth.loggedIn && _auth.role == 'doctor';

  void attach(AuthState auth) {
    _auth = auth;
    auth.beforeLogout = _beforeLogout;
    auth.addListener(_onAuthChanged);
    WidgetsBinding.instance.addObserver(this);
    PushAndAlarms.I
      ..onTapped = _onTapped
      ..onMedicine = _onMedicine
      ..onReceived = _onReceived;
  }

  void _onAuthChanged() {
    final u = _auth.user;
    final next = u == null ? null : '${_auth.role}:${u['_id'] ?? u['id']}';
    if (next == _current) return;
    _current = next;
    _sentToken = null; // the server must learn that this phone has a new user
    // If the session merely expired, alarms are left on: a patient should not miss a dose
    // because a login ran out. Signing out on purpose clears them in _beforeLogout.
    if (next != null) _start();
  }

  Future<void> _start() async {
    try {
      await PushAndAlarms.I.init();
    } catch (e) {
      debugPrint('Notifications could not start: $e');
      return;
    }
    if (_auth.role == 'patient') {
      ReminderSync.I.start();
    } else {
      await _quietly(ReminderSync.I.stop);
    }
    final call = _pendingCall;
    _pendingCall = null;
    if (call != null && _isDoctor) joinCall(call);
    await _registerPhone();
  }

  void _onTapped(String type, String? appointmentId) {
    if (type == 'video_call' && appointmentId != null) {
      joinCall(appointmentId);
    } else if (_auth.loggedIn) {
      navigatorKey.currentState?.push(
        MaterialPageRoute(builder: (_) => const NotificationsScreen()),
      );
    }
  }

  Future<void> _onMedicine(
    String medicineId,
    String time, {
    required bool taken,
  }) async {
    if (!_auth.loggedIn || _auth.role != 'patient') return;
    String? error;
    if (taken) {
      try {
        await Api.I.post('/patient/medications/$medicineId/taken', {
          'time': time,
          'date': doseDate(time, DateTime.now()),
        });
        ReminderSync.I.sync();
      } catch (e) {
        error = 'Not saved as taken: ${errText(e)}';
      }
    }
    final context = navigatorKey.currentContext;
    if (context == null || !context.mounted) return;
    if (taken) snack(context, error ?? 'Marked as taken', error: error != null);
    navigatorKey.currentState?.push(
      MaterialPageRoute(builder: (_) => const MedicationsScreen()),
    );
  }

  void _onReceived(String type, String? appointmentId) {
    if (type == 'video_call' && appointmentId != null) {
      _promptToJoin(appointmentId);
    } else if (type.startsWith('appointment')) {
      ReminderSync.I.sync(); // accepted, cancelled, or a new prescription
    }
  }

  Future<void> _registerPhone() => _quietly(() async {
    final token = await PushAndAlarms.I.pushToken(
      (t) => _quietly(() => _saveToken(t)),
    );
    if (token != null && token != _sentToken) await _saveToken(token);
  });

  Future<void> _saveToken(String token) async {
    if (!_auth.loggedIn) return;
    await Api.I.post('/notifications/fcm-token', {'token': token});
    _sentToken = token;
  }

  Future<void> _beforeLogout() async {
    await _quietly(ReminderSync.I.stop);
    final token = _sentToken;
    _sentToken = null;
    if (token != null) {
      await _quietly(() => Api.I.delete('/notifications/fcm-token', {'token': token}));
    }
    await _quietly(PushAndAlarms.I.stopPush);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    ReminderSync.I.sync(); // does nothing unless a patient is signed in
    if (_auth.loggedIn && _sentToken == null) _registerPhone(); // retry
  }

  // ---------------------------------------------------------------- doctor joins

  Future<void> _promptToJoin(String appointmentId) async {
    final context = navigatorKey.currentContext;
    if (context == null || _dialogOpen || !_isDoctor) return;
    _dialogOpen = true;
    final join = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.videocam),
        title: const Text('Patient is waiting'),
        content: const Text('A patient has started a video call.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Not now'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Join now'),
          ),
        ],
      ),
    );
    _dialogOpen = false;
    if (join == true) await joinCall(appointmentId);
  }

  Future<void> joinCall(String appointmentId) async {
    if (!_isDoctor) {
      if (!_auth.loggedIn) _pendingCall = appointmentId; // opened after sign-in
      return;
    }
    await _quietly(() => PushAndAlarms.I.dismissCall(appointmentId));
    String? url;
    String? error;
    try {
      final r = await Api.I.get('/appointments', query: {'status': 'accepted'});
      for (final a in (r['items'] as List? ?? [])) {
        if (a is Map && '${a['_id']}' == appointmentId) {
          url = a['videoUrl'] as String?;
        }
      }
      if (url == null) error = 'This video call is no longer available.';
    } catch (e) {
      error = errText(e);
    }
    final context = navigatorKey.currentContext;
    if (context == null || !context.mounted) return;
    if (error != null) {
      snack(context, error, error: true);
    } else {
      await openLink(context, url);
    }
  }

  Future<void> _quietly(Future<Object?> Function() job) async {
    try {
      await job();
    } catch (e) {
      debugPrint('Notifications: $e');
    }
  }
}
