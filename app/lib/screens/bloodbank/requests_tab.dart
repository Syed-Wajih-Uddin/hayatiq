import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme.dart';
import '../../widgets/ui.dart';
import '../../core/api.dart';
import '../../core/launch.dart';
import '../../widgets/common.dart';

/// Live list of blood requests sent to this bank. Polls every 8 seconds.
class RequestsTab extends StatefulWidget {
  final String bankName;
  const RequestsTab({super.key, required this.bankName});
  @override
  State<RequestsTab> createState() => _RequestsTabState();
}

class _RequestsTabState extends State<RequestsTab> {
  String _status = 'open';
  List<Map<String, dynamic>> _items = [];
  bool _loading = true;
  String? _error;
  Timer? _timer;
  final Set<String> _seen = {};
  bool _firstLoad = true;

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(
      const Duration(seconds: 8),
      (_) => _load(silent: true),
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) setState(() => _loading = true);
    try {
      final r = await Api.I.get(
        '/bloodbank/requests',
        query: {'status': _status},
      );
      final items = (r['items'] as List? ?? [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      if (!mounted) return;
      if (_status == 'open') {
        final fresh = items
            .where((i) => !_seen.contains('${i['id']}'))
            .toList();
        if (!_firstLoad && fresh.isNotEmpty) {
          HapticFeedback.heavyImpact();
          final f = fresh.first;
          snack(
            context,
            'New blood request: ${f['units']} units of ${f['bloodGroup']} (${urgencyLabel('${f['urgency']}')})',
          );
        }
        _seen.addAll(items.map((i) => '${i['id']}'));
        _firstLoad = false;
      }
      setState(() {
        _items = items;
        _error = null;
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          if (!silent || _items.isEmpty) _error = errText(e);
        });
      }
    }
  }

  Future<void> _respond(Map<String, dynamic> r) async {
    final done = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _RespondSheet(request: r),
    );
    if (done == true) _load(silent: true);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
          child: SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'open', label: Text('Open')),
              ButtonSegment(value: 'fulfilled', label: Text('Fulfilled')),
              ButtonSegment(value: 'expired', label: Text('Expired')),
            ],
            selected: {_status},
            onSelectionChanged: (s) {
              setState(() => _status = s.first);
              _load();
            },
          ),
        ),
        if (_status == 'open')
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
            child: Row(
              children: [
                const Icon(Icons.sync, size: 14),
                const SizedBox(width: 6),
                Text(
                  'Live: checking for new requests every 8 seconds',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
              ? ErrorRetry(message: _error!, onRetry: _load)
              : _items.isEmpty
              ? Center(
                  child: Text(
                    _status == 'open'
                        ? 'No open requests right now.'
                        : 'Nothing here.',
                  ),
                )
              : RefreshIndicator(
                  onRefresh: () => _load(silent: true),
                  child: ListView.builder(
                    padding: pagePadding(context),
                    itemCount: _items.length,
                    itemBuilder: (_, i) => _card(_items[i]),
                  ),
                ),
        ),
      ],
    );
  }

  Widget _card(Map<String, dynamic> r) {
    final urgency = '${r['urgency']}';
    final mine = r['myResponse'] == null
        ? null
        : Map<String, dynamic>.from(r['myResponse'] as Map);
    final loc = Map<String, dynamic>.from((r['location'] ?? {}) as Map);
    final open = r['status'] == 'open';
    return Card(
      clipBehavior: Clip.antiAlias,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(width: 8, color: urgencyColor(urgency)),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                          '${r['bloodGroup']}, ${r['units']} units',
                          style: Theme.of(context).textTheme.headlineSmall
                              ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                        ),
                        const SizedBox(width: 8),
                        StatusTag(
                          urgencyLabel(urgency),
                          color: urgencyColor(urgency),
                        ),
                      ],
                    ),
                    if ((r['hospitalName'] ?? '').toString().isNotEmpty)
                      Text('At: ${r['hospitalName']}'),
                    Text(
                      '${r['patientName'] ?? 'Patient'}, ${r['distanceKm'] ?? '?'} km away, ${timeAgo(r['createdAt'])}',
                    ),
                    if (open)
                      Text(
                        timeLeft(r['expiresAt']),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    if ((r['notes'] ?? '').toString().isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text('Note: ${r['notes']}'),
                      ),
                    if (mine != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Row(
                          children: [
                            Icon(
                              Icons.check_circle,
                              size: 18,
                              color: responseColor('${mine['status']}'),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                'You responded: ${responseLabel('${mine['status']}')}${mine['unitsOffered'] != null && mine['status'] != 'unavailable' ? ' (${mine['unitsOffered']} units)' : ''}',
                              ),
                            ),
                          ],
                        ),
                      ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => callNumber(
                              context,
                              r['contactPhone'] as String?,
                            ),
                            icon: const Icon(Icons.call),
                            label: const Text('Call'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => openLink(
                              context,
                              mapsLinkFor(loc['lat'], loc['lng']),
                            ),
                            icon: const Icon(Icons.map_outlined),
                            label: const Text('Map'),
                          ),
                        ),
                      ],
                    ),
                    if (open) ...[
                      const SizedBox(height: 8),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: () => _respond(r),
                          icon: const Icon(Icons.reply),
                          label: Text(
                            mine == null ? 'Respond' : 'Update response',
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RespondSheet extends StatefulWidget {
  final Map<String, dynamic> request;
  const _RespondSheet({required this.request});
  @override
  State<_RespondSheet> createState() => _RespondSheetState();
}

class _RespondSheetState extends State<_RespondSheet> {
  String _status = 'available';
  final _units = TextEditingController();
  final _message = TextEditingController();

  @override
  void initState() {
    super.initState();
    _units.text = '${widget.request['units']}';
  }

  @override
  void dispose() {
    _units.dispose();
    _message.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final body = <String, dynamic>{'status': _status};
    if (_status != 'unavailable') {
      final n = int.tryParse(_units.text.trim());
      if (n == null || n < 1) {
        snack(context, 'Enter how many units you can provide', error: true);
        return;
      }
      body['unitsOffered'] = n;
    }
    if (_message.text.trim().isNotEmpty) body['message'] = _message.text.trim();
    try {
      await Api.I.post(
        '/bloodbank/requests/${widget.request['id']}/respond',
        body,
      );
      if (!mounted) return;
      snack(context, 'Response sent to the patient');
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) snack(context, errText(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        20,
        20,
        20 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Respond: ${widget.request['units']} units of ${widget.request['bloodGroup']}',
              style: Theme.of(context).textTheme.titleLarge
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 14),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'available', label: Text('Available')),
                ButtonSegment(value: 'partial', label: Text('Partial')),
                ButtonSegment(value: 'unavailable', label: Text('No stock')),
              ],
              selected: {_status},
              onSelectionChanged: (s) => setState(() => _status = s.first),
            ),
            const SizedBox(height: 12),
            if (_status != 'unavailable')
              TextField(
                controller: _units,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Units you can provide',
                ),
              ),
            if (_status != 'unavailable') const SizedBox(height: 12),
            TextField(
              controller: _message,
              maxLength: 150,
              decoration: const InputDecoration(
                labelText: 'Message to patient (optional)',
                hintText: 'e.g. Come to the counter, bring a donor slip',
              ),
            ),
            const SizedBox(height: 8),
            BusyButton(
              label: 'Send response',
              icon: Icons.send,
              onPressed: _send,
            ),
          ],
        ),
      ),
    );
  }
}
