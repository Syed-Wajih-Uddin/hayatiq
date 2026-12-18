import 'dart:async';
import 'dart:typed_data';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import '../core/alarm_plan.dart';
import '../firebase_options.dart'; // created by: flutterfire configure

/// The only file that talks to Firebase Messaging and the notification plugin.
/// Written for flutter_local_notifications 23.x (named arguments).
class PushAndAlarms {
  PushAndAlarms._();
  static final I = PushAndAlarms._();

  final _local = FlutterLocalNotificationsPlugin();
  Future<void>? _init;
  bool _firebaseReady = false;
  bool _askedExact = false;
  StreamSubscription<String>? _tokenSub;

  /// The user tapped a notification. [appointmentId] is null when it has none.
  void Function(String type, String? appointmentId)? onTapped;

  /// The user opened a medicine alarm, or pressed Taken on it.
  void Function(String medicineId, String time, {required bool taken})?
  onMedicine;

  /// A push arrived while the app was open.
  void Function(String type, String? appointmentId)? onReceived;

  static const _callChannel = AndroidNotificationChannel(
    'doctor_calls', // must match call-started in the backend's appointments.js
    'Video calls',
    description: 'A patient has started a video call',
    importance: Importance.max,
  );

  static const _alertChannel = AndroidNotificationChannel(
    'hayatiq_alerts', // must match the default in the backend's fcm.js
    'Updates',
    description: 'Appointments, messages and blood requests',
    importance: Importance.high,
  );

  // Rings like a clock alarm: the phone's alarm tone repeats until someone answers.
  static final _medicineDetails = NotificationDetails(
    android: AndroidNotificationDetails(
      // Android never changes the sound of an existing channel, so a new sound needs a new id.
      'medicine_ringing',
      'Medicine alarms',
      channelDescription: 'Rings at medicine times until you stop it',
      importance: Importance.max,
      priority: Priority.max,
      category: AndroidNotificationCategory.alarm,
      audioAttributesUsage: AudioAttributesUsage.alarm, // uses the alarm volume
      sound: const UriAndroidNotificationSound(
        'content://settings/system/alarm_alert', // the phone's own alarm tone
      ),
      additionalFlags: Int32List.fromList([4]), // FLAG_INSISTENT: repeat the sound
      ongoing: true, // harder to swipe away by accident
      timeoutAfter: 10 * 60 * 1000, // nobody there: stop after 10 minutes
      visibility: NotificationVisibility.private,
      actions: const [
        // Needs ActionBroadcastReceiver in AndroidManifest.xml.
        AndroidNotificationAction('stop', 'Stop'),
        AndroidNotificationAction('taken', 'Taken', showsUserInterface: true),
      ],
    ),
    iOS: const DarwinNotificationDetails(), // iPhone plays it once
  );

  static const _appointmentDetails = NotificationDetails(
    android: AndroidNotificationDetails(
      'alarms',
      'Appointment reminders',
      channelDescription: 'Sounds 10 minutes before an appointment',
      importance: Importance.max,
      priority: Priority.max,
      category: AndroidNotificationCategory.alarm,
      audioAttributesUsage: AudioAttributesUsage.alarm,
      visibility: NotificationVisibility.private,
    ),
    iOS: DarwinNotificationDetails(),
  );

  AndroidFlutterLocalNotificationsPlugin? get _android => _local
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  /// Safe to call many times; the work happens once (and again if it failed).
  Future<void> init() async {
    try {
      await (_init ??= _doInit());
    } catch (_) {
      _init = null;
      rethrow;
    }
  }

