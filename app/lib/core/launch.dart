import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../widgets/common.dart';

Future<void> callNumber(BuildContext context, String? number) async {
  if (number == null || number.trim().isEmpty) {
    snack(context, 'No phone number available', error: true);
    return;
  }
  final ok = await launchUrl(Uri(scheme: 'tel', path: number.trim()));
  if (!ok && context.mounted)
    snack(context, 'Could not open the phone dialer', error: true);
}

Future<void> openLink(BuildContext context, String? url) async {
  if (url == null) return;
  final ok = await launchUrl(
    Uri.parse(url),
    mode: LaunchMode.externalApplication,
  );
  if (!ok && context.mounted)
    snack(context, 'Could not open the link', error: true);
}
