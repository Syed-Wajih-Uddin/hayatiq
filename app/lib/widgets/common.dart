import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/theme.dart';
import 'ui.dart';

String errText(Object e) =>
    e is ApiException ? e.message : 'Something went wrong. Please try again.';

void snack(BuildContext context, String message, {bool error = false}) {
  final m = ScaffoldMessenger.of(context);
  m.hideCurrentSnackBar();
  m.showSnackBar(
    SnackBar(
      content: Row(
        children: [
          Icon(
            error ? Icons.error_outline : Icons.check_circle_outline,
            color: Colors.white,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(child: Text(message)),
        ],
      ),
      backgroundColor: error ? AppColors.critical : null,
      behavior: SnackBarBehavior.floating,
    ),
  );
}

/// Filled button that shows a spinner while its async action runs.
class BusyButton extends StatefulWidget {
  final String label;
  final Future<void> Function() onPressed;
  final IconData? icon;
  final Color? color;
  const BusyButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.color,
  });

  @override
  State<BusyButton> createState() => _BusyButtonState();
}

class _BusyButtonState extends State<BusyButton> {
  bool _busy = false;

  Future<void> _run() async {
    setState(() => _busy = true);
    try {
      await widget.onPressed();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final Widget child = _busy
        ? const SizedBox(
            height: 20,
            width: 20,
            child: CircularProgressIndicator(strokeWidth: 2.5),
          )
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.icon != null) ...[
                Icon(widget.icon, size: 20),
                const SizedBox(width: 8),
              ],
              Flexible(child: Text(widget.label)),
            ],
          );
    // A minimum height, not a fixed one, so large text sizes are never cut off.
    return SizedBox(
      width: double.infinity,
      child: FilledButton(
        style: FilledButton.styleFrom(
          backgroundColor: widget.color,
          minimumSize: const Size(64, 52),
        ),
        onPressed: _busy ? null : _run,
        child: child,
      ),
    );
  }
}

class SectionTitle extends StatelessWidget {
  final String text;
  const SectionTitle(this.text, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(2, 24, 2, 10),
    child: Semantics(
      header: true,
      child: Text(text, style: Theme.of(context).textTheme.titleLarge),
    ),
  );
}

class ErrorRetry extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const ErrorRetry({super.key, required this.message, required this.onRetry});
  @override
  Widget build(BuildContext context) => EmptyState(
    icon: Icons.cloud_off_outlined,
    title: 'This did not load',
    message: message,
    action: OutlinedButton.icon(
      onPressed: onRetry,
      icon: const Icon(Icons.refresh),
      label: const Text('Try again'),
    ),
  );
}

const bloodGroups = ['A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-'];
const specialties = [
  'General Medicine',
  'Dermatology',
  'Cardiology',
  'Pulmonology',
  'Ophthalmology',
  'Pediatrics',
  'Gynecology',
  'Orthopedics',
  'ENT',
  'Neurology',
  'Psychiatry',
  'Endocrinology',
  'General Surgery',
  'Dentistry',
];

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// "07 Dec 2026, 14:05" from an ISO string.
String fmtDateTime(dynamic iso) {
  final d = DateTime.tryParse('$iso')?.toLocal();
  if (d == null) return '';
  final hh = d.hour.toString().padLeft(2, '0'),
      mm = d.minute.toString().padLeft(2, '0');
  return '${d.day.toString().padLeft(2, '0')} ${_months[d.month - 1]} ${d.year}, $hh:$mm';
}

Color riskColor(String level) {
  switch (level) {
    case 'high':
      return AppColors.critical;
    case 'medium':
    case 'moderate':
      return AppColors.caution;
    default:
      return AppColors.positive;
  }
}

/// Shows a blocking progress dialog while [job] runs. Returns null (and shows an error) on failure.
Future<T?> withLoading<T>(
  BuildContext context,
  String message,
  Future<T> Function() job,
) async {
  final nav = Navigator.of(context, rootNavigator: true);
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => PopScope(
      canPop: false,
      child: AlertDialog(
        content: Row(
          children: [
            const CircularProgressIndicator(),
            const SizedBox(width: 20),
            Expanded(child: Text(message)),
          ],
        ),
      ),
    ),
  );
  try {
    return await job();
  } catch (e) {
    if (context.mounted) snack(context, errText(e), error: true);
    return null;
  } finally {
    nav.pop();
  }
}

final RegExp _emoji = RegExp(
  '[\\u{1F000}-\\u{1FAFF}\\u{2600}-\\u{27BF}\\u{2B00}-\\u{2BFF}\\u{2300}-\\u{23FF}\\u{FE0F}]',
  unicode: true,
);

