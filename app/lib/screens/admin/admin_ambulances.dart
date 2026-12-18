import 'package:flutter/material.dart';

import '../../widgets/ui.dart';
import '../../core/api.dart';
import '../../widgets/common.dart';
import 'admin_widgets.dart';

class AdminAmbulances extends StatefulWidget {
  const AdminAmbulances({super.key});
  @override
  State<AdminAmbulances> createState() => _AdminAmbulancesState();
}

class _AdminAmbulancesState extends State<AdminAmbulances> {
  late Future<List<Map<String, dynamic>>> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<Map<String, dynamic>>> _load() async {
    final r = await Api.I.get('/admin/ambulances');
    return (r['items'] as List? ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
  }

  void _reload() {
    setState(() {
      _future = _load();
    });
  }

  Future<void> _edit([Map<String, dynamic>? a]) async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => AmbulanceForm(existing: a)),
    );
    if (saved == true) _reload();
  }

  Future<void> _delete(Map<String, dynamic> a) async {
    if (!await confirmDialog(
      context,
      'Delete ${a['name']}?',
      'It will be removed from the ambulance finder.',
      confirm: 'Delete',
    ))
      return;
    if (!mounted) return;
    final r = await withLoading<Map<String, dynamic>>(
      context,
      'Deleting…',
      () => Api.I.delete('/admin/ambulances/${a['_id']}'),
    );
    if (r != null) _reload();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(),
        icon: const Icon(Icons.add),
        label: const Text('Add ambulance'),
      ),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done)
            return const Center(child: CircularProgressIndicator());
          if (snap.hasError)
            return ErrorRetry(message: errText(snap.error!), onRetry: _reload);
          final items = snap.data!;
          if (items.isEmpty)
            return const Center(child: Text('No ambulance services yet.'));
          return ListView.builder(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 90),
            itemCount: items.length,
            itemBuilder: (context, i) {
              final a = items[i];
              return Card(
                child: ListTile(
                  leading: const IconTile(
                    Icons.emergency_outlined,
                    tone: Tone.critical,
                  ),
                  title: Text('${a['name']}'),
                  subtitle: Text(
                    '${a['phone']}, ${a['city'] ?? ''}${a['provider'] != null ? ', ${a['provider']}' : ''}${a['isActive'] == false ? ', inactive' : ''}${a['isDemo'] == true ? ', demo' : ''}',
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        onPressed: () => _edit(a),
                        icon: const Icon(Icons.edit_outlined),
                      ),
                      IconButton(
                        onPressed: () => _delete(a),
                        icon: const Icon(Icons.delete_outline),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class AmbulanceForm extends StatefulWidget {
  final Map<String, dynamic>? existing;
  const AmbulanceForm({super.key, this.existing});
  @override
  State<AmbulanceForm> createState() => _AmbulanceFormState();
}

class _AmbulanceFormState extends State<AmbulanceForm> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _provider = TextEditingController();
  final _phone = TextEditingController();
  final _city = TextEditingController();
  final _lat = TextEditingController();
  final _lng = TextEditingController();
  bool _is24 = true;
  bool _active = true;

  @override
  void initState() {
    super.initState();
    final a = widget.existing;
    if (a != null) {
      _name.text = '${a['name'] ?? ''}';
      _provider.text = '${a['provider'] ?? ''}';
      _phone.text = '${a['phone'] ?? ''}';
      _city.text = '${a['city'] ?? ''}';
      final c = (a['location']?['coordinates'] as List?) ?? [];
      if (c.length == 2) {
        _lng.text = '${c[0]}';
        _lat.text = '${c[1]}';
      }
      _is24 = a['is24x7'] != false;
      _active = a['isActive'] != false;
    }
  }

  @override
  void dispose() {
    for (final c in [_name, _provider, _phone, _city, _lat, _lng]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final body = <String, dynamic>{
      'name': _name.text.trim(),
      'phone': _phone.text.trim(),
      'lat': double.parse(_lat.text.trim()),
      'lng': double.parse(_lng.text.trim()),
      'is24x7': _is24,
      'isActive': _active,
    };
    if (_provider.text.trim().isNotEmpty)
      body['provider'] = _provider.text.trim();
    if (_city.text.trim().isNotEmpty) body['city'] = _city.text.trim();
    try {
      if (widget.existing == null) {
        await Api.I.post('/admin/ambulances', body);
      } else {
        await Api.I.put('/admin/ambulances/${widget.existing!['_id']}', body);
      }
      if (!mounted) return;
      snack(context, 'Ambulance saved');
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
          widget.existing == null ? 'Add ambulance' : 'Edit ambulance',
        ),
      ),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextFormField(
              controller: _name,
              decoration: const InputDecoration(labelText: 'Service name'),
              validator: (v) =>
                  (v == null || v.trim().length < 2) ? 'Required' : null,
            ),
            const SizedBox(height: 10),
            TextFormField(
              controller: _provider,
              decoration: const InputDecoration(
                labelText: 'Provider (e.g. Edhi, Rescue 1122)',
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _phone,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(
                      labelText: 'Phone / helpline',
                    ),
                    validator: (v) =>
                        (v == null || v.trim().length < 3) ? 'Required' : null,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextFormField(
                    controller: _city,
                    decoration: const InputDecoration(labelText: 'City'),
                  ),
                ),
              ],
            ),
            const SectionTitle('Base location'),
            LatLngFields(lat: _lat, lng: _lng),
            SwitchListTile(
              title: const Text('Available 24/7'),
              value: _is24,
              onChanged: (v) {
                setState(() {
                  _is24 = v;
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
            const SizedBox(height: 12),
            BusyButton(
              label: 'Save ambulance',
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
