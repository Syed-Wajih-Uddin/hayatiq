import 'package:flutter/material.dart';

import '../../widgets/ui.dart';
import '../../core/theme.dart';
import '../../core/api.dart';
import '../../widgets/common.dart';

class ReportScreen extends StatefulWidget {
  final Map<String, dynamic> report;
  final bool canExplain;
  const ReportScreen({super.key, required this.report, this.canExplain = true});
  @override
  State<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends State<ReportScreen> {
  String _explanation = '';
  bool _streaming = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _explanation = (widget.report['explanation'] ?? '') as String;
  }

  Future<void> _explain() async {
    setState(() {
      _streaming = true;
      _error = null;
      _explanation = '';
    });
    try {
      await for (final ev in Api.I.postStream(
        '/ai/reports/${widget.report['_id']}/explain',
        <String, dynamic>{},
      )) {
        if (!mounted) return;
        final type = ev['type'];
        if (type == 'token') {
          setState(() => _explanation += '${ev['text'] ?? ''}');
        } else if (type == 'error') {
          setState(() => _error = '${ev['message']}');
        }
      }
    } catch (e) {
      if (mounted) setState(() => _error = errText(e));
    } finally {
      if (mounted) setState(() => _streaming = false);
    }
  }

  Color _statusColor(String s, bool urgent) {
    if (urgent) return AppColors.critical;
    if (s == 'normal') return AppColors.positive;
    return AppColors.caution;
  }

  String _statusLabel(String s, bool urgent) {
    if (urgent) return 'Urgent';
    return s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';
  }

  @override
  Widget build(BuildContext context) {
    final findings = (widget.report['findings'] as List? ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    final warnings = (widget.report['warnings'] as List? ?? [])
        .map((e) => '$e')
        .toList();
    final abnormal = findings.where((f) => f['status'] != 'normal').length;
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: Text('${widget.report['title'] ?? 'Lab report'}')),
      body: ListView(
        padding: pagePadding(context),
        children: [
          for (final w in warnings)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Notice(w, tone: Tone.caution),
            ),
          if (findings.isNotEmpty)
            Text(
              '${findings.length} values read, $abnormal outside the usual range',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          const SizedBox(height: 8),
          for (final f in findings)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Panel(
                borderColor: f['urgent'] == true
                    ? AppColors.critical
                    : AppColors.line,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${f['test']}',
                            style: theme.textTheme.titleMedium,
                          ),
                        ),
                        const SizedBox(width: 8),
                        StatusTag(
                          _statusLabel('${f['status']}', f['urgent'] == true),
                          color: _statusColor(
                            '${f['status']}',
                            f['urgent'] == true,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${f['value']} ${f['unit']}',
                      style: theme.textTheme.headlineSmall,
                    ),
                    Text(
                      'Usual range ${(f['reference'] as List)[0]} to ${(f['reference'] as List)[1]} (${f['reference_source']})',
                      style: theme.textTheme.bodySmall,
                    ),
                    const SizedBox(height: 8),
                    Text('${f['note']}'),
                  ],
                ),
              ),
            ),
          if (widget.canExplain && findings.isNotEmpty) ...[
            const SectionTitle('Explained in simple words'),
            if (_explanation.isEmpty && !_streaming)
              BusyButton(
                label: 'Explain this report with AI',
                icon: Icons.notes,
                onPressed: _explain,
              ),
            if (_streaming && _explanation.isEmpty)
              const Padding(
                padding: EdgeInsets.all(12),
                child: Center(child: CircularProgressIndicator()),
              ),
            if (_explanation.isNotEmpty)
              Panel(
                child: richMessage(
                  _explanation,
                  style: theme.textTheme.bodyLarge,
                ),
              ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  _error!,
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ),
            if (_explanation.isNotEmpty && !_streaming)
              TextButton.icon(
                onPressed: _explain,
                icon: const Icon(Icons.refresh),
                label: const Text('Explain again'),
              ),
          ],
          const SizedBox(height: 12),
          Text(
            'The values above are checked against standard ranges by rules, and the AI only explains them. Ranges differ between labs; your doctor interprets the result. This is not a diagnosis.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 20),
        ],
      ),
    );
  }
}

/// Opens a saved report by id (from the timeline).
class ReportLoader extends StatelessWidget {
  final String id;
  const ReportLoader({super.key, required this.id});

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, dynamic>>(
      future: Api.I.get('/ai/reports/$id'),
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return Scaffold(
            appBar: AppBar(title: const Text('Lab report')),
            body: const Center(child: CircularProgressIndicator()),
          );
        }
        if (snap.hasError) {
          return Scaffold(
            appBar: AppBar(title: const Text('Lab report')),
            body: Center(child: Text(errText(snap.error!))),
          );
        }
        return ReportScreen(report: snap.data!);
      },
    );
  }
}
