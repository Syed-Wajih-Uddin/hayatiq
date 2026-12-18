import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../widgets/ui.dart';
import '../../core/theme.dart';
import '../../core/api.dart';
import '../../state/auth_state.dart';
import '../../widgets/common.dart';
import 'profile_edit_screen.dart';

class ProfileTab extends StatelessWidget {
  const ProfileTab({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthState>();
    final u = auth.user!;
    final p = auth.patient;
    final allergies = (p['allergies'] as List? ?? []).join(', ');
    final conditions = (p['conditions'] as List? ?? []).join(', ');
    final contacts = (p['emergencyContacts'] as List? ?? []);
    return Scaffold(
      appBar: AppBar(title: const Text('My profile')),
      body: ListView(
        padding: pagePadding(context),
        children: [
          Panel(
            child: Row(
              children: [
                PersonAvatar(auth.name, size: 60),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        auth.name,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      Text(
                        '${u['email']}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SectionTitle('Health details'),
          Panel(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Fact('Blood group', '${p['bloodGroup'] ?? 'Not added'}'),
                const Divider(),
                Fact('Allergies', allergies.isEmpty ? 'None added' : allergies),
                const Divider(),
                Fact(
                  'Conditions',
                  conditions.isEmpty ? 'None added' : conditions,
                ),
                const Divider(),
                Fact(
                  'Emergency contacts',
                  contacts.isEmpty
                      ? 'None added'
                      : contacts.map((c) => c['name']).join(', '),
                ),
                const Divider(),
                Fact(
                  'Blood donor',
                  p['isDonor'] == true
                      ? (p['donorAvailable'] == true
                            ? 'Yes, available now'
                            : 'Yes, not available now')
                      : 'No',
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const ProfileEditScreen()),
            ),
            icon: const Icon(Icons.edit_outlined),
            label: const Text('Edit health profile'),
          ),
          const SectionTitle('Security'),
          Card(
            child: SwitchListTile(
              title: const Text('Two-factor sign-in'),
              subtitle: const Text('Email a code every time you sign in'),
              value: u['twoFactorEnabled'] == true,
              onChanged: (v) async {
                try {
                  await Api.I.patch('/auth/two-factor', {'enabled': v});
                  await auth.reloadUser();
                } catch (e) {
                  if (context.mounted) snack(context, errText(e), error: true);
                }
              },
            ),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => auth.logout(),
            icon: const Icon(Icons.logout),
            label: const Text('Sign out'),
          ),
        ],
      ),
    );
  }
}
