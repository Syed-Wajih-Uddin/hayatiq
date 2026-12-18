import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/api.dart';
import '../../core/launch.dart';
import '../../core/location.dart';
import '../../widgets/common.dart';

class NearbyBanksScreen extends StatefulWidget {
  const NearbyBanksScreen({super.key});
  @override
  State<NearbyBanksScreen> createState() => _NearbyBanksScreenState();
}

class _NearbyBanksScreenState extends State<NearbyBanksScreen> {
  String _group = 'Any';
  late Future<List<Map<String, dynamic>>> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<Map<String, dynamic>>> _load() async {
    final pos = await LocationHelper.current();
    final q = <String, dynamic>{'lat': pos.latitude, 'lng': pos.longitude};
    if (_group != 'Any') q['group'] = _group;
    final r = await Api.I.get('/blood/banks', query: q);
    return (r['items'] as List? ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
  }

  Color _stockColor(int n) {
    if (n <= 0) return AppColors.neutralSoft;
    if (n <= 2) return AppColors.cautionSoft;
    return AppColors.positiveSoft;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Blood banks near me')),
      body: Column(
        children: [
          SizedBox(
            height: 52,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              children: [
                for (final g in ['Any', ...bloodGroups])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(g),
                      selected: _group == g,
                      onSelected: (_) => setState(() {
                        _group = g;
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
                  return const Center(
                    child: Text('No approved blood banks found nearby.'),
                  );
                return ListView(
                  padding: pagePadding(context),
                  children: [
                    for (final b in items)
                      Card(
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
                              Text(
                                '${b['distanceKm']} km away${b['city'] != null ? ', ${b['city']}' : ''}',
                              ),
                              if (b['inventoryUpdatedAt'] != null)
                                Text(
                                  'Stock updated ${timeAgo(b['inventoryUpdatedAt'])}',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                children: [
                                  for (final g in bloodGroups)
                                    Chip(
                                      label: Text(
                                        '$g: ${(b['inventory'] as Map? ?? {})[g] ?? 0}',
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: AppColors.ink,
                                        ),
                                      ),
                                      backgroundColor: _stockColor(
                                        ((b['inventory'] as Map? ?? {})[g]
                                                    as num?)
                                                ?.toInt() ??
                                            0,
                                      ),
                                      visualDensity: VisualDensity.compact,
                                    ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              OutlinedButton.icon(
                                onPressed: () =>
                                    callNumber(context, b['phone'] as String?),
                                icon: const Icon(Icons.call),
                                label: const Text('Call'),
                              ),
                            ],
                          ),
                        ),
                      ),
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
