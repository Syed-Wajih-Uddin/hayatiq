import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/api.dart';
import '../../widgets/common.dart';

class AdminOverview extends StatefulWidget {
  final void Function(int) onGo;
  const AdminOverview({super.key, required this.onGo});
  @override
  State<AdminOverview> createState() => _AdminOverviewState();
}

class _AdminOverviewState extends State<AdminOverview> {
  late Future<Map<String, dynamic>> _future;

  @override
  void initState() {
    super.initState();
    _future = Api.I.get('/admin/analytics', query: {'days': 14});
  }

  void _reload() {
    setState(() {
      _future = Api.I.get('/admin/analytics', query: {'days': 14});
    });
  }

  Map<String, dynamic> _m(dynamic v) =>
      v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};
  num _n(dynamic v) => v is num ? v : 0;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, dynamic>>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done)
          return const Center(child: CircularProgressIndicator());
        if (snap.hasError)
          return ErrorRetry(message: errText(snap.error!), onRetry: _reload);
        final a = snap.data!;
        final users = _m(a['users']);
        final byRole = _m(users['byRole']);
        final pending = _m(a['pendingApprovals']);
        final ai = _m(a['ai']);
        final em = _m(a['emergencies']);
        final blood = _m(a['blood']);
        final net = _m(a['network']);
        final totalUsers = byRole.values.fold<num>(0, (s, v) => s + _n(v));
        final pendingTotal = _n(pending['doctors']) + _n(pending['bloodBanks']);
        final regs = (users['registrationsPerDay'] as List? ?? [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
        final findings = (ai['topFindings'] as List? ?? [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();

        return RefreshIndicator(
          onRefresh: () async => _reload(),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'System overview',
                      style: Theme.of(context).textTheme.headlineSmall
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                  IconButton(
                    onPressed: _reload,
                    icon: const Icon(Icons.refresh),
                    tooltip: 'Refresh',
                  ),
                ],
              ),
              if (pendingTotal > 0)
                Card(
                  color: AppColors.cautionSoft,
                  child: ListTile(
                    leading: const Icon(
                      Icons.pending_actions,
                      color: AppColors.ink,
                    ),
                    title: Text(
                      '$pendingTotal account(s) waiting for approval',
                      style: const TextStyle(
                        color: AppColors.ink,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    subtitle: Text(
                      '${_n(pending['doctors'])} doctor(s), ${_n(pending['bloodBanks'])} blood bank(s)',
                      style: const TextStyle(color: AppColors.ink),
                    ),
                    trailing: const Icon(
                      Icons.chevron_right,
                      color: AppColors.ink,
                    ),
                    onTap: () => widget.onGo(1),
                  ),
                ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  _stat('Users', '$totalUsers', Icons.people, AppColors.primary),
                  _stat(
                    'Patients',
                    '${_n(byRole['patient'])}',
                    Icons.person,
                    AppColors.info,
                  ),
                  _stat(
                    'Doctors',
                    '${_n(byRole['doctor'])}',
                    Icons.medical_services,
                    AppColors.info,
                  ),
                  _stat(
                    'Blood banks',
                    '${_n(net['bloodBanks'])}',
                    Icons.bloodtype,
                    AppColors.critical,
                  ),
                  _stat(
                    'Hospitals',
                    '${_n(net['hospitals'])}',
                    Icons.local_hospital,
                    AppColors.positive,
                  ),
                  _stat(
                    'Lab reports read',
                    '${_n(ai['reportsAnalyzed'])}',
                    Icons.description,
                    AppColors.caution,
                  ),
                  _stat(
                    'Assistant chats',
                    '${_n(ai['assistantChats'])}',
                    Icons.chat,
                    AppColors.primary,
                  ),
                  _stat(
                    'SOS alerts',
                    '${_n(em['sosTotal'])}',
                    Icons.sos,
                    AppColors.critical,
                  ),
                ],
              ),
              const SectionTitle('New registrations (last 14 days)'),
              _DayBars(rows: regs, color: AppColors.primary),
              const SectionTitle('AI screenings by type'),
              _Bars(data: _m(ai['screeningsByTask']), color: AppColors.primary),
              const SectionTitle('AI risk levels'),
              _Bars(data: _m(ai['riskLevels']), colorFor: (k) => riskColor(k)),
              if (findings.isNotEmpty) ...[
                const SectionTitle('Most common AI findings'),
                for (final f in findings.take(8))
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.analytics_outlined),
                    title: Text('${f['finding']}'),
                    subtitle: Text('${f['task']}'),
                    trailing: Text(
                      '${f['count']}',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
              ],
              const SectionTitle('Emergency red flags caught by the assistant'),
              _Bars(
                data: _m(em['assistantRedFlags']),
                color: AppColors.critical,
              ),
              const SectionTitle('SOS alerts per day'),
              _DayBars(
                rows: (em['sosPerDay'] as List? ?? [])
                    .map((e) => Map<String, dynamic>.from(e as Map))
                    .toList(),
                color: AppColors.critical,
              ),
              const SectionTitle('Blood requests by group'),
              _Bars(
                data: _m(blood['requestsByGroup']),
                color: AppColors.critical,
              ),
              const SectionTitle('Blood requests by status'),
              _Bars(
                data: _m(blood['requestsByStatus']),
                color: AppColors.critical,
              ),
              const SectionTitle('Appointments by status'),
              _Bars(
                data: _m(a['appointments']),
                colorFor: (k) => apptStatusColor(k),
              ),
              const SizedBox(height: 24),
            ],
          ),
        );
      },
    );
  }

  Widget _stat(String label, String value, IconData icon, Color c) => SizedBox(
    width: 170,
    child: Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Icon(icon, color: c, size: 24),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    value,
                    style: const TextStyle(
                      fontSize: 24,
                      height: 1.2,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(label, style: const TextStyle(fontSize: 12)),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _Bars extends StatelessWidget {
  final Map<String, dynamic> data;
  final Color? color;
  final Color Function(String)? colorFor;
  const _Bars({required this.data, this.color, this.colorFor});

  @override
  Widget build(BuildContext context) {
    if (data.isEmpty)
      return const Padding(
        padding: EdgeInsets.all(8),
        child: Text('No data yet.'),
      );
    final entries =
        data.entries
            .map((e) => MapEntry(e.key, (e.value as num).toDouble()))
            .toList()
          ..sort((a, b) => b.value.compareTo(a.value));
    final maxV = entries.first.value == 0 ? 1.0 : entries.first.value;
    return Column(
      children: [
        for (final e in entries)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                SizedBox(
                  width: 120,
                  child: Text(e.key, overflow: TextOverflow.ellipsis),
                ),
                Expanded(
                  child: LinearProgressIndicator(
                    value: e.value / maxV,
                    minHeight: 14,
                    borderRadius: BorderRadius.circular(7),
                    color: colorFor?.call(e.key) ?? color,
                  ),
                ),
                SizedBox(
                  width: 44,
                  child: Text(
                    e.value.toStringAsFixed(0),
                    textAlign: TextAlign.right,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _DayBars extends StatelessWidget {
  final List<Map<String, dynamic>> rows;
  final Color color;
  const _DayBars({required this.rows, required this.color});

  @override
  Widget build(BuildContext context) {
    if (rows.isEmpty)
      return const Padding(
        padding: EdgeInsets.all(8),
        child: Text('No data in this period.'),
      );
    final maxV = rows
        .map((r) => (r['count'] as num).toDouble())
        .reduce((a, b) => a > b ? a : b);
    return SizedBox(
      height: 130,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final r in rows)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Text('${r['count']}', style: const TextStyle(fontSize: 12)),
                    Container(
                      height:
                          (maxV == 0
                              ? 2
                              : 80 * (r['count'] as num).toDouble() / maxV) +
                          2,
                      decoration: BoxDecoration(
                        color: color,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${r['date']}'.length >= 10
                          ? '${r['date']}'.substring(8)
                          : '${r['date']}',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
