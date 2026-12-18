import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../core/api.dart';
import '../../core/location.dart';
import '../../state/auth_state.dart';
import '../../widgets/common.dart';

class ProfileEditScreen extends StatefulWidget {
  const ProfileEditScreen({super.key});
  @override
  State<ProfileEditScreen> createState() => _ProfileEditScreenState();
}

class _ProfileEditScreenState extends State<ProfileEditScreen> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _allergies = TextEditingController();
  final _conditions = TextEditingController();
  final _cName = List.generate(3, (_) => TextEditingController());
  final _cPhone = List.generate(3, (_) => TextEditingController());
  final _cEmail = List.generate(3, (_) => TextEditingController());
  String? _gender;
  String? _blood;
  DateTime? _dob;
  bool _isDonor = false;
  bool _donorAvailable = false;
  double? _lat;
  double? _lng;

  @override
  void initState() {
    super.initState();
    final auth = context.read<AuthState>();
    final p = auth.patient;
    _name.text = auth.name;
    _phone.text = (auth.user?['phone'] ?? '') as String;
    _gender = p['gender'] as String?;
    _blood = p['bloodGroup'] as String?;
    _dob = p['dob'] == null ? null : DateTime.tryParse('${p['dob']}');
    _allergies.text = (p['allergies'] as List? ?? []).join(', ');
    _conditions.text = (p['conditions'] as List? ?? []).join(', ');
    _isDonor = p['isDonor'] == true;
    _donorAvailable = p['donorAvailable'] == true;
    final contacts = (p['emergencyContacts'] as List? ?? []);
    for (var i = 0; i < contacts.length && i < 3; i++) {
      final c = Map<String, dynamic>.from(contacts[i] as Map);
      _cName[i].text = (c['name'] ?? '') as String;
      _cPhone[i].text = (c['phone'] ?? '') as String;
      _cEmail[i].text = (c['email'] ?? '') as String;
    }
  }

  @override
  void dispose() {
    for (final c in [
      _name,
      _phone,
      _allergies,
      _conditions,
      ..._cName,
      ..._cPhone,
      ..._cEmail,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  List<String> _split(String s) =>
      s.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
  String _fmt(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<void> _pickDob() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: _dob ?? DateTime(now.year - 25),
      firstDate: DateTime(1920),
      lastDate: now,
    );
    if (d != null) setState(() => _dob = d);
  }

  Future<void> _saveLocation() async {
    try {
      final pos = await LocationHelper.current();
      if (!mounted) return;
      setState(() {
        _lat = pos.latitude;
        _lng = pos.longitude;
      });
      snack(context, 'Location captured. Tap Save to keep it.');
    } catch (e) {
      if (mounted) snack(context, errText(e), error: true);
    }
  }

  Future<void> _save() async {
    final contacts = <Map<String, dynamic>>[];
    for (var i = 0; i < 3; i++) {
      final n = _cName[i].text.trim(),
          ph = _cPhone[i].text.trim(),
          em = _cEmail[i].text.trim();
      if (n.isEmpty && ph.isEmpty && em.isEmpty) continue;
      if (n.isEmpty || ph.isEmpty) {
        snack(
          context,
          'Each emergency contact needs a name and a phone number',
          error: true,
        );
        return;
      }
      contacts.add({'name': n, 'phone': ph, if (em.isNotEmpty) 'email': em});
    }
    final body = <String, dynamic>{
      'name': _name.text.trim(),
      'allergies': _split(_allergies.text),
      'conditions': _split(_conditions.text),
      'emergencyContacts': contacts,
      'isDonor': _isDonor,
      'donorAvailable': _isDonor && _donorAvailable,
    };
    if (_phone.text.trim().isNotEmpty) body['phone'] = _phone.text.trim();
    if (_gender != null) body['gender'] = _gender;
    if (_blood != null) body['bloodGroup'] = _blood;
    if (_dob != null) body['dob'] = _fmt(_dob!);
    if (_lat != null && _lng != null)
      body['location'] = {'lat': _lat, 'lng': _lng};
    try {
      final r = await Api.I.put('/patient/profile', body);
      if (!mounted) return;
      context.read<AuthState>().setUser(
        Map<String, dynamic>.from(r['user'] as Map),
      );
      snack(context, 'Profile saved');
      Navigator.pop(context);
    } catch (e) {
      if (mounted) snack(context, errText(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Edit health profile')),
      body: ListView(
        padding: pagePadding(context),
        children: [
          TextField(
            controller: _name,
            decoration: const InputDecoration(labelText: 'Full name'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(labelText: 'Phone'),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: _gender,
            decoration: const InputDecoration(labelText: 'Gender'),
            items: const [
              DropdownMenuItem(value: 'male', child: Text('Male')),
              DropdownMenuItem(value: 'female', child: Text('Female')),
              DropdownMenuItem(value: 'other', child: Text('Other')),
            ],
            onChanged: (v) => setState(() => _gender = v),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: _blood,
            decoration: const InputDecoration(labelText: 'Blood group'),
            items: [
              for (final g in bloodGroups)
                DropdownMenuItem(value: g, child: Text(g)),
            ],
            onChanged: (v) => setState(() => _blood = v),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _pickDob,
            icon: const Icon(Icons.cake_outlined),
            label: Text(
              _dob == null ? 'Date of birth' : 'Born: ${_fmt(_dob!)}',
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _allergies,
            decoration: const InputDecoration(
              labelText: 'Allergies (comma separated)',
              hintText: 'Penicillin, peanuts',
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _conditions,
            decoration: const InputDecoration(
              labelText: 'Medical conditions (comma separated)',
              hintText: 'Diabetes, asthma',
            ),
          ),
          const SectionTitle('Emergency contacts (up to 3)'),
          for (var i = 0; i < 3; i++) ...[
            Text(
              'Contact ${i + 1}',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: _cName[i],
              decoration: const InputDecoration(
                labelText: 'Name (e.g. Father)',
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _cPhone[i],
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'Phone'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _cEmail[i],
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(
                labelText: 'Email (we email them if you press SOS)',
              ),
            ),
            const SizedBox(height: 14),
          ],
          const SectionTitle('Blood donation'),
          SwitchListTile(
            title: const Text('I am a blood donor'),
            subtitle: const Text(
              'Nearby patients with a matching group can ask you for help',
            ),
            value: _isDonor,
            onChanged: (v) => setState(() => _isDonor = v),
          ),
          if (_isDonor) ...[
            SwitchListTile(
              title: const Text('Available to donate now'),
              value: _donorAvailable,
              onChanged: (v) => setState(() => _donorAvailable = v),
            ),
            OutlinedButton.icon(
              onPressed: _saveLocation,
              icon: const Icon(Icons.my_location),
              label: Text(
                _lat == null
                    ? 'Save my location (for donor matching)'
                    : 'Location captured',
              ),
            ),
          ],
          const SizedBox(height: 20),
          BusyButton(label: 'Save', onPressed: _save),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}
