import 'package:flutter/material.dart';

import '../../widgets/ui.dart';
import '../../core/theme.dart';
import '../../core/api.dart';
import '../../widgets/common.dart';

class StockTab extends StatefulWidget {
  final Map<String, dynamic> bank;
  final void Function(Map<String, dynamic>) onBankUpdated;
  const StockTab({super.key, required this.bank, required this.onBankUpdated});
  @override
  State<StockTab> createState() => _StockTabState();
}

class _StockTabState extends State<StockTab> {
  final Map<String, int> _inv = {};
  bool _dirty = false;
  Map<String, dynamic>? _stats;

  @override
  void initState() {
    super.initState();
    final inv = Map<String, dynamic>.from(
      (widget.bank['inventory'] ?? {}) as Map,
    );
    for (final g in bloodGroups) {
      _inv[g] = (inv[g] as num?)?.toInt() ?? 0;
    }
    _loadStats();
  }

  Future<void> _loadStats() async {
    try {
      final r = await Api.I.get('/bloodbank/stats');
      if (mounted) setState(() => _stats = r);
    } catch (_) {}
  }

  void _change(String g, int delta) => setState(() {
    _inv[g] = (_inv[g]! + delta).clamp(0, 5000);
    _dirty = true;
  });

  Future<void> _edit(String g) async {
    final c = TextEditingController(text: '${_inv[g]}');
    final v = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Units of $g'),
        content: TextField(
          controller: c,
          keyboardType: TextInputType.number,
          autofocus: true,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, int.tryParse(c.text.trim())),
            child: const Text('Set'),
          ),
        ],
      ),
    );
    c.dispose();
    if (v != null) {
      setState(() {
        _inv[g] = v.clamp(0, 5000);
        _dirty = true;
      });
    }
  }

  Future<void> _save() async {
    try {
      final r = await Api.I.put(
        '/bloodbank/inventory',
        Map<String, dynamic>.from(_inv),
      );
      if (!mounted) return;
      widget.onBankUpdated(Map<String, dynamic>.from(r['bank'] as Map));
      setState(() => _dirty = false);
      snack(context, 'Stock saved. Patients now see the new numbers.');
      _loadStats();
    } catch (e) {
      if (mounted) snack(context, errText(e), error: true);
    }
  }

  Color _tint(int n) {
    if (n == 0) return AppColors.criticalSoft;
    if (n <= 2) return AppColors.cautionSoft;
    return AppColors.positiveSoft;
  }

  @override
  Widget build(BuildContext context) {
    final s = _stats;
    final updated = widget.bank['inventoryUpdatedAt'];
    final total = _inv.values.fold<int>(0, (a, b) => a + b);
    return ListView(
      padding: pagePadding(context),
      children: [
        if (s != null)
          Row(
            children: [
              _stat(
                'Open requests',
                '${s['openRequests']}',
                AppColors.critical,
              ),
              _stat('Responded', '${s['responded']}', AppColors.positive),
              _stat('Total units', '$total', AppColors.info),
            ],
          ),
        const SizedBox(height: 8),
        Text(
          updated == null
              ? 'Stock has not been set yet.'
              : 'Last saved ${timeAgo(updated)}',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 8),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          childAspectRatio: 1.45,
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          children: [
            for (final g in bloodGroups)
              Card(
                color: _tint(_inv[g]!),
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        g,
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                          color: AppColors.ink,
                        ),
                      ),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          IconButton(
                            onPressed: _inv[g]! > 0
                                ? () => _change(g, -1)
                                : null,
                            icon: const Icon(Icons.remove_circle_outline),
                          ),
                          InkWell(
                            onTap: () => _edit(g),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 4,
                              ),
                              child: Text(
                                '${_inv[g]}',
                                style: const TextStyle(
                                  fontSize: 24,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.ink,
                                ),
                              ),
                            ),
                          ),
                          IconButton(
                            onPressed: () => _change(g, 1),
                            icon: const Icon(Icons.add_circle_outline),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          'Tap a number to type an exact value. Red = out of stock, orange = low (2 or fewer).',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 12),
        if (_dirty)
          BusyButton(label: 'Save stock', icon: Icons.save, onPressed: _save),
        const SizedBox(height: 16),
      ],
    );
  }

  Widget _stat(String label, String value, Color c) => Expanded(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Panel(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: Theme.of(context).textTheme.bodySmall),
            Text(
              value,
              style: Theme.of(context).textTheme.headlineSmall
                  ?.copyWith(color: c),
            ),
          ],
        ),
      ),
    ),
  );
}
