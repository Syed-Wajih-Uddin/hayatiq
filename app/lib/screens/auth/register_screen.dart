import 'package:flutter/material.dart';

import '../../core/api.dart';
import '../../core/location.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
import 'otp_screen.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});
  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _form = GlobalKey<FormState>();
  String _role = 'patient';
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _pw = TextEditingController();
  // patient
  String? _gender;
  String? _blood;
  DateTime? _dob;
  // doctor
  String? _specialty;
  final _license = TextEditingController();
  final _qualification = TextEditingController();
  final _experience = TextEditingController();
  final _city = TextEditingController();
  // blood bank
  final _org = TextEditingController();
  final _address = TextEditingController();
  double? _lat;
  double? _lng;

  @override
  void dispose() {
    for (final c in [
      _name,
      _email,
      _phone,
      _pw,
      _license,
      _qualification,
      _experience,
      _city,
      _org,
      _address,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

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

  Future<void> _useLocation() async {
    try {
      final p = await LocationHelper.current();
      if (!mounted) return;
      setState(() {
        _lat = p.latitude;
        _lng = p.longitude;
      });
    } catch (e) {
      if (mounted) snack(context, errText(e), error: true);
    }
  }

  String _fmtDate(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    final body = <String, dynamic>{
      'role': _role,
      'name': _name.text.trim(),
      'email': _email.text.trim(),
      'password': _pw.text,
    };
    if (_phone.text.trim().isNotEmpty) body['phone'] = _phone.text.trim();
    if (_role == 'patient') {
      if (_gender != null) body['gender'] = _gender;
      if (_blood != null) body['bloodGroup'] = _blood;
      if (_dob != null) body['dob'] = _fmtDate(_dob!);
    } else if (_role == 'doctor') {
      if (_specialty == null) {
        snack(context, 'Choose your specialty', error: true);
        return;
      }
      body['specialty'] = _specialty;
      body['licenseNo'] = _license.text.trim();
      if (_qualification.text.trim().isNotEmpty)
        body['qualification'] = _qualification.text.trim();
      if (_experience.text.trim().isNotEmpty)
        body['experienceYears'] = int.tryParse(_experience.text.trim()) ?? 0;
      if (_city.text.trim().isNotEmpty) body['city'] = _city.text.trim();
    } else {
      if (_lat == null || _lng == null) {
        snack(
          context,
          'Tap "Use my current location" so patients can find you',
          error: true,
        );
        return;
      }
      body['orgName'] = _org.text.trim();
      body['address'] = _address.text.trim();
      body['lat'] = _lat;
      body['lng'] = _lng;
      if (_license.text.trim().isNotEmpty)
        body['licenseNo'] = _license.text.trim();
      if (_city.text.trim().isNotEmpty) body['city'] = _city.text.trim();
    }
    try {
      final r = await Api.I.post('/auth/register', body);
      if (!mounted) return;
      if (r['requiresApproval'] == true) {
        snack(
          context,
          'Account created. After verifying your email, an admin must approve it.',
        );
      }
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => OtpScreen.verifyEmail(
            email: _email.text.trim(),
            devOtp: r['devOtp'] as String?,
          ),
        ),
      );
    } catch (e) {
      if (mounted) snack(context, errText(e), error: true);
    }
  }

  String? _required(String? v) =>
      (v == null || v.trim().isEmpty) ? 'Required' : null;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Create account')),
      body: Form(
        key: _form,
        child: ListView(
          padding: pagePadding(context, top: 12, maxWidth: 520),
          children: [
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(
                  value: 'patient',
                  label: Text('Patient'),
                  icon: Icon(Icons.person),
                ),
                ButtonSegment(
                  value: 'doctor',
                  label: Text('Doctor'),
                  icon: Icon(Icons.medical_services),
                ),
                ButtonSegment(
                  value: 'bloodbank',
                  label: Text('Blood bank'),
                  icon: Icon(Icons.bloodtype),
                ),
              ],
              selected: {_role},
              onSelectionChanged: (s) => setState(() => _role = s.first),
            ),
            const SizedBox(height: 18),
            TextFormField(
              controller: _name,
              decoration: InputDecoration(
                labelText: _role == 'bloodbank'
                    ? 'Contact person name'
                    : 'Full name',
              ),
              validator: (v) =>
                  (v == null || v.trim().length < 2) ? 'Enter your name' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(
                labelText: 'Email',
                helperText: 'We send your verification code here',
              ),
              validator: (v) => (v == null || !v.contains('@'))
                  ? 'Enter a valid email'
                  : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                labelText: 'Phone',
                hintText: '03001234567',
              ),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _pw,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'Password',
                helperText: 'At least 8 characters, with letters and numbers',
              ),
              validator: (v) =>
                  (v == null ||
                      v.length < 8 ||
                      !RegExp(r'[A-Za-z]').hasMatch(v) ||
                      !RegExp(r'\d').hasMatch(v))
                  ? 'Min 8 chars with letters and numbers'
                  : null,
            ),
            if (_role == 'patient') ...[
              const SectionTitle('Health basics (optional)'),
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
                icon: const Icon(Icons.calendar_today_outlined),
                label: Text(
                  _dob == null ? 'Date of birth' : 'Born: ${_fmtDate(_dob!)}',
                ),
              ),
            ],
            if (_role == 'doctor') ...[
              const SectionTitle('Professional details'),
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: _specialty,
                decoration: const InputDecoration(labelText: 'Specialty'),
                items: [
                  for (final s in specialties)
                    DropdownMenuItem(
                      value: s,
                      child: Text(s, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (v) => setState(() => _specialty = v),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _license,
                decoration: const InputDecoration(
                  labelText: 'Medical license / PMDC number',
                ),
                validator: _required,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _qualification,
                decoration: const InputDecoration(
                  labelText: 'Qualification (e.g. MBBS, FCPS)',
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _experience,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Years of experience',
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _city,
                decoration: const InputDecoration(labelText: 'City'),
              ),
              const SizedBox(height: 8),
              const Text(
                'Your account will be reviewed by an admin before you can accept patients.',
                style: TextStyle(color: AppColors.muted),
              ),
            ],
            if (_role == 'bloodbank') ...[
              const SectionTitle('Blood bank details'),
              TextFormField(
                controller: _org,
                decoration: const InputDecoration(labelText: 'Blood bank name'),
                validator: _required,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _address,
                decoration: const InputDecoration(labelText: 'Address'),
                validator: _required,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _city,
                decoration: const InputDecoration(labelText: 'City'),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _license,
                decoration: const InputDecoration(
                  labelText: 'License number (optional)',
                ),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _useLocation,
                icon: const Icon(Icons.my_location),
                label: Text(
                  _lat == null
                      ? 'Use my current location (stand at the blood bank)'
                      : 'Location saved (${_lat!.toStringAsFixed(4)}, ${_lng!.toStringAsFixed(4)})',
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'An admin will approve your blood bank before requests are sent to you.',
                style: TextStyle(color: AppColors.muted),
              ),
            ],
            const SizedBox(height: 22),
            BusyButton(label: 'Create account', onPressed: _submit),
          ],
        ),
      ),
    );
  }
}
