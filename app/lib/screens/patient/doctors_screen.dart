import 'package:flutter/material.dart';

import '../../widgets/ui.dart';
import '../../core/theme.dart';
import '../../core/api.dart';
import '../../widgets/common.dart';
import 'doctor_detail_screen.dart';
import 'my_appointments_screen.dart';

class DoctorsScreen extends StatefulWidget {
  const DoctorsScreen({super.key});
  @override
  State<DoctorsScreen> createState() => _DoctorsScreenState();
}

class _DoctorsScreenState extends State<DoctorsScreen> {
  final _q = TextEditingController();
  String _specialty = 'All';
  List<String> _specs = [];
  late Future<List<Map<String, dynamic>>> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
    _loadSpecs();
  }

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  Future<void> _loadSpecs() async {
    try {
      final r = await Api.I.get('/doctors/specialties');
      if (mounted)
        setState(
          () => _specs = (r['items'] as List? ?? []).map((e) => '$e').toList(),
        );
    } catch (_) {}
  }

  Future<List<Map<String, dynamic>>> _load() async {
    final q = <String, dynamic>{};
    if (_specialty != 'All') q['specialty'] = _specialty;
    if (_q.text.trim().isNotEmpty) q['q'] = _q.text.trim();
    final r = await Api.I.get('/doctors', query: q);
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
    return Scaffold(
      appBar: AppBar(
        title: const Text('Find a doctor'),
        actions: [
          IconButton(
            tooltip: 'My appointments',
            icon: const Icon(Icons.event_note),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const MyAppointmentsScreen()),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: pagePadding(context, top: 8, bottom: 0),
            child: TextField(
              controller: _q,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _reload(),
              decoration: InputDecoration(
                hintText: 'Search by doctor name',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: IconButton(
                  tooltip: 'Search',
                  icon: const Icon(Icons.arrow_forward),
                  onPressed: _reload,
                ),
              ),
            ),
          ),
          SizedBox(
            height: MediaQuery.textScalerOf(context).scale(16) + 42,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: pagePadding(context, bottom: 8),
              children: [
                for (final s in ['All', ..._specs])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(s),
                      selected: _specialty == s,
                      onSelected: (_) {
                        setState(() {
                          _specialty = s;
                          _future = _load();
                        });
                      },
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
                    onRetry: _reload,
                  );
                final items = snap.data!;
                if (items.isEmpty)
                  return const EmptyState(
                    icon: Icons.person_search_outlined,
                    title: 'No doctors found',
                    message: 'Try another name or choose a different specialty.',
                  );
                return ListView.builder(
                  padding: pagePadding(context, top: 4),
                  itemCount: items.length,
                  itemBuilder: (context, i) => _DoctorCard(d: items[i]),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _DoctorCard extends StatelessWidget {
  final Map<String, dynamic> d;
  const _DoctorCard({required this.d});

  @override
  Widget build(BuildContext context) {
    final rating = (d['ratingAvg'] as num?)?.toDouble() ?? 0;
    final count = (d['ratingCount'] as num?)?.toInt() ?? 0;
    final name = '${d['name']}';
    final text = Theme.of(context).textTheme;
    final facts = [
      if (d['experienceYears'] != null) '${d['experienceYears']} years experience',
      if (d['city'] != null) '${d['city']}',
    ].join(', ');
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Panel(
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => DoctorDetailScreen(doctor: d)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                PersonAvatar(name, size: 52),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(drName(name), style: text.titleMedium),
                      Text(
                        '${d['specialty'] ?? ''}',
                        style: text.bodyMedium?.copyWith(
                          color: AppColors.primary,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      if (d['qualification'] != null)
                        Text('${d['qualification']}', style: text.bodySmall),
                      if (facts.isNotEmpty)
                        Text(facts, style: text.bodySmall),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            const Divider(),
            const SizedBox(height: 10),
            Row(
              children: [
                const Icon(
                  Icons.star_rounded,
                  size: 18,
                  color: AppColors.star,
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    count == 0
                        ? 'No reviews yet'
                        : '${rating.toStringAsFixed(1)} ($count reviews)',
                    style: text.bodySmall,
                  ),
                ),
                if (d['fee'] != null)
                  Text('Rs ${d['fee']}', style: text.titleMedium),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
