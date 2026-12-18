import 'package:flutter/material.dart';

import '../../core/api.dart';
import '../../widgets/common.dart';
import 'admin_widgets.dart';

class AdminApprovals extends StatelessWidget {
  const AdminApprovals({super.key});

  @override
  Widget build(BuildContext context) {
    return const DefaultTabController(
      length: 2,
      child: Column(
        children: [
          TabBar(
            tabs: [
              Tab(text: 'Doctors'),
              Tab(text: 'Blood banks'),
            ],
          ),
          Expanded(
            child: TabBarView(children: [_PendingDoctors(), _PendingBanks()]),
          ),
        ],
      ),
    );
  }
}

class _PendingDoctors extends StatefulWidget {
  const _PendingDoctors();
  @override
  State<_PendingDoctors> createState() => _PendingDoctorsState();
}

class _PendingDoctorsState extends State<_PendingDoctors> {
  String _status = 'pending';
  late Future<List<Map<String, dynamic>>> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<Map<String, dynamic>>> _load() async {
    final r = await Api.I.get('/admin/doctors', query: {'status': _status});
    return (r['items'] as List? ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
  }

  void _reload() {
    setState(() {
      _future = _load();
    });
  }

  Future<void> _decide(Map<String, dynamic> d, String decision) async {
    String? notes;
    if (decision == 'rejected') {
      final c = TextEditingController();
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Reject this doctor?'),
          content: TextField(
            controller: c,
            maxLength: 300,
            decoration: const InputDecoration(
              labelText: 'Reason (shown to the doctor)',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Reject'),
            ),
          ],
        ),
      );
      notes = c.text.trim();
      c.dispose();
      if (ok != true) return;
    } else {
      if (!await confirmDialog(
        context,
        'Approve ${d['name']}?',
        'Check the license number first. The doctor will be able to accept patients.',
        confirm: 'Approve',
      ))
        return;
    }
    if (!mounted) return;
    final body = <String, dynamic>{'decision': decision};
    if (notes != null && notes.isNotEmpty) body['notes'] = notes;
    final r = await withLoading<Map<String, dynamic>>(
      context,
      'Saving…',
      () => Api.I.post('/admin/doctors/${d['_id']}/verify', body),
    );
    if (r != null) _reload();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(10),
          child: SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'pending', label: Text('Pending')),
              ButtonSegment(value: 'approved', label: Text('Approved')),
              ButtonSegment(value: 'rejected', label: Text('Rejected')),
            ],
            selected: {_status},
            onSelectionChanged: (s) {
              setState(() {
                _status = s.first;
                _future = _load();
              });
            },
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
              final items = snap.data!;
              if (items.isEmpty)
                return Center(child: Text('No $_status doctors.'));
              return ListView.builder(
                padding: const EdgeInsets.all(12),
                itemCount: items.length,
                itemBuilder: (context, i) {
                  final d = items[i];
                  final doc = Map<String, dynamic>.from(
                    (d['doctor'] ?? {}) as Map,
                  );
                  final ver = Map<String, dynamic>.from(
                    (doc['verification'] ?? {}) as Map,
                  );
                  return Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            drName('${d['name']}'),
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          Text('${doc['specialty'] ?? ''}'),
                          const SizedBox(height: 6),
                          Text(
                            'License / PMDC: ${doc['licenseNo'] ?? 'Not given'}',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          if (doc['qualification'] != null)
                            Text('Qualification: ${doc['qualification']}'),
                          if (doc['experienceYears'] != null)
                            Text('Experience: ${doc['experienceYears']} years'),
                          if (doc['city'] != null) Text('City: ${doc['city']}'),
                          Text(
                            '${d['email']}${d['phone'] != null ? ', ${d['phone']}' : ''}',
                          ),
                          Text(
                            'Registered ${timeAgo(d['createdAt'])}',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          if (_status == 'rejected' && ver['notes'] != null)
                            Text('Reason: ${ver['notes']}'),
                          if (_status != 'approved') ...[
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                if (_status == 'pending')
                                  Expanded(
                                    child: OutlinedButton(
                                      onPressed: () => _decide(d, 'rejected'),
                                      child: const Text('Reject'),
                                    ),
                                  ),
                                if (_status == 'pending')
                                  const SizedBox(width: 10),
                                Expanded(
                                  child: FilledButton(
                                    onPressed: () => _decide(d, 'approved'),
                                    child: const Text('Approve'),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}

class _PendingBanks extends StatefulWidget {
  const _PendingBanks();
  @override
  State<_PendingBanks> createState() => _PendingBanksState();
}

class _PendingBanksState extends State<_PendingBanks> {
  late Future<List<Map<String, dynamic>>> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<Map<String, dynamic>>> _load() async {
    final r = await Api.I.get(
      '/admin/bloodbanks',
      query: {'status': 'pending'},
    );
    return (r['items'] as List? ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
  }

  void _reload() {
    setState(() {
      _future = _load();
    });
  }

  Future<void> _decide(Map<String, dynamic> b, String decision) async {
    if (!await confirmDialog(
      context,
      '${decision == 'approved' ? 'Approve' : 'Reject'} ${b['name']}?',
      decision == 'approved'
          ? 'It will start receiving blood requests nearby.'
          : 'The owner will not be able to use the dashboard.',
      confirm: decision == 'approved' ? 'Approve' : 'Reject',
    ))
      return;
    if (!mounted) return;
    final r = await withLoading<Map<String, dynamic>>(
      context,
      'Saving…',
      () => Api.I.post('/admin/bloodbanks/${b['_id']}/review', {
        'decision': decision,
      }),
    );
    if (r != null) _reload();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done)
          return const Center(child: CircularProgressIndicator());
        if (snap.hasError)
          return ErrorRetry(message: errText(snap.error!), onRetry: _reload);
        final items = snap.data!;
        if (items.isEmpty)
          return const Center(
            child: Text('No blood banks waiting for approval.'),
          );
        return ListView.builder(
          padding: const EdgeInsets.all(12),
          itemCount: items.length,
          itemBuilder: (context, i) {
            final b = items[i];
            return Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${b['name']}',
                      style: Theme.of(context).textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    if (b['address'] != null) Text('${b['address']}'),
                    if (b['city'] != null) Text('${b['city']}'),
                    Text('License: ${b['licenseNo'] ?? 'Not given'}'),
                    Text(
                      '${b['email'] ?? ''}${b['phone'] != null ? ', ${b['phone']}' : ''}',
                    ),
                    Text(
                      'Registered ${timeAgo(b['createdAt'])}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => _decide(b, 'rejected'),
                            child: const Text('Reject'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: FilledButton(
                            onPressed: () => _decide(b, 'approved'),
                            child: const Text('Approve'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}
