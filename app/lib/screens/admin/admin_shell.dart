import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../state/auth_state.dart';
import '../../widgets/notification_bell.dart';
import 'admin_ambulances.dart';
import 'admin_approvals.dart';
import 'admin_bloodbanks.dart';
import 'admin_hospitals.dart';
import 'admin_overview.dart';
import 'admin_users.dart';

class AdminShell extends StatefulWidget {
  const AdminShell({super.key});
  @override
  State<AdminShell> createState() => _AdminShellState();
}

class _AdminShellState extends State<AdminShell> {
  int _index = 0;

  static const _items = <(String, IconData, IconData)>[
    ('Overview', Icons.dashboard_outlined, Icons.dashboard),
    ('Approvals', Icons.verified_user_outlined, Icons.verified_user),
    ('Users', Icons.people_outline, Icons.people),
    ('Hospitals', Icons.local_hospital_outlined, Icons.local_hospital),
    ('Ambulances', Icons.emergency_outlined, Icons.emergency),
    ('Blood banks', Icons.bloodtype_outlined, Icons.bloodtype),
  ];

  void _go(int i) {
    setState(() {
      _index = i;
    });
  }

  Widget _page() {
    switch (_index) {
      case 0:
        return AdminOverview(onGo: _go);
      case 1:
        return const AdminApprovals();
      case 2:
        return const AdminUsers();
      case 3:
        return const AdminHospitals();
      case 4:
        return const AdminAmbulances();
      default:
        return const AdminBloodBanks();
    }
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.of(context).size.width >= 900;
    final content = Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1100),
        child: KeyedSubtree(key: ValueKey(_index), child: _page()),
      ),
    );
    final logout = IconButton(
      tooltip: 'Sign out',
      icon: const Icon(Icons.logout),
      onPressed: () => context.read<AuthState>().logout(),
    );
    final title = Text(
      wide ? 'HayatIQ Admin: ${_items[_index].$1}' : _items[_index].$1,
    );

    if (wide) {
      return Scaffold(
        appBar: AppBar(
          title: title,
          actions: [const NotificationBell(), logout],
        ),
        body: Row(
          children: [
            NavigationRail(
              extended: true,
              selectedIndex: _index,
              onDestinationSelected: _go,
              destinations: [
                for (final it in _items)
                  NavigationRailDestination(
                    icon: Icon(it.$2),
                    selectedIcon: Icon(it.$3),
                    label: Text(it.$1),
                  ),
              ],
            ),
            const VerticalDivider(width: 1),
            Expanded(child: content),
          ],
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(title: title, actions: [const NotificationBell(), logout]),
      drawer: Drawer(
        child: SafeArea(
          child: ListView(
            children: [
              const ListTile(
                title: Text(
                  'HayatIQ Admin',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 20),
                ),
              ),
              for (var i = 0; i < _items.length; i++)
                ListTile(
                  leading: Icon(i == _index ? _items[i].$3 : _items[i].$2),
                  title: Text(_items[i].$1),
                  selected: i == _index,
                  onTap: () {
                    Navigator.pop(context);
                    _go(i);
                  },
                ),
            ],
          ),
        ),
      ),
      body: content,
    );
  }
}
