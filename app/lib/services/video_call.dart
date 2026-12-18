import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/api.dart';
import '../core/launch.dart';
import '../state/auth_state.dart';
import '../widgets/common.dart';

/// Opens the Jitsi call. When a patient opens it, the doctor's phone is alerted first.
Future<void> startVideoCall(
  BuildContext context, {
  required String appointmentId,
  required String? url,
}) async {
  if (url == null) return;
  if (context.read<AuthState>().role == 'patient') {
    String? problem = 'We could not alert the doctor. Send a chat message too.';
    try {
      // Sent before the browser opens, because Android may pause this app after that.
      final r = await Api.I
          .post('/appointments/$appointmentId/call-started')
          .timeout(const Duration(seconds: 6));
      problem = ((r['sent'] as num?) ?? 0) > 0
          ? null
          : (r['message'] as String? ?? problem);
    } catch (_) {
      // A failed alert must never stop the patient from joining.
    }
    if (!context.mounted) return;
    if (problem != null) snack(context, problem);
  }
  await openLink(context, url);
}
