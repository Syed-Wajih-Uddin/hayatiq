import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/api.dart';
import '../../widgets/common.dart';
import 'admin_widgets.dart';

class AdminHospitals extends StatefulWidget {
  const AdminHospitals({super.key});
  @override
  State<AdminHospitals> createState() => _AdminHospitalsState();
}

class _AdminHospitalsState extends State<AdminHospitals> {
  final _city = TextEditingController();
  late Future<List<Map<String, dynamic>>> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  @override
  void dispose() {
    _city.dispose();
    super.dispose();
  }

  Future<List<Map<String, dynamic>>> _load() async {
    final q = <String, dynamic>{'limit': 100};
    if (_city.text.trim().isNotEmpty) q['city'] = _city.text.trim();
    final r = await Api.I.get('/admin/hospitals', query: q);
    return (r['items'] as List? ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
  }

  void _reload() {
    setState(() {
      _future = _load();
    });
  }

  Future<void> _edit([Map<String, dynamic>? h]) async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => HospitalForm(existing: h)),
    );
    if (saved == true) _reload();
  }

  Future<void> _delete(Map<String, dynamic> h) async {
    if (!await confirmDialog(
      context,
      'Delete ${h['name']}?',
      'It will no longer appear in emergency recommendations.',
      confirm: 'Delete',
    ))
      return;
    if (!mounted) return;
    final r = await withLoading<Map<String, dynamic>>(
      context,
      'Deleting…',
      () => Api.I.delete('/admin/hospitals/${h['_id']}'),
    );
    if (r != null) _reload();
  }

  Color _crowd(String c) => c == 'low'
      ? AppColors.positiveSoft
      : c == 'high'
      ? AppColors.criticalSoft
      : AppColors.cautionSoft;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(),
        icon: const Icon(Icons.add),
        label: const Text('Add hospital'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
            child: TextField(
              controller: _city,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _reload(),
              decoration: InputDecoration(
                hintText: 'Filter by city',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: IconButton(
                  icon: const Icon(Icons.arrow_forward),
                  onPressed: _reload,
                ),
              ),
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
                  return const Center(
                    child: Text(
                      'No hospitals. Add real hospitals so SOS can recommend them.',
                    ),
                  );
                return ListView.builder(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 90),
                  itemCount: items.length,
                  itemBuilder: (context, i) {
                    final h = items[i];
                    final beds = Map<String, dynamic>.from(
                      (h['beds'] ?? {}) as Map,
                    );
                    final crowd = '${h['crowdLevel'] ?? 'medium'}';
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
                                    '${h['name']}',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium
                                        ?.copyWith(fontWeight: FontWeight.w700),
                                  ),
                                ),
                                IconButton(
                                  onPressed: () => _edit(h),
                                  icon: const Icon(Icons.edit_outlined),
                                ),
                                IconButton(
                                  onPressed: () => _delete(h),
                                  icon: const Icon(Icons.delete_outline),
                                ),
                              ],
                            ),
                            Text(
                              '${h['city'] ?? ''}${h['address'] != null ? ', ${h['address']}' : ''}',
                            ),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 6,
                              runSpacing: -4,
                              children: [
                                Chip(
                                  label: Text(
                                    h['hasEmergency'] == true
                                        ? 'Emergency'
                                        : 'No emergency',
                                  ),
                                  visualDensity: VisualDensity.compact,
                                ),
                                Chip(
                                  label: Text(
                                    'Beds ${beds['available'] ?? 0}/${beds['total'] ?? 0}',
                                  ),
                                  visualDensity: VisualDensity.compact,
                                ),
                                Chip(
                                  label: Text(
                                    'Crowd: $crowd',
                                    style: const TextStyle(
                                      color: AppColors.ink,
                                    ),
                                  ),
                                  backgroundColor: _crowd(crowd),
                                  visualDensity: VisualDensity.compact,
                                ),
                                if (h['isActive'] == false)
                                  Chip(
                                    label: const Text('Inactive'),
                                    backgroundColor: AppColors.neutralSoft,
                                    visualDensity: VisualDensity.compact,
                                  ),
                                if (h['isDemo'] == true)
                                  const Chip(
                                    label: Text('Demo'),
                                    visualDensity: VisualDensity.compact,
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

class HospitalForm extends StatefulWidget {
  final Map<String, dynamic>? existing;
  const HospitalForm({super.key, this.existing});
  @override
  State<HospitalForm> createState() => _HospitalFormState();
}

class _HospitalFormState extends State<HospitalForm> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _city = TextEditingController();
  final _address = TextEditingController();
  final _phone = TextEditingController();
  final _lat = TextEditingController();
  final _lng = TextEditingController();
  final _depts = TextEditingController();
  final _total = TextEditingController(text: '0');
  final _avail = TextEditingController(text: '0');
  final _icu = TextEditingController(text: '0');
  String _crowd = 'medium';
  bool _emergency = true;
  bool _active = true;

  @override
  void initState() {
    super.initState();
    final h = widget.existing;
    if (h != null) {
      _name.text = '${h['name'] ?? ''}';
      _city.text = '${h['city'] ?? ''}';
      _address.text = '${h['address'] ?? ''}';
      _phone.text = '${h['phone'] ?? ''}';
      final c = (h['location']?['coordinates'] as List?) ?? [];
      if (c.length == 2) {
        _lng.text = '${c[0]}';
        _lat.text = '${c[1]}';
      }
      _depts.text = (h['departments'] as List? ?? []).join(', ');
      final b = Map<String, dynamic>.from((h['beds'] ?? {}) as Map);
      _total.text = '${b['total'] ?? 0}';
      _avail.text = '${b['available'] ?? 0}';
      _icu.text = '${b['icuAvailable'] ?? 0}';
      _crowd = '${h['crowdLevel'] ?? 'medium'}';
      _emergency = h['hasEmergency'] != false;
      _active = h['isActive'] != false;
    }
  }

  @override
  void dispose() {
    for (final c in [
      _name,
      _city,
      _address,
      _phone,
      _lat,
      _lng,
      _depts,
      _total,
      _avail,
      _icu,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _intCheck(String? v) =>
      int.tryParse((v ?? '').trim()) == null || int.parse(v!.trim()) < 0
      ? 'Whole number'
      : null;

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final body = <String, dynamic>{
      'name': _name.text.trim(),
      'lat': double.parse(_lat.text.trim()),
      'lng': double.parse(_lng.text.trim()),
      'hasEmergency': _emergency,
      'isActive': _active,
      'crowdLevel': _crowd,
      'departments': _depts.text
          .split(',')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList(),
      'beds': {
        'total': int.parse(_total.text.trim()),
        'available': int.parse(_avail.text.trim()),
        'icuAvailable': int.parse(_icu.text.trim()),
      },
    };
    if (_city.text.trim().isNotEmpty) body['city'] = _city.text.trim();
    if (_address.text.trim().isNotEmpty) body['address'] = _address.text.trim();
    if (_phone.text.trim().isNotEmpty) body['phone'] = _phone.text.trim();
    try {
      if (widget.existing == null) {
        await Api.I.post('/admin/hospitals', body);
      } else {
        await Api.I.put('/admin/hospitals/${widget.existing!['_id']}', body);
      }
      if (!mounted) return;
      snack(context, 'Hospital saved');
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) snack(context, errText(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.existing == null ? 'Add hospital' : 'Edit hospital'),
      ),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextFormField(
              controller: _name,
              decoration: const InputDecoration(labelText: 'Hospital name'),
              validator: (v) =>
                  (v == null || v.trim().length < 2) ? 'Required' : null,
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
              controller: _address,
              decoration: const InputDecoration(labelText: 'Address'),
            ),
            const SectionTitle('Location'),
            LatLngFields(lat: _lat, lng: _lng),
            const SectionTitle('Services'),
            TextFormField(
              controller: _depts,
              decoration: const InputDecoration(
                labelText: 'Departments (comma separated)',
                hintText: 'Emergency, Cardiology, Dermatology',
              ),
            ),
            SwitchListTile(
              title: const Text('Has an emergency department'),
              value: _emergency,
              onChanged: (v) {
                setState(() {
                  _emergency = v;
                });
              },
            ),
            SwitchListTile(
              title: const Text('Active (shown to patients)'),
              value: _active,
              onChanged: (v) {
                setState(() {
                  _active = v;
                });
              },
            ),
            const SectionTitle('Capacity'),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _total,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Total beds'),
                    validator: _intCheck,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextFormField(
                    controller: _avail,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Available'),
                    validator: _intCheck,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextFormField(
                    controller: _icu,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'ICU free'),
                    validator: _intCheck,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: _crowd,
              decoration: const InputDecoration(labelText: 'Crowd level'),
              items: const [
                DropdownMenuItem(value: 'low', child: Text('Low')),
                DropdownMenuItem(value: 'medium', child: Text('Medium')),
                DropdownMenuItem(value: 'high', child: Text('High')),
              ],
              onChanged: (v) {
                setState(() {
                  _crowd = v ?? 'medium';
                });
              },
            ),
            const SizedBox(height: 18),
            BusyButton(
              label: 'Save hospital',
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
