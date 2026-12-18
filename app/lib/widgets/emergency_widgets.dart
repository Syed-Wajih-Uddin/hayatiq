import 'package:flutter/material.dart';

import 'ui.dart';
import '../core/theme.dart';
import '../core/launch.dart';

class HospitalCard extends StatelessWidget {
  final Map<String, dynamic> h;
  const HospitalCard({super.key, required this.h});

  Color _crowdColor(String c) {
    if (c == 'low') return AppColors.positive;
    if (c == 'high') return AppColors.critical;
    return AppColors.caution;
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final beds = (h['beds'] ?? {}) as Map;
    final crowd = (h['crowdLevel'] ?? 'medium').toString();
    final reasons = (h['reasons'] as List? ?? [])
        .map((e) => e.toString())
        .toList();
    final recommended = h['recommended'] == true;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Panel(
        borderColor: recommended ? AppColors.primary : AppColors.line,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (recommended) ...[
              const StatusTag(
                'Recommended',
                color: AppColors.primary,
                icon: Icons.verified_outlined,
              ),
              const SizedBox(height: 8),
            ],
            Text('${h['name']}', style: text.titleMedium),
            Text(
              '${h['distanceKm']} km away${h['city'] != null ? ', ${h['city']}' : ''}',
              style: text.bodySmall,
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                StatusTag(
                  h['hasEmergency'] == true
                      ? 'Emergency open'
                      : 'No emergency department',
                  color: h['hasEmergency'] == true
                      ? AppColors.positive
                      : AppColors.critical,
                ),
                StatusTag('Beds: ${beds['available'] ?? 0}'),
                StatusTag('Crowd: $crowd', color: _crowdColor(crowd)),
                if (h['isDemo'] == true) const StatusTag('Demo data'),
              ],
            ),
            if (recommended && reasons.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text('Why: ${reasons.join(', ')}', style: text.bodySmall),
            ],
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => callNumber(context, h['phone'] as String?),
                    icon: const Icon(Icons.call),
                    label: const Text('Call'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.tonalIcon(
                    onPressed: () => openLink(context, h['mapsUrl'] as String?),
                    icon: const Icon(Icons.directions),
                    label: const Text('Directions'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class AmbulanceTile extends StatelessWidget {
  final Map<String, dynamic> a;
  const AmbulanceTile({super.key, required this.a});

  @override
  Widget build(BuildContext context) {
    final provider = a['provider'] != null ? ', ${a['provider']}' : '';
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Panel(
        padding: EdgeInsets.zero,
        child: NavRow(
          icon: Icons.emergency_outlined,
          tone: Tone.critical,
          title: '${a['name']}',
          subtitle: '${a['distanceKm']} km away$provider',
          trailing: FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: AppColors.critical),
            onPressed: () => callNumber(context, a['phone'] as String?),
            icon: const Icon(Icons.call, size: 18),
            label: const Text('Call'),
          ),
        ),
      ),
    );
  }
}

class NationalNumbers extends StatelessWidget {
  final List<Map<String, dynamic>> numbers;
  const NationalNumbers({super.key, required this.numbers});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (final n in numbers)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.critical,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
                onPressed: () => callNumber(context, n['number'] as String?),
                child: Column(
                  children: [
                    Text(
                      '${n['number']}',
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      '${n['name']}'.replaceAll(RegExp(r'\s*\d+$'), ''),
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.muted,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

List<Map<String, dynamic>> asMapList(Object? v) =>
    (v as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

const defaultNumbers = [
  {'name': 'Rescue', 'number': '1122'},
  {'name': 'Edhi', 'number': '115'},
  {'name': 'Chhipa', 'number': '1020'},
];
