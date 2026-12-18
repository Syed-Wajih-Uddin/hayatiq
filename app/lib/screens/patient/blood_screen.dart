import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../widgets/ui.dart';
import '../../core/theme.dart';
import '../../core/api.dart';
import '../../state/auth_state.dart';
import '../../widgets/common.dart';
import 'blood_banks_screen.dart';
import 'blood_request_detail.dart';
import 'blood_request_form.dart';

class BloodScreen extends StatefulWidget {
  const BloodScreen({super.key});
  @override
  State<BloodScreen> createState() => _BloodScreenState();
}

class _BloodScreenState extends State<BloodScreen> {
  late Future<List<Map<String, dynamic>>> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<Map<String, dynamic>>> _load() async {
    final r = await Api.I.get('/blood/requests/mine');
    return (r['items'] as List? ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
  }

  Future<void> _push(Widget w) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => w));
    if (mounted)
      setState(() {
        _future = _load();
      });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<AuthState>().patient;
    final isDonor = p['isDonor'] == true;
    return Scaffold(
      appBar: AppBar(title: const Text('Blood')),
      body: RefreshIndicator(
        onRefresh: () async => setState(() {
          _future = _load();
        }),
        child: ListView(
          padding: pagePadding(context),
          children: [
            BusyButton(
              label: 'Request blood now',
              icon: Icons.bloodtype_outlined,
              color: AppColors.critical,
              onPressed: () => _push(const NewRequestScreen()),
            ),
            const SizedBox(height: 12),
            RowGroup(
              children: [
                NavRow(
                  icon: Icons.local_hospital_outlined,
                  title: 'Blood banks near me',
                  subtitle: 'See live stock by blood group',
                  onTap: () => _push(const NearbyBanksScreen()),
                ),
                NavRow(
                  icon: Icons.volunteer_activism_outlined,
                  tone: Tone.critical,
                  title: isDonor
                      ? 'You are a registered donor'
                      : 'Become a blood donor',
                  subtitle: isDonor
                      ? (p['donorAvailable'] == true
                            ? 'Available. Nearby patients can ask you for help.'
                            : 'Not available now. Change this in your health profile.')
                      : 'Turn it on in your health profile to help people near you.',
                ),
              ],
            ),
            const SectionTitle('My requests'),
            FutureBuilder<List<Map<String, dynamic>>>(
              future: _future,
              builder: (context, snap) {
                if (snap.connectionState != ConnectionState.done)
                  return const Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(child: CircularProgressIndicator()),
                  );
                if (snap.hasError)
                  return ErrorRetry(
                    message: errText(snap.error!),
                    onRetry: () => setState(() {
                      _future = _load();
                    }),
                  );
                final items = snap.data!;
                if (items.isEmpty)
                  return const Padding(
                    padding: EdgeInsets.all(16),
                    child: Text('You have not requested blood yet.'),
                  );
                return RowGroup(
                  children: [
                    for (final r in items)
                      NavRow(
                        icon: Icons.bloodtype_outlined,
                        tone: r['urgency'] == 'emergency'
                            ? Tone.critical
                            : Tone.brand,
                        title: '${r['bloodGroup']}, ${r['units']} units',
                        subtitle:
                            '${urgencyLabel('${r['urgency']}')}, ${r['status']}. Responses: ${(r['responses'] as List? ?? []).length}. ${timeAgo(r['createdAt'])}',
                        onTap: () =>
                            _push(RequestDetailScreen(id: '${r['_id']}')),
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
