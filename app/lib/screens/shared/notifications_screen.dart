import 'package:flutter/material.dart';

import 'package:provider/provider.dart';

import '../../widgets/ui.dart';
import '../../core/theme.dart';
import '../../core/api.dart';
import '../../services/session_services.dart';
import '../../state/auth_state.dart';
import '../../widgets/common.dart';
import '../patient/blood_request_detail.dart';
import '../patient/donor_respond_screen.dart';
import '../patient/my_appointments_screen.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});
  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  late Future<List<Map<String, dynamic>>> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<Map<String, dynamic>>> _load() async {
    final r = await Api.I.get('/notifications', query: {'limit': 50});
    return (r['items'] as List? ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
  }

  IconData _icon(String t) {
    if (t.startsWith('blood')) return Icons.bloodtype;
    if (t.startsWith('appointment')) return Icons.event;
    if (t == 'video_call') return Icons.videocam;
    if (t == 'verification') return Icons.verified_user_outlined;
    return Icons.notifications;
  }

  Future<void> _open(Map<String, dynamic> n) async {
    try {
      await Api.I.patch('/notifications/${n['_id']}/read');
    } catch (_) {}
    if (!mounted) return;
    final type = '${n['type']}';
    final data = Map<String, dynamic>.from((n['data'] ?? {}) as Map);
    final requestId = data['requestId'] as String?;
    if (type == 'video_call' && data['appointmentId'] != null) {
      await SessionServices.I.joinCall('${data['appointmentId']}');
    } else if (type == 'blood_donor_call' && requestId != null) {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => DonorRespondScreen(
            requestId: requestId,
            title: '${n['title']}',
            body: '${n['body']}',
          ),
        ),
      );
    } else if (type.startsWith('appointment') &&
        context.read<AuthState>().role == 'patient') {
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const MyAppointmentsScreen()),
      );
    } else if (type == 'blood_response' && requestId != null) {
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => RequestDetailScreen(id: requestId)),
      );
    }
    if (mounted)
      setState(() {
        _future = _load();
      });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [
          TextButton(
            onPressed: () async {
              try {
                await Api.I.post('/notifications/read-all');
                if (mounted)
                  setState(() {
                    _future = _load();
                  });
              } catch (_) {}
            },
            child: const Text('Mark all read'),
          ),
        ],
      ),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done)
            return const Center(child: CircularProgressIndicator());
          if (snap.hasError)
            return ErrorRetry(
              message: errText(snap.error!),
              onRetry: () => setState(() {
                _future = _load();
              }),
            );
          final items = snap.data!;
          if (items.isEmpty)
            return const EmptyState(
              icon: Icons.notifications_none,
              title: 'No notifications yet',
              message: 'Appointment updates and messages appear here.',
            );
          return RefreshIndicator(
            onRefresh: () async => setState(() {
              _future = _load();
            }),
            child: ListView.builder(
              padding: pagePadding(context),
              itemCount: items.length,
              itemBuilder: (context, i) {
                final n = items[i];
                final unread = n['read'] != true;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Panel(
                    padding: EdgeInsets.zero,
                    child: NavRow(
                      icon: _icon('${n['type']}'),
                      tone: unread ? Tone.brand : Tone.neutral,
                      title: cleanText('${n['title']}'),
                      subtitle:
                          '${cleanText('${n['body']}')}\n${timeAgo(n['createdAt'])}',
                      trailing: unread
                          ? const StatusTag('New', color: AppColors.primary)
                          : null,
                      onTap: () => _open(n),
                    ),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}