/// Removes emojis from text we did not write (AI answers, older notifications).
String cleanText(String s) =>
    s.replaceAll(_emoji, '').replaceAll(RegExp(r' {2,}'), ' ').trim();

/// Very small markdown subset (**bold**, "- " bullets, headings) for AI replies.
Widget richMessage(String text, {TextStyle? style}) {
  var t = cleanText(text)
      .replaceAll(RegExp(r'^#+\s*', multiLine: true), '')
      .replaceAllMapped(RegExp(r'^\s*[-*]\s+', multiLine: true), (_) => '• ');
  final spans = <TextSpan>[];
  var last = 0;
  for (final m in RegExp(r'\*\*(.+?)\*\*').allMatches(t)) {
    if (m.start > last) spans.add(TextSpan(text: t.substring(last, m.start)));
    spans.add(
      TextSpan(
        text: m.group(1),
        style: const TextStyle(fontWeight: FontWeight.w700),
      ),
    );
    last = m.end;
  }
  if (last < t.length) spans.add(TextSpan(text: t.substring(last)));
  return Text.rich(TextSpan(style: style, children: spans));
}

String timeAgo(dynamic iso) {
  final d = DateTime.tryParse('$iso')?.toLocal();
  if (d == null) return '';
  final diff = DateTime.now().difference(d);
  if (diff.inMinutes < 1) return 'just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes} min ago';
  if (diff.inHours < 24) return '${diff.inHours} h ago';
  return '${diff.inDays} d ago';
}

String timeLeft(dynamic iso) {
  final d = DateTime.tryParse('$iso')?.toLocal();
  if (d == null) return '';
  final diff = d.difference(DateTime.now());
  if (diff.isNegative) return 'expired';
  if (diff.inHours >= 1)
    return 'expires in ${diff.inHours}h ${diff.inMinutes % 60}m';
  return 'expires in ${diff.inMinutes} min';
}

Color urgencyColor(String u) {
  if (u == 'emergency') return AppColors.critical;
  if (u == 'urgent') return AppColors.caution;
  return AppColors.info;
}

String urgencyLabel(String u) =>
    {'emergency': 'Emergency', 'urgent': 'Urgent', 'planned': 'Planned'}[u] ??
    u;

Color responseColor(String s) {
  if (s == 'available' || s == 'can_donate') return AppColors.positive;
  if (s == 'partial') return AppColors.caution;
  return AppColors.muted;
}

String responseLabel(String s) =>
    {
      'available': 'Available',
      'partial': 'Partly available',
      'unavailable': 'Not available',
      'can_donate': 'Can donate',
    }[s] ??
    s;

String mapsLinkFor(dynamic lat, dynamic lng) =>
    'https://www.google.com/maps?q=$lat,$lng';

const weekdayShort = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];

String dateKey(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
String fmtTime(DateTime d) =>
    '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

/// "Mon 8 Dec, 10:20" in the phone's local time.
String fmtApptTime(dynamic iso) {
  final d = DateTime.tryParse('$iso')?.toLocal();
  if (d == null) return '';
  return '${weekdayShort[d.weekday % 7]} ${d.day} ${_months[d.month - 1]}, ${fmtTime(d)}';
}

String drName(String n) => n.toLowerCase().startsWith('dr') ? n : 'Dr. $n';

int? ageFromDob(dynamic dob) {
  final d = DateTime.tryParse('$dob');
  if (d == null) return null;
  final now = DateTime.now();
  var a = now.year - d.year;
  if (now.month < d.month || (now.month == d.month && now.day < d.day)) a--;
  return a;
}

Color apptStatusColor(String s) {
  switch (s) {
    case 'accepted':
      return AppColors.positive;
    case 'completed':
      return AppColors.info;
    case 'pending':
      return AppColors.caution;
    default:
      return AppColors.muted;
  }
}

String apptStatusLabel(String s) =>
    {
      'pending': 'Awaiting reply',
      'accepted': 'Confirmed',
      'completed': 'Completed',
      'rejected': 'Declined',
      'cancelled': 'Cancelled',
    }[s] ??
    s;

IconData modeIcon(String mode) => switch (mode) {
  'video' => Icons.videocam_outlined,
  'chat' => Icons.chat_outlined,
  _ => Icons.local_hospital_outlined,
};

String modeLabel(String mode) =>
    {'in_person': 'In person', 'chat': 'Chat', 'video': 'Video'}[mode] ?? mode;

Widget statusChip(String s) =>
    StatusTag(apptStatusLabel(s), color: apptStatusColor(s));

const weekdayLong = [
  'Sunday',
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
];
