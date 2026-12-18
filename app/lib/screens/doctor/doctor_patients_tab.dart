import 'package:flutter/material.dart';

import '../../widgets/ui.dart';
import '../../core/theme.dart';
import '../../core/api.dart';
import '../../widgets/common.dart';
import 'patient_record_screen.dart';

class DoctorPatientsTab extends StatefulWidget {
  const DoctorPatientsTab({super.key});
  @override
  State<DoctorPatientsTab> createState() => _DoctorPatientsTabState();
}

class _DoctorPatientsTabState extends State<DoctorPatientsTab> {
  late Future<List<Map<String, dynamic>>> _future;
  final _search = TextEditingController();

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<List<Map<String, dynamic>>> _load() async {
    final r = await Api.I.get('/doctor/patients');
    return (r['items'] as List? ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
  }

  void _reload() {
    setState(() {
      _future = _load();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: pagePadding(context, bottom: 4),
          child: TextField(
            controller: _search,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              hintText: 'Search my patients',
              prefixIcon: Icon(Icons.search),
            ),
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
                  onRetry: _reload,
                );
              final q = _search.text.trim().toLowerCase();
              final items = snap.data!
                  .where(
                    (p) =>
                        q.isEmpty || '${p['name']}'.toLowerCase().contains(q),
                  )
                  .toList();
              if (items.isEmpty)
                return const EmptyState(
                  icon: Icons.groups_outlined,
                  title: 'No patients yet',
                  message:
                      'Patients appear here after you accept their appointment.',
                );
              return RefreshIndicator(
                onRefresh: () async => _reload(),
                child: ListView.builder(
                  padding: pagePadding(context),
                  itemCount: items.length,
                  itemBuilder: (context, i) {
                    final p = items[i];
                    final age = ageFromDob(p['dob']);
                    return Card(
                      child: ListTile(
                        leading: PersonAvatar('${p['name']}', size: 44),
                        title: Text('${p['name']}'),
                        subtitle: Text(
                          [
                            if (age != null) '$age yrs',
                            if (p['gender'] != null) '${p['gender']}',
                            if (p['bloodGroup'] != null) '${p['bloodGroup']}',
                            '${p['visits']} visit(s)',
                            'last ${timeAgo(p['lastVisit'])}',
                          ].join(', '),
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => PatientRecordScreen(
                              patientId: '${p['id']}',
                              patientName: '${p['name']}',
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
