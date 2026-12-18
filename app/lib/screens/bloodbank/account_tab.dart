import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../widgets/ui.dart';
import '../../core/theme.dart';
import '../../state/auth_state.dart';

class AccountTab extends StatelessWidget {
  final Map<String, dynamic> bank;
  const AccountTab({super.key, required this.bank});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthState>();
    return ListView(
      padding: pagePadding(context),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${bank['name']}',
                  style: Theme.of(context).textTheme.titleLarge
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                if (bank['address'] != null) Text('${bank['address']}'),
                if (bank['city'] != null) Text('${bank['city']}'),
                if (bank['phone'] != null) Text('Phone: ${bank['phone']}'),
                const SizedBox(height: 6),
                StatusTag('Status: ${bank['status']}', color: AppColors.positive),
              ],
            ),
          ),
        ),
        Card(
          child: ListTile(
            leading: const Icon(Icons.person_outline),
            title: Text(auth.name),
            subtitle: Text('${auth.user?['email']}'),
          ),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: () => auth.logout(),
          icon: const Icon(Icons.logout),
          label: const Text('Sign out'),
        ),
      ],
    );
  }
}
