import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../core/api.dart';
import '../../core/location.dart';
import '../../state/auth_state.dart';
import '../../widgets/common.dart';
import 'blood_request_detail.dart';

class NewRequestScreen extends StatefulWidget {
  const NewRequestScreen({super.key});
  @override
  State<NewRequestScreen> createState() => _NewRequestScreenState();
}

class _NewRequestScreenState extends State<NewRequestScreen> {
  final _form = GlobalKey<FormState>();
  String? _group;
  int _units = 1;
  String _urgency = 'urgent';
  final _hospital = TextEditingController();
  final _notes = TextEditingController();
  final _phone = TextEditingController();

  @override
  void initState() {
    super.initState();
    final auth = context.read<AuthState>();
    _group = auth.patient['bloodGroup'] as String?;
    _phone.text = (auth.user?['phone'] ?? '') as String;
  }

  @override
  void dispose() {
    _hospital.dispose();
    _notes.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    if (_group == null) {
      snack(context, 'Choose the blood group needed', error: true);
      return;
    }
    try {
      final pos = await LocationHelper.current();
      final body = <String, dynamic>{
        'bloodGroup': _group,
        'units': _units,
        'urgency': _urgency,
        'contactPhone': _phone.text.trim(),
        'lat': pos.latitude,
        'lng': pos.longitude,
      };
      if (_hospital.text.trim().isNotEmpty)
        body['hospitalName'] = _hospital.text.trim();
      if (_notes.text.trim().isNotEmpty) body['notes'] = _notes.text.trim();
      final r = await Api.I.post('/blood/requests', body);
      if (!mounted) return;
      final id = '${(r['request'] as Map)['_id']}';
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => RequestDetailScreen(id: id, justCreated: true),
        ),
      );
    } catch (e) {
      if (mounted) snack(context, errText(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Request blood')),
      body: Form(
        key: _form,
        child: ListView(
          padding: pagePadding(context),
          children: [
            const Text(
              'Blood banks near you and matching donors will be alerted instantly.',
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: _group,
              decoration: const InputDecoration(
                labelText: 'Blood group needed',
                prefixIcon: Icon(Icons.bloodtype),
              ),
              items: [
                for (final g in bloodGroups)
                  DropdownMenuItem(value: g, child: Text(g)),
              ],
              onChanged: (v) => setState(() => _group = v),
            ),
            const SizedBox(height: 14),
            InputDecorator(
              decoration: const InputDecoration(
                labelText: 'Units (bags) needed',
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconButton.filledTonal(
                    onPressed: _units > 1
                        ? () => setState(() => _units--)
                        : null,
                    icon: const Icon(Icons.remove),
                  ),
                  Text(
                    '$_units',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  IconButton.filledTonal(
                    onPressed: _units < 20
                        ? () => setState(() => _units++)
                        : null,
                    icon: const Icon(Icons.add),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              'How urgent?',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 6),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'emergency', label: Text('Emergency')),
                ButtonSegment(value: 'urgent', label: Text('Urgent')),
                ButtonSegment(value: 'planned', label: Text('Planned')),
              ],
              selected: {_urgency},
              onSelectionChanged: (s) => setState(() => _urgency = s.first),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _hospital,
              decoration: const InputDecoration(
                labelText: 'Hospital / where blood is needed',
                prefixIcon: Icon(Icons.local_hospital_outlined),
              ),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                labelText: 'Contact phone',
                prefixIcon: Icon(Icons.phone),
              ),
              validator: (v) =>
                  (v == null ||
                      !RegExp(r'^\+?[0-9\s-]{7,16}$').hasMatch(v.trim()))
                  ? 'Enter a valid phone number'
                  : null,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _notes,
              maxLength: 300,
              minLines: 1,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Notes (optional)',
                hintText: 'Patient condition, ward, deadline…',
              ),
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                const Icon(Icons.my_location, size: 18),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Your current location is used to find the nearest blood banks.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            BusyButton(
              label: 'Send request',
              icon: Icons.send,
              color: AppColors.critical,
              onPressed: _submit,
            ),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }
}
