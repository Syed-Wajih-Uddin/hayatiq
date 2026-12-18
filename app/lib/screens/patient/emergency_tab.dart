import 'package:flutter/material.dart';

import '../../widgets/ui.dart';
import '../../core/theme.dart';
import '../../core/api.dart';
import '../../core/location.dart';
import '../../widgets/common.dart';
import '../../widgets/emergency_widgets.dart';
import 'blood_request_form.dart';

class EmergencyTab extends StatelessWidget {
  const EmergencyTab({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Emergency')),
      body: ListView(
        padding: pagePadding(context),
        children: [
          const SizedBox(height: 8),
          const Center(child: SosButton()),
          const SizedBox(height: 10),
          const Text(
            'Press SOS to alert your emergency contacts and instantly see the best nearby hospital and ambulances.',
            textAlign: TextAlign.center,
          ),
          const SectionTitle('Find help nearby'),
          RowGroup(
            children: [
              NavRow(
                icon: Icons.local_hospital_outlined,
                title: 'Hospitals',
                subtitle: 'Distance, free beds and crowd level',
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const NearbyScreen(kind: 'hospitals'),
                  ),
                ),
              ),
              NavRow(
                icon: Icons.emergency_outlined,
                title: 'Ambulances',
                subtitle: 'Call the nearest service',
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const NearbyScreen(kind: 'ambulances'),
                  ),
                ),
              ),
              NavRow(
                icon: Icons.bloodtype_outlined,
                title: 'Urgent blood',
                subtitle: 'Alert blood banks and donors near you',
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const NewRequestScreen()),
                ),
              ),
            ],
          ),
          const SectionTitle('Call an emergency number'),
          const NationalNumbers(
            numbers: [
              {'name': 'Rescue', 'number': '1122'},
              {'name': 'Edhi', 'number': '115'},
              {'name': 'Chhipa', 'number': '1020'},
            ],
          ),
        ],
      ),
    );
  }
}

class SosButton extends StatefulWidget {
  const SosButton({super.key});
  @override
  State<SosButton> createState() => _SosButtonState();
}

class _SosButtonState extends State<SosButton> {
  bool _busy = false;

  Future<void> _press() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Send emergency alert?'),
        content: const Text(
          'We will find the best nearby hospital and ambulances, and email your emergency contacts your location.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.critical),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Yes, I need help'),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    setState(() => _busy = true);
    try {
      final pos = await LocationHelper.current();
      final r = await Api.I.post('/emergency/sos', {
        'lat': pos.latitude,
        'lng': pos.longitude,
      });
      if (!mounted) return;
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => SosResultScreen(data: r)),
      );
    } catch (e) {
      if (mounted) snack(context, errText(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'SOS. Alert my emergency contacts and find help',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          color: AppColors.criticalSoft,
        ),
        child: Material(
          color: AppColors.critical,
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: _busy ? null : _press,
            child: SizedBox(
              width: 168,
              height: 168,
              child: Center(
                child: _busy
                    ? const CircularProgressIndicator(color: Colors.white)
                    : const Text(
                        'SOS',
                        textScaler: TextScaler.noScaling,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 46,
                          letterSpacing: 1,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class SosResultScreen extends StatelessWidget {
  final Map<String, dynamic> data;
  const SosResultScreen({super.key, required this.data});

  @override
  Widget build(BuildContext context) {
    final hospitals = asMapList(data['hospitals']);
    final ambulances = asMapList(data['ambulances']);
    final numbers = asMapList(data['nationalNumbers']);
    final contacts = asMapList(data['contacts']);
    final med = Map<String, dynamic>.from((data['medicalInfo'] ?? {}) as Map);
    final emailed = data['contactsEmailed'] ?? 0;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Emergency help'),
        backgroundColor: AppColors.critical,
        foregroundColor: Colors.white,
      ),
      body: ListView(
        padding: pagePadding(context),
        children: [
          NationalNumbers(
            numbers: numbers.isEmpty
                ? List<Map<String, dynamic>>.from(defaultNumbers)
                : numbers,
          ),
          const SectionTitle('Ambulances near you'),
          if (ambulances.isEmpty)
            const Text('No ambulance entries found nearby. Call 1122 or 115.'),
          for (final a in ambulances) AmbulanceTile(a: a),
          const SectionTitle('Best hospitals for you'),
          if (hospitals.isEmpty)
            const Text(
              'No hospitals found in the database near you. Call 1122.',
            ),
          for (final h in hospitals) HospitalCard(h: h),
          const SectionTitle('Your emergency contacts'),
          Text(
            emailed == 0
                ? 'No contact emails on file, so nobody was emailed. Add contacts in your profile.'
                : 'Contacts emailed with your location: $emailed',
          ),
          const SizedBox(height: 8),
          if (contacts.isNotEmpty)
            RowGroup(
              children: [
                for (final c in contacts)
                  NavRow(
                    icon: Icons.person_outline,
                    title: '${c['name']}',
                    subtitle: '${c['phone']}',
                  ),
              ],
            ),
          const SectionTitle('Show this to the doctor'),
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Fact('Blood group', '${med['bloodGroup'] ?? 'Not added'}'),
                Fact(
                  'Allergies',
                  (med['allergies'] as List? ?? []).isEmpty
                      ? 'None recorded'
                      : (med['allergies'] as List).join(', '),
                ),
                Fact(
                  'Conditions',
                  (med['conditions'] as List? ?? []).isEmpty
                      ? 'None recorded'
                      : (med['conditions'] as List).join(', '),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class NearbyScreen extends StatefulWidget {
  final String kind; // hospitals | ambulances
  const NearbyScreen({super.key, required this.kind});
  @override
  State<NearbyScreen> createState() => _NearbyScreenState();
}

class _NearbyScreenState extends State<NearbyScreen> {
  static const _depts = [
    'Any',
    'Emergency',
    'Cardiology',
    'Pulmonology',
    'Dermatology',
    'Ophthalmology',
    'Pediatrics',
  ];
  String _dept = 'Any';
  late Future<List<Map<String, dynamic>>> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<Map<String, dynamic>>> _load() async {
    final pos = await LocationHelper.current();
    final query = <String, dynamic>{'lat': pos.latitude, 'lng': pos.longitude};
    if (widget.kind == 'hospitals' && _dept != 'Any')
      query['department'] = _dept;
    final r = await Api.I.get('/emergency/${widget.kind}', query: query);
    return asMapList(r['items']);
  }

  @override
  Widget build(BuildContext context) {
    final isHosp = widget.kind == 'hospitals';
    return Scaffold(
      appBar: AppBar(
        title: Text(isHosp ? 'Nearby hospitals' : 'Nearby ambulances'),
      ),
      body: Column(
        children: [
          if (isHosp)
            SizedBox(
              height: MediaQuery.textScalerOf(context).scale(16) + 42,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                children: [
                  for (final d in _depts)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(d),
                        selected: _dept == d,
                        onSelected: (_) => setState(() {
                          _dept = d;
                          _future = _load();
                        }),
                      ),
                    ),
                ],
              ),
            ),
          Expanded(
            child: FutureBuilder<List<Map<String, dynamic>>>(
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
                    icon: Icons.location_off_outlined,
                    title: 'Nothing found nearby',
                    message: 'In an emergency call 1122.',
                  );
                return ListView(
                  padding: pagePadding(context),
                  children: [
                    for (final it in items)
                      isHosp ? HospitalCard(h: it) : AmbulanceTile(a: it),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
