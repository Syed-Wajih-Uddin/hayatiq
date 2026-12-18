import 'dart:async';

import 'package:flutter/material.dart';

import '../../widgets/ui.dart';
import '../../core/theme.dart';
import '../../core/api.dart';
import '../../core/launch.dart';
import '../../widgets/common.dart';

/// Live view of one blood request. Refreshes every 6 seconds while the request is open.
class RequestDetailScreen extends StatefulWidget {
  final String id;
  final bool justCreated;
  const RequestDetailScreen({
    super.key,
    required this.id,
    this.justCreated = false,
  });
  @override
  State<RequestDetailScreen> createState() => _RequestDetailScreenState();
}

class _RequestDetailScreenState extends State<RequestDetailScreen> {
  Map<String, dynamic>? _r;
  String? _error;
  Timer? _timer;
  int _lastResponses = -1;

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(const Duration(seconds: 6), (_) {
      if (_r == null || _r!['status'] == 'open') _load();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = await Api.I.get('/blood/requests/${widget.id}');
      if (!mounted) return;
      final count = (r['responses'] as List? ?? []).length;
      if (_lastResponses >= 0 && count > _lastResponses)
        snack(context, 'New response received!');
      setState(() {
        _r = r;
        _error = null;
        _lastResponses = count;
      });
    } catch (e) {
      if (mounted && _r == null) setState(() => _error = errText(e));
    }
  }

  Future<void> _setStatus(String status) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          status == 'fulfilled' ? 'Mark as fulfilled?' : 'Cancel this request?',
        ),
        content: Text(
          status == 'fulfilled'
              ? 'Blood banks will stop receiving this request.'
              : 'Blood banks and donors will no longer see it.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Back'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final r = await withLoading<Map<String, dynamic>>(
      context,
      'Updating…',
      () => Api.I.patch('/blood/requests/${widget.id}/status', {
        'status': status,
      }),
    );
    if (r != null) _load();
  }

  @override
  Widget build(BuildContext context) {
    final r = _r;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Blood request'),
        actions: [
          IconButton(tooltip: 'Refresh', onPressed: _load, icon: const Icon(Icons.refresh)),
        ],
      ),
      body: r == null
          ? (_error != null
                ? ErrorRetry(message: _error!, onRetry: _load)
                : const Center(child: CircularProgressIndicator()))
          : _body(r),
    );
  }

  Widget _body(Map<String, dynamic> r) {
    final theme = Theme.of(context);
    final status = '${r['status']}';
    final open = status == 'open';
    final responses = (r['responses'] as List? ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    final matched = (r['matchedBanks'] as List? ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    final group = '${r['bloodGroup']}';

    return ListView(
      padding: pagePadding(context),
      children: [
        ResultBanner(
          figure: group,
          title:
              '${r['units']} units, ${urgencyLabel('${r['urgency']}').toLowerCase()}',
          subtitle: [
            if ((r['hospitalName'] ?? '').toString().isNotEmpty)
              '${r['hospitalName']}',
            open ? timeLeft(r['expiresAt']) : 'Status: $status',
          ].join('\n'),
          color: urgencyColor('${r['urgency']}'),
        ),
        if (widget.justCreated && open)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(
              'Request sent to ${matched.length} blood bank(s) and ${r['donorsNotified'] ?? 0} nearby donor(s). Responses appear below automatically.',
              style: theme.textTheme.bodyMedium,
            ),
          ),
        const SectionTitle('Responses'),
        if (responses.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  if (open)
                    const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(strokeWidth: 2.5),
                    ),
                  if (open) const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      open
                          ? 'Waiting for blood banks and donors to respond… this page updates by itself. You can also call the banks below.'
                          : 'No responses were received.',
                    ),
                  ),
                ],
              ),
            ),
          ),
        for (final x in responses) _responseCard(x),
        const SectionTitle('Blood banks alerted'),
        if (matched.isEmpty)
          const Text(
            'No approved blood bank was found within 100 km. Try the nearby list or call 1122.',
          ),
        for (final m in matched) _bankTile(m, group),
        if (open) ...[
          const SizedBox(height: 18),
          BusyButton(
            label: 'Mark as fulfilled',
            icon: Icons.check_circle_outline,
            onPressed: () => _setStatus('fulfilled'),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
            ),
            onPressed: () => _setStatus('cancelled'),
            child: const Text('Cancel request'),
          ),
        ],
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _responseCard(Map<String, dynamic> x) {
    final isBank = x['kind'] == 'bank';
    final status = '${x['status']}';
    final name = '${isBank ? x['bankName'] : x['donorName']}';
    final units = x['unitsOffered'];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  isBank ? Icons.local_hospital : Icons.person,
                  color: responseColor(status),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    name,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 16,
                    ),
                  ),
                ),
                StatusTag(responseLabel(status), color: responseColor(status)),
              ],
            ),
            if (units != null && status != 'unavailable')
              Text('Can provide: $units unit(s)'),
            if ((x['message'] ?? '').toString().isNotEmpty)
              Text('“${x['message']}”'),
            Text(
              timeAgo(x['at']),
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (status != 'unavailable') ...[
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.positive,
                  ),
                  onPressed: () => callNumber(context, x['phone'] as String?),
                  icon: const Icon(Icons.call),
                  label: Text(isBank ? 'Call blood bank' : 'Call donor'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _bankTile(Map<String, dynamic> m, String group) {
    final bank = Map<String, dynamic>.from((m['bank'] ?? {}) as Map);
    final exact = m['exactStock'] ?? 0;
    return Card(
      child: ListTile(
        leading: const IconTile(Icons.local_hospital_outlined),
        title: Text('${bank['name'] ?? 'Blood bank'}'),
        subtitle: Text('${m['distanceKm']} km, $group in stock: $exact'),
        trailing: IconButton(
          tooltip: 'Call',
          icon: const Icon(Icons.call),
          onPressed: () => callNumber(context, bank['phone'] as String?),
        ),
      ),
    );
  }
}
