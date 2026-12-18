import 'package:flutter/material.dart';

import '../../widgets/ui.dart';
import '../../core/theme.dart';
import '../../core/api.dart';
import '../../widgets/common.dart';
import 'admin_widgets.dart';

class AdminBloodBanks extends StatefulWidget {
  const AdminBloodBanks({super.key});
  @override
  State<AdminBloodBanks> createState() => _AdminBloodBanksState();
}

class _AdminBloodBanksState extends State<AdminBloodBanks> {
  String _status = 'all';
  late Future<List<Map<String, dynamic>>> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<Map<String, dynamic>>> _load() async {
    final r = await Api.I.get(
      '/admin/bloodbanks',
      query: _status == 'all' ? null : {'status': _status},
    );
    return (r['items'] as List? ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
  }

  void _reload() {
    setState(() {
      _future = _load();
    });
  }

  Future<void> _edit([Map<String, dynamic>? b]) async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => BloodBankForm(existing: b)),
    );
    if (saved == true) _reload();
  }

  Future<void> _review(Map<String, dynamic> b, String decision) async {
    if (!await confirmDialog(
      context,
      '${decision[0].toUpperCase()}${decision.substring(1)} ${b['name']}?',
      'This changes whether it receives blood requests.',
    ))
      return;
    if (!mounted) return;
    final r = await withLoading<Map<String, dynamic>>(
      context,
      'Saving…',
      () => Api.I.post('/admin/bloodbanks/${b['_id']}/review', {
        'decision': decision,
      }),
    );
    if (r != null) _reload();
  }

  Color _statusColor(String s) {
    if (s == 'approved') return AppColors.positive;
    if (s == 'pending') return AppColors.caution;
    return AppColors.critical;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(),
        icon: const Icon(Icons.add),
        label: const Text('Add blood bank'),
      ),
      body: Column(
        children: [
          SizedBox(
            height: 54,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              children: [
                for (final s in [
                  'all',
                  'pending',
                  'approved',
                  'suspended',
                  'rejected',
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(s),
                      selected: _status == s,
                      onSelected: (_) {
                        setState(() {
                          _status = s;
                          _future = _load();
                        });
                      },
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
                    onRetry: _reload,
                  );
                final items = snap.data!;
                if (items.isEmpty)
                  return const Center(child: Text('No blood banks here.'));
                return ListView.builder(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 90),
                  itemCount: items.length,
                  itemBuilder: (context, i) {
                    final b = items[i];
                    final status = '${b['status']}';
                    final inv = Map<String, dynamic>.from(
                      (b['inventory'] ?? {}) as Map,
                    );
                    final total = inv.values.fold<num>(
                      0,
                      (s, v) => s + (v is num ? v : 0),
                    );
                    return Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    '${b['name']}',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium
                                        ?.copyWith(fontWeight: FontWeight.w700),
                                  ),
                                ),
                                StatusTag(
                                  status,
                                  color: _statusColor(status),
                                ),
                              ],
                            ),
                            Text(
                              '${b['city'] ?? ''}${b['address'] != null ? ', ${b['address']}' : ''}',
                            ),
                            Text(
                              '${b['phone'] ?? ''}, $total units in stock${b['isDemo'] == true ? ', demo' : ''}',
                            ),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 6,
                              children: [
                                for (final e in inv.entries.where(
                                  (e) => e.value is num && (e.value as num) > 0,
                                ))
                                  Chip(
                                    label: Text(
                                      '${e.key}: ${e.value}',
                                      style: const TextStyle(fontSize: 11),
                                    ),
                                    visualDensity: VisualDensity.compact,
                                  ),
                              ],
                            ),
                            Wrap(
                              spacing: 8,
                              children: [
                                TextButton.icon(
                                  onPressed: () => _edit(b),
                                  icon: const Icon(Icons.edit_outlined),
                                  label: const Text('Edit'),
                                ),
                                if (status != 'approved')
                                  TextButton.icon(
                                    onPressed: () => _review(b, 'approved'),
                                    icon: const Icon(
                                      Icons.check_circle_outline,
                                    ),
                                    label: const Text('Approve'),
                                  ),
                                if (status == 'approved')
                                  TextButton.icon(
                                    onPressed: () => _review(b, 'suspended'),
                                    icon: const Icon(
                                      Icons.pause_circle_outline,
                                    ),
                                    label: const Text('Suspend'),
                                  ),
                                if (status == 'pending')
                                  TextButton.icon(
                                    onPressed: () => _review(b, 'rejected'),
                                    icon: const Icon(Icons.cancel_outlined),
                                    label: const Text('Reject'),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class BloodBankForm extends StatefulWidget {
  final Map<String, dynamic>? existing;
  const BloodBankForm({super.key, this.existing});
  @override
  State<BloodBankForm> createState() => _BloodBankFormState();
}

class _BloodBankFormState extends State<BloodBankForm> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _city = TextEditingController();
  final _address = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _lat = TextEditingController();
  final _lng = TextEditingController();

  @override
  void initState() {
    super.initState();
    final b = widget.existing;
    if (b != null) {
      _name.text = '${b['name'] ?? ''}';
      _city.text = '${b['city'] ?? ''}';
      _address.text = '${b['address'] ?? ''}';
      _phone.text = '${b['phone'] ?? ''}';
      _email.text = '${b['email'] ?? ''}';
      final c = (b['location']?['coordinates'] as List?) ?? [];
      if (c.length == 2) {
        _lng.text = '${c[0]}';
        _lat.text = '${c[1]}';
      }
    }
  }

  @override
  void dispose() {
    for (final c in [_name, _city, _address, _phone, _email, _lat, _lng]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final body = <String, dynamic>{
      'name': _name.text.trim(),
      'lat': double.parse(_lat.text.trim()),
      'lng': double.parse(_lng.text.trim()),
    };
    if (_city.text.trim().isNotEmpty) body['city'] = _city.text.trim();
    if (_address.text.trim().isNotEmpty) body['address'] = _address.text.trim();
    if (_phone.text.trim().isNotEmpty) body['phone'] = _phone.text.trim();
    if (_email.text.trim().isNotEmpty) body['email'] = _email.text.trim();
    try {
      if (widget.existing == null) {
        await Api.I.post('/admin/bloodbanks', body);
      } else {
        await Api.I.put('/admin/bloodbanks/${widget.existing!['_id']}', body);
      }
      if (!mounted) return;
      snack(context, 'Blood bank saved');
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) snack(context, errText(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.existing == null ? 'Add blood bank' : 'Edit blood bank',
        ),
      ),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextFormField(
              controller: _name,
              decoration: const InputDecoration(labelText: 'Blood bank name'),
              validator: (v) =>
                  (v == null || v.trim().length < 2) ? 'Required' : null,
            ),
            const SizedBox(height: 10),
            TextFormField(
              controller: _address,
              decoration: const InputDecoration(labelText: 'Address'),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _city,
                    decoration: const InputDecoration(labelText: 'City'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextFormField(
                    controller: _phone,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(labelText: 'Phone'),
                    validator: optionalPhone,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            TextFormField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(labelText: 'Email (optional)'),
              validator: (v) =>
                  (v == null || v.trim().isEmpty || v.contains('@'))
                  ? null
                  : 'Invalid email',
            ),
            const SectionTitle('Location'),
            LatLngFields(lat: _lat, lng: _lng),
            const SizedBox(height: 18),
            BusyButton(
              label: 'Save blood bank',
              icon: Icons.save,
              onPressed: _save,
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}
