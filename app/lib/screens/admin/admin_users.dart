import 'package:flutter/material.dart';

import '../../widgets/ui.dart';
import '../../core/theme.dart';
import '../../core/api.dart';
import '../../widgets/common.dart';
import 'admin_widgets.dart';

class AdminUsers extends StatefulWidget {
  const AdminUsers({super.key});
  @override
  State<AdminUsers> createState() => _AdminUsersState();
}

class _AdminUsersState extends State<AdminUsers> {
  final _q = TextEditingController();
  String _role = 'all';
  String _status = 'all';
  final List<Map<String, dynamic>> _items = [];
  int _total = 0;
  int _page = 1;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load(reset: true);
  }

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  Future<void> _load({bool reset = false}) async {
    if (reset) {
      _page = 1;
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final q = <String, dynamic>{'page': _page, 'limit': 25};
      if (_role != 'all') q['role'] = _role;
      if (_status != 'all') q['status'] = _status;
      if (_q.text.trim().isNotEmpty) q['q'] = _q.text.trim();
      final r = await Api.I.get('/admin/users', query: q);
      final items = (r['items'] as List? ?? [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      if (!mounted) return;
      setState(() {
        if (reset) _items.clear();
        _items.addAll(items);
        _total = (r['total'] as num?)?.toInt() ?? _items.length;
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = errText(e);
        });
      }
    }
  }

  Future<void> _toggle(Map<String, dynamic> u) async {
    final suspend = u['status'] != 'suspended';
    if (!await confirmDialog(
      context,
      suspend ? 'Suspend ${u['name']}?' : 'Re-activate ${u['name']}?',
      suspend
          ? 'They will be signed out and cannot log in.'
          : 'They will be able to log in again.',
    ))
      return;
    if (!mounted) return;
    final r = await withLoading<Map<String, dynamic>>(
      context,
      'Saving…',
      () => Api.I.patch('/admin/users/${u['_id']}/status', {
        'status': suspend ? 'suspended' : 'active',
      }),
    );
    if (r != null) _load(reset: true);
  }

  Color _statusColor(String s) {
    if (s == 'active') return AppColors.positive;
    if (s == 'pending') return AppColors.caution;
    return AppColors.critical;
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
          child: TextField(
            controller: _q,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _load(reset: true),
            decoration: InputDecoration(
              hintText: 'Search name or email',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: IconButton(
                icon: const Icon(Icons.arrow_forward),
                onPressed: () => _load(reset: true),
              ),
            ),
          ),
        ),
        SizedBox(
          height: 54,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            children: [
              for (final r in [
                'all',
                'patient',
                'doctor',
                'bloodbank',
                'admin',
              ])
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(r),
                    selected: _role == r,
                    onSelected: (_) {
                      setState(() {
                        _role = r;
                      });
                      _load(reset: true);
                    },
                  ),
                ),
              const VerticalDivider(),
              for (final s in [
                'all',
                'active',
                'pending',
                'suspended',
                'rejected',
              ])
                Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: ChoiceChip(
                    label: Text(s),
                    selected: _status == s,
                    onSelected: (_) {
                      setState(() {
                        _status = s;
                      });
                      _load(reset: true);
                    },
                  ),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              '$_total user(s)',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
              ? ErrorRetry(message: _error!, onRetry: () => _load(reset: true))
              : ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: _items.length + (_items.length < _total ? 1 : 0),
                  itemBuilder: (context, i) {
                    if (i == _items.length) {
                      return Padding(
                        padding: const EdgeInsets.all(8),
                        child: OutlinedButton(
                          onPressed: () {
                            _page++;
                            _load();
                          },
                          child: const Text('Load more'),
                        ),
                      );
                    }
                    final u = _items[i];
                    final status = '${u['status']}';
                    final canToggle =
                        u['role'] != 'admin' &&
                        (status == 'active' || status == 'suspended');
                    return Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            CircleAvatar(
                              child: Text(
                                '${u['name']}'.isEmpty
                                    ? '?'
                                    : '${u['name']}'[0].toUpperCase(),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${u['name']}',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 16,
                                    ),
                                  ),
                                  Text(
                                    '${u['email']}',
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodyMedium,
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${u['role']}, joined ${timeAgo(u['createdAt'])}${u['emailVerified'] == true ? '' : ', email not verified'}',
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                StatusTag(
                                  status,
                                  color: _statusColor(status),
                                ),
                                if (canToggle)
                                  TextButton(
                                    style: TextButton.styleFrom(
                                      minimumSize: const Size(0, 32),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                      ),
                                      tapTargetSize:
                                          MaterialTapTargetSize.shrinkWrap,
                                    ),
                                    onPressed: () => _toggle(u),
                                    child: Text(
                                      status == 'suspended'
                                          ? 'Activate'
                                          : 'Suspend',
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
