import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../widgets/ui.dart';
import '../../core/api.dart';
import '../../state/auth_state.dart';
import '../../widgets/common.dart';
import '../../widgets/notification_bell.dart';
import 'account_tab.dart';
import 'requests_tab.dart';
import 'stock_tab.dart';

class BloodBankShell extends StatefulWidget {
  const BloodBankShell({super.key});
  @override
  State<BloodBankShell> createState() => _BloodBankShellState();
}

class _BloodBankShellState extends State<BloodBankShell> {
  Map<String, dynamic>? _bank;
  String? _error;
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final r = await Api.I.get('/bloodbank/me');
      if (mounted)
        setState(() => _bank = Map<String, dynamic>.from(r['bank'] as Map));
    } catch (e) {
      if (mounted) setState(() => _error = errText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final bank = _bank;
    if (bank == null) {
      return Scaffold(
        appBar: AppBar(
          title: const Text('Blood bank'),
          actions: [
            IconButton(
              tooltip: 'Sign out',
              icon: const Icon(Icons.logout),
              onPressed: () => context.read<AuthState>().logout(),
            ),
          ],
        ),
        body: _error != null
            ? ErrorRetry(message: _error!, onRetry: _load)
            : const Center(child: CircularProgressIndicator()),
      );
    }
    if (bank['status'] != 'approved') {
      return Scaffold(
        appBar: AppBar(
          title: Text('${bank['name']}'),
          actions: [
            IconButton(
              tooltip: 'Sign out',
              icon: const Icon(Icons.logout),
              onPressed: () => context.read<AuthState>().logout(),
            ),
          ],
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconTile(
                  Icons.hourglass_top,
                  size: 64,
                  tone: Tone.caution,
                ),
                const SizedBox(height: 12),
                Text(
                  bank['status'] == 'pending'
                      ? 'Waiting for admin approval'
                      : 'This blood bank is ${bank['status']}',
                  style: Theme.of(context).textTheme.titleLarge,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                const Text(
                  'You will receive blood requests as soon as an admin approves your account.',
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
    final pages = [
      RequestsTab(bankName: '${bank['name']}'),
      StockTab(bank: bank, onBankUpdated: (b) => setState(() => _bank = b)),
      AccountTab(bank: bank),
    ];
    return Scaffold(
      appBar: AppBar(
        title: Text('${bank['name']}', overflow: TextOverflow.ellipsis),
        actions: const [NotificationBell()],
      ),
      body: IndexedStack(index: _tab, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.bloodtype_outlined),
            selectedIcon: Icon(Icons.bloodtype),
            label: 'Requests',
          ),
          NavigationDestination(
            icon: Icon(Icons.inventory_2_outlined),
            selectedIcon: Icon(Icons.inventory_2),
            label: 'Stock',
          ),
          NavigationDestination(
            icon: Icon(Icons.account_circle_outlined),
            selectedIcon: Icon(Icons.account_circle),
            label: 'Account',
          ),
        ],
      ),
    );
  }
}
