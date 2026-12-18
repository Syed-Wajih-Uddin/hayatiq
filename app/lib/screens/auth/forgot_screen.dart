import 'package:flutter/material.dart';

import '../../core/api.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
import '../../widgets/ui.dart';

class ForgotScreen extends StatefulWidget {
  const ForgotScreen({super.key});
  @override
  State<ForgotScreen> createState() => _ForgotScreenState();
}

class _ForgotScreenState extends State<ForgotScreen> {
  final _email = TextEditingController();
  final _code = TextEditingController();
  final _pw = TextEditingController();
  bool _codeSent = false;
  String? _devOtp;

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    _pw.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    try {
      final r = await Api.I.post('/auth/forgot-password', {
        'email': _email.text.trim(),
      });
      if (!mounted) return;
      setState(() {
        _codeSent = true;
        _devOtp = r['devOtp'] as String?;
      });
      snack(context, 'If the account exists, a code was sent.');
    } catch (e) {
      if (mounted) snack(context, errText(e), error: true);
    }
  }

  Future<void> _reset() async {
    try {
      await Api.I.post('/auth/reset-password', {
        'email': _email.text.trim(),
        'code': _code.text.trim(),
        'newPassword': _pw.text,
      });
      if (!mounted) return;
      snack(context, 'Password updated. Please sign in.');
      Navigator.pop(context);
    } catch (e) {
      if (mounted) snack(context, errText(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Reset password')),
      body: ListView(
        padding: pagePadding(context, top: 16, maxWidth: 420),
        children: [
          Text(
            _codeSent
                ? 'Enter the code from your email, then choose a new password.'
                : 'Enter your email and we will send you a 6-digit code.',
            style: Theme.of(context).textTheme.bodyLarge
                ?.copyWith(color: AppColors.muted),
          ),
          const SizedBox(height: 20),
          TextField(
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            enabled: !_codeSent,
            decoration: const InputDecoration(
              labelText: 'Email',
              prefixIcon: Icon(Icons.email_outlined),
            ),
          ),
          const SizedBox(height: 14),
          if (!_codeSent)
            BusyButton(label: 'Send reset code', onPressed: _send),
          if (_codeSent) ...[
            if (_devOtp != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Notice(
                  'Test mode code: $_devOtp',
                  tone: Tone.caution,
                ),
              ),
            TextField(
              controller: _code,
              keyboardType: TextInputType.number,
              maxLength: 6,
              decoration: const InputDecoration(
                labelText: '6-digit code',
                counterText: '',
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _pw,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'New password',
                helperText: 'At least 8 characters, with letters and numbers',
                prefixIcon: Icon(Icons.lock_outline),
              ),
            ),
            const SizedBox(height: 14),
            BusyButton(label: 'Set new password', onPressed: _reset),
          ],
        ],
      ),
    );
  }
}
