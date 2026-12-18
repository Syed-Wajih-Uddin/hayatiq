import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../widgets/ui.dart';
import '../../state/auth_state.dart';

/// Temporary home for doctor / blood bank / admin. Real dashboards come in the next stages.
class RoleHome extends StatelessWidget {
  final String role;
  const RoleHome({super.key, required this.role});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthState>();
    final u = auth.user!;
    String? banner;
    if (role == 'doctor' &&
        u['doctor']?['verification']?['status'] != 'approved') {
      banner = 'Your account is waiting for admin verification.';
    }
    if (role == 'bloodbank' && u['status'] == 'pending') {
      banner = 'Your blood bank is waiting for admin approval.';
    }
    final titles = {
      'doctor': 'Doctor dashboard',
      'bloodbank': 'Blood bank dashboard',
      'admin': 'Admin dashboard',
    };
    return Scaffold(
      appBar: AppBar(
        title: Text(titles[role] ?? 'HayatIQ'),
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: 'Sign out',
            onPressed: () => context.read<AuthState>().logout(),
          ),
        ],
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.check_circle_outline, size: 64),
              const SizedBox(height: 12),
              Text(
                'Signed in as ${auth.name}',
                style: Theme.of(context).textTheme.titleLarge,
                textAlign: TextAlign.center,
              ),
              Text('Role: $role', textAlign: TextAlign.center),
              if (banner != null) ...[
                const SizedBox(height: 16),
                Notice(banner, tone: Tone.caution),
              ],
              const SizedBox(height: 16),
              const Text(
                'This dashboard is built in the next stage.',
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
