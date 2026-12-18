import 'package:flutter/material.dart';

import '../../widgets/ui.dart';
import '../../core/theme.dart';
import '../../core/api.dart';
import '../../widgets/common.dart';
import 'report_screen.dart';
import 'result_screen.dart';

class RecordsScreen extends StatefulWidget {
  const RecordsScreen({super.key});
  @override
  State<RecordsScreen> createState() => _RecordsScreenState();
}

class _RecordsScreenState extends State<RecordsScreen> {
  late Future<List<Map<String, dynamic>>> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<Map<String, dynamic>>> _load() async {
    final r = await Api.I.get('/patient/timeline');
    return (r['items'] as List? ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
  }

  IconData _icon(String t) {
    switch (t) {
      case 'ai_screening':
        return Icons.document_scanner_outlined;
      case 'report':
        return Icons.description_outlined;
      case 'appointment':
        return Icons.event_available_outlined;
      default:
        return Icons.bloodtype_outlined;
    }
  }

  Future<void> _open(Map<String, dynamic> it) async {
    final type = it['type'];
    if (type == 'report') {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => ReportLoader(id: '${it['id']}')),
      );
    } else if (type == 'ai_screening') {
      final r = await withLoading<Map<String, dynamic>>(
        context,
        'Loading…',
        () => Api.I.get('/ai/predictions/${it['id']}'),
      );
      if (r == null || !mounted) return;
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ResultScreen(result: ScreeningResult.fromStored(r)),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('My health timeline')),
      body: FutureBuilder<List<Map<String, dynamic>>>(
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
              icon: Icons.timeline,
              title: 'Your timeline is empty',
              message: 'Screenings, lab reports and visits appear here.',
            );
          return RefreshIndicator(
            onRefresh: () async => setState(() {
              _future = _load();
            }),
            child: ListView.separated(
              padding: pagePadding(context),
              itemCount: items.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (context, i) {
                final it = items[i];
                final risk = it['risk'] as String?;
                final openable =
                    it['type'] == 'report' || it['type'] == 'ai_screening';
                return Panel(
                  padding: EdgeInsets.zero,
                  child: NavRow(
                    icon: _icon('${it['type']}'),
                    title: '${it['title']}',
                    subtitle: [
                      fmtDateTime(it['date']),
                      if (it['subtitle'] != null) '${it['subtitle']}',
                    ].join(', '),
                    trailing: risk == null
                        ? null
                        : StatusTag('$risk risk', color: riskColor(risk)),
                    onTap: openable ? () => _open(it) : null,
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}
