import 'package:flutter/material.dart';

import '../../widgets/ui.dart';
import '../../core/theme.dart';
import '../../core/api.dart';
import '../../widgets/common.dart';
import '../patient/report_screen.dart';
import '../patient/result_screen.dart';

class PatientRecordScreen extends StatefulWidget {
  final String patientId;
  final String patientName;
  const PatientRecordScreen({
    super.key,
    required this.patientId,
    required this.patientName,
  });
  @override
  State<PatientRecordScreen> createState() => _PatientRecordScreenState();
}

class _PatientRecordScreenState extends State<PatientRecordScreen> {
  late Future<Map<String, dynamic>> _future;
  final _issue = TextEditingController();
  String _summary = '';
  bool _streaming = false;
  String? _summaryError;

  @override
  void initState() {
    super.initState();
    _future = Api.I.get('/doctor/patients/${widget.patientId}/record');
  }

  @override
  void dispose() {
    _issue.dispose();
    super.dispose();
  }

  Future<void> _generate() async {
    setState(() {
      _streaming = true;
      _summary = '';
      _summaryError = null;
    });
    try {
      final body = <String, dynamic>{};
      if (_issue.text.trim().isNotEmpty)
        body['recentIssue'] = _issue.text.trim();
      await for (final ev in Api.I.postStream(
        '/doctor/patients/${widget.patientId}/summary',
        body,
      )) {
        if (!mounted) return;
        if (ev['type'] == 'token') {
          setState(() => _summary += '${ev['text'] ?? ''}');
        } else if (ev['type'] == 'error') {
          setState(() => _summaryError = '${ev['message']}');
        }
      }
    } catch (e) {
      if (mounted) setState(() => _summaryError = errText(e));
    } finally {
      if (mounted) {
        setState(() {
          _streaming = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.patientName)),
      body: FutureBuilder<Map<String, dynamic>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done)
            return const Center(child: CircularProgressIndicator());
          if (snap.hasError) {
            return ErrorRetry(
              message: errText(snap.error!),
              onRetry: () {
                setState(() {
                  _future = Api.I.get(
                    '/doctor/patients/${widget.patientId}/record',
                  );
                });
              },
            );
          }
          return _content(snap.data!);
        },
      ),
    );
  }

  List<Map<String, dynamic>> _list(dynamic v) => (v as List? ?? [])
      .map((e) => Map<String, dynamic>.from(e as Map))
      .toList();

  Widget _content(Map<String, dynamic> rec) {
    final theme = Theme.of(context);
    final patient = Map<String, dynamic>.from((rec['patient'] ?? {}) as Map);
    final pp = Map<String, dynamic>.from((patient['patient'] ?? {}) as Map);
    final preds = _list(rec['predictions']);
    final reports = _list(rec['reports']);
    final meds = _list(rec['medications']);
    final visits = _list(rec['visits']);
    final allergies = (pp['allergies'] as List? ?? []).join(', ');
    final conditions = (pp['conditions'] as List? ?? []).join(', ');
    final age = ageFromDob(pp['dob']);

    return ListView(
      padding: pagePadding(context),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  [
                    if (age != null) '$age years',
                    if (pp['gender'] != null) '${pp['gender']}',
                    if (pp['bloodGroup'] != null) 'Blood ${pp['bloodGroup']}',
                  ].join(', '),
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Allergies: ${allergies.isEmpty ? 'none recorded' : allergies}',
                  style: TextStyle(
                    color: allergies.isEmpty ? null : AppColors.critical,
                    fontWeight: allergies.isEmpty ? null : FontWeight.w700,
                  ),
                ),
                Text(
                  'Conditions: ${conditions.isEmpty ? 'none recorded' : conditions}',
                ),
                if (patient['phone'] != null)
                  Text('Phone: ${patient['phone']}'),
              ],
            ),
          ),
        ),
        const SectionTitle('AI patient summary'),
        TextField(
          controller: _issue,
          decoration: const InputDecoration(
            labelText: 'Today’s complaint (optional)',
            hintText: 'e.g. chest pain since 2 days',
          ),
        ),
        const SizedBox(height: 8),
        if (!_streaming)
          FilledButton.icon(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
            ),
            onPressed: _generate,
            icon: const Icon(Icons.auto_awesome),
            label: Text(
              _summary.isEmpty ? 'Generate AI summary' : 'Regenerate',
            ),
          ),
        if (_streaming && _summary.isEmpty)
          const Padding(
            padding: EdgeInsets.all(14),
            child: Center(child: CircularProgressIndicator()),
          ),
        if (_summary.isNotEmpty)
          Card(
            color: theme.colorScheme.primaryContainer,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: richMessage(
                _summary,
                style: TextStyle(color: theme.colorScheme.onPrimaryContainer),
              ),
            ),
          ),
        if (_summaryError != null)
          Text(
            _summaryError!,
            style: TextStyle(color: theme.colorScheme.error),
          ),
        Text(
          'The summary only rearranges the data below; it does not diagnose. Verify before relying on it.',
          style: theme.textTheme.bodySmall,
        ),
        const SectionTitle('Recent AI screenings'),
        if (preds.isEmpty) const Text('None.'),
        for (final p in preds.take(10))
          Card(
            child: ListTile(
              title: Text('${p['task']}: ${p['labelName'] ?? p['label']}'),
              subtitle: Text(
                '${fmtDateTime(p['createdAt'])}, confidence ${((p['confidence'] as num?) ?? 0) * 100 ~/ 1}%',
              ),
              trailing: p['riskLevel'] == null
                  ? null
                  : StatusTag(
                      '${p['riskLevel']} risk',
                      color: riskColor('${p['riskLevel']}'),
                    ),
              onTap: ['skin', 'chest', 'eye'].contains(p['task'])
                  ? () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) =>
                            ResultScreen(result: ScreeningResult.fromStored(p)),
                      ),
                    )
                  : null,
            ),
          ),
        const SectionTitle('Lab reports'),
        if (reports.isEmpty) const Text('None.'),
        for (final r in reports)
          Card(
            child: ListTile(
              title: Text('${r['title'] ?? 'Lab report'}'),
              subtitle: Text(
                '${fmtDateTime(r['createdAt'])}, ${((r['findings'] as List?) ?? []).where((f) => f is Map && f['status'] != 'normal').length} abnormal value(s)',
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => ReportScreen(report: r, canExplain: false),
                ),
              ),
            ),
          ),
        const SectionTitle('Current medicines'),
        if (meds.isEmpty) const Text('None recorded.'),
        for (final m in meds)
          Text(
            '• ${m['name']} ${m['dose'] ?? ''} at ${(m['times'] as List? ?? []).join(', ')}',
          ),
        const SectionTitle('Visits with you'),
        if (visits.isEmpty) const Text('None.'),
        for (final v in visits)
          Card(
            child: ListTile(
              title: Text('${fmtApptTime(v['startAt'])}, ${v['status']}'),
              subtitle: Text(
                [
                  if ((v['reason'] ?? '').toString().isNotEmpty)
                    'Reason: ${v['reason']}',
                  if ((v['doctorNote'] ?? '').toString().isNotEmpty)
                    'Note: ${v['doctorNote']}',
                ].join('\n'),
              ),
            ),
          ),
        const SizedBox(height: 24),
      ],
    );
  }
}