  Future<void> _doInit() async {
    await _local.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(),
      ),
      onDidReceiveNotificationResponse: _onResponse,
    );
    await _android?.createNotificationChannel(_callChannel);
    await _android?.createNotificationChannel(_alertChannel);
    await _android?.requestNotificationsPermission();

    // The alert was shown by this plugin, and tapping it started the app.
    final launch = await _local.getNotificationAppLaunchDetails();
    final response = launch?.notificationResponse;
    if ((launch?.didNotificationLaunchApp ?? false) && response != null) {
      _onResponse(response);
    }

    // Alarms must keep working even if Firebase cannot start.
    try {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
      _firebaseReady = true;
    } catch (e) {
      debugPrint('Firebase is not set up, so push is off: $e');
      return;
    }
    FirebaseMessaging.onMessage.listen(_onMessageWhileOpen);
    FirebaseMessaging.onMessageOpenedApp.listen(_openMessage);
    final initial = await FirebaseMessaging.instance.getInitialMessage();
    if (initial != null) _openMessage(initial);
  }

  // ----------------------------------------------------------------------- push

  /// Returns this phone's push token, and sends later ones to [onRefresh].
  Future<String?> pushToken(void Function(String) onRefresh) async {
    if (!_firebaseReady) return null;
    final fm = FirebaseMessaging.instance;
    await fm.requestPermission();
    await _tokenSub?.cancel();
    _tokenSub = fm.onTokenRefresh.listen(onRefresh);
    return fm.getToken();
  }

  /// After this, the phone no longer receives the previous user's notifications.
  Future<void> stopPush() async {
    await _tokenSub?.cancel();
    _tokenSub = null;
    if (_firebaseReady) await FirebaseMessaging.instance.deleteToken();
  }

  void _openMessage(RemoteMessage m) =>
      onTapped?.call('${m.data['type']}', m.data['appointmentId'] as String?);

  // Payload is "type|appointmentId" for pushes and "medicine|id|08:00" for medicines.
  // Appointment alarms have none: tapping one just opens the app.
  void _onResponse(NotificationResponse r) {
    final payload = r.payload;
    if (payload == null || payload.isEmpty) return;
    final p = payload.split('|');
    if (p[0] == 'medicine') {
      if (p.length == 3) {
        onMedicine?.call(p[1], p[2], taken: r.actionId == 'taken');
      }
      return;
    }
    onTapped?.call(p[0], p.length > 1 && p[1].isNotEmpty ? p[1] : null);
  }

  Future<void> _onMessageWhileOpen(RemoteMessage m) async {
    final type = '${m.data['type']}';
    final appointmentId = m.data['appointmentId'] as String?;
    onReceived?.call(type, appointmentId);
    final n = m.notification;
    if (n == null) return;
    // Firebase shows nothing while the app is open, so show it and make the sound ourselves.
    final isCall = type == 'video_call';
    final channel = isCall ? _callChannel : _alertChannel;
    await _local.show(
      id: isCall
          ? _callNotificationId('$appointmentId')
          : _highId('${m.messageId ?? m.hashCode}'),
      title: n.title,
      body: n.body,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          channel.id,
          channel.name,
          channelDescription: channel.description,
          importance: channel.importance,
          priority: isCall ? Priority.max : Priority.high,
          category: isCall ? AndroidNotificationCategory.call : null,
          visibility: NotificationVisibility.private,
        ),
        iOS: const DarwinNotificationDetails(),
      ),
      payload: '$type|${appointmentId ?? ''}',
    );
  }

  Future<void> dismissCall(String id) =>
      _local.cancel(id: _callNotificationId(id));

  int _callNotificationId(String id) => _highId('call:$id');

  // High range, so a push can never replace an alarm (those count up from 1).
  int _highId(String s) => 0x40000000 | (s.hashCode & 0x3fffffff);

  // --------------------------------------------------------------------- alarms

  /// Replaces every scheduled alarm with [alarms].
  Future<void> setAlarms(List<PlannedAlarm> alarms) async {
    await init();
    final exact = alarms.isEmpty || await _exactAllowed();
    await _local.cancelAllPendingNotifications();
    for (var i = 0; i < alarms.length; i++) {
      final a = alarms[i];
      // A one-off time that passed while we were working would throw.
      if (!a.daily && !a.when.isAfter(DateTime.now())) continue;
      await _local.zonedSchedule(
        id: i + 1,
        title: a.title,
        body: a.body,
        // UTC is the same instant and needs no timezone lookup. Daily alarms stay
        // right in Pakistan; a country that changes its clocks needs its own zone.
        scheduledDate: tz.TZDateTime.from(a.when, tz.UTC),
        notificationDetails: a.rings ? _medicineDetails : _appointmentDetails,
        payload: a.rings ? 'medicine|${a.medicineId}|${a.time}' : null,
        androidScheduleMode: exact
            ? AndroidScheduleMode.exactAllowWhileIdle
            : AndroidScheduleMode.inexactAllowWhileIdle,
        matchDateTimeComponents: a.daily ? DateTimeComponents.time : null,
      );
    }
  }

  Future<void> clearAlarms() => _local.cancelAllPendingNotifications();

  /// Android 14+ opens a settings page for this, so ask at most once per app start.
  /// If refused, alarms still ring but may be some minutes late.
  Future<bool> _exactAllowed() async {
    final android = _android;
    if (android == null) return true; // iPhone
    if (await android.canScheduleExactNotifications() ?? false) return true;
    if (_askedExact) return false;
    _askedExact = true;
    return await android.requestExactAlarmsPermission() ?? false;
  }
}
