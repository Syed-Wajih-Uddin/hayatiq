import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../widgets/ui.dart';
import '../../core/api.dart';
import '../../state/auth_state.dart';
import '../../widgets/common.dart';
import '../../widgets/notification_bell.dart';
import 'doctor_appointments_tab.dart';
import 'doctor_patients_tab.dart';
import 'doctor_profile_tab.dart';

class DoctorShell extends StatefulWidget {
  const DoctorShell({super.key});
  @override
  State<DoctorShell> createState() => _DoctorShellState();
}

class _DoctorShellState extends State<DoctorShell> {
  Map<String, dynamic>? _user;
  String? _error;
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _error = null;
    });
    try {
      final r = await Api.I.get('/doctor/profile');
      if (mounted)
        setState(() => _user = Map<String, dynamic>.from(r['user'] as Map));
    } catch (e) {
      if (mounted) setState(() => _error = errText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final u = _user;
    final logout = IconButton(
      icon: const Icon(Icons.logout),
      tooltip: 'Sign out',
      onPressed: () => context.read<AuthState>().logout(),
    );
    if (u == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Doctor'), actions: [logout]),
        body: _error != null
            ? ErrorRetry(message: _error!, onRetry: _load)
            : const Center(child: CircularProgressIndicator()),
      );
    }
    final doc = Map<String, dynamic>.from((u['doctor'] ?? {}) as Map);
    final ver = Map<String, dynamic>.from((doc['verification'] ?? {}) as Map);
    if (ver['status'] != 'approved') {
      final rejected = ver['status'] == 'rejected';
      return Scaffold(
        appBar: AppBar(title: Text(drName('${u['name']}')), actions: [logout]),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconTile(
                  rejected ? Icons.block : Icons.hourglass_top,
                  size: 64,
                  tone: Tone.caution,
                ),
                const SizedBox(height: 12),
                Text(
                  rejected
                      ? 'Verification was declined'
                      : 'Waiting for admin verification',
                  style: Theme.of(context).textTheme.titleLarge,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  rejected ? '${ver['notes'] ?? 'Please contact support.'}' : 'An admin is checking your license. You can accept patients as soon as you are verified.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  onPressed: _load,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Check again'),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(drName('${u['name']}')),
        actions: const [NotificationBell()],
      ),
      body: IndexedStack(
        index: _tab,
        children: [
          const DoctorAppointmentsTab(),
          const DoctorPatientsTab(),
          DoctorProfileTab(
            user: u,
            onUpdated: (x) => setState(() => _user = x),
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.event_note_outlined),
            selectedIcon: Icon(Icons.event_note),
            label: 'Appointments',
          ),
          NavigationDestination(
            icon: Icon(Icons.groups_outlined),
            selectedIcon: Icon(Icons.groups),
            label: 'Patients',
          ),
          NavigationDestination(
            icon: Icon(Icons.manage_accounts_outlined),
            selectedIcon: Icon(Icons.manage_accounts),
            label: 'Profile',
          ),
        ],
      ),
    );
  }
}
