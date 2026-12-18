import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/api.dart';
import '../../core/theme.dart';
import '../../state/auth_state.dart';
import '../../widgets/common.dart';
import '../../widgets/ui.dart';

class OtpScreen extends StatefulWidget {
  final bool twoFactor;
  final String? challenge;
  final String? email;
  final String? devOtp;
  const OtpScreen._({
    required this.twoFactor,
    this.challenge,
    this.email,
    this.devOtp,
  });

  factory OtpScreen.twoFactor({required String challenge, String? devOtp}) =>
      OtpScreen._(twoFactor: true, challenge: challenge, devOtp: devOtp);
  factory OtpScreen.verifyEmail({required String email, String? devOtp}) =>
      OtpScreen._(twoFactor: false, email: email, devOtp: devOtp);

  @override
  State<OtpScreen> createState() => _OtpScreenState();
}

class _OtpScreenState extends State<OtpScreen> {
  final _code = TextEditingController();
  String? _devOtp;

  @override
  void initState() {
    super.initState();
    _devOtp = widget.devOtp;
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    final code = _code.text.trim();
    if (code.length != 6) {
      snack(context, 'Enter the 6-digit code', error: true);
      return;
    }
    try {
      if (widget.twoFactor) {
        await context.read<AuthState>().verify2fa(widget.challenge!, code);
        if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
      } else {
        await Api.I.post('/auth/verify-email', {
          'email': widget.email,
          'code': code,
        });
        if (!mounted) return;
        snack(context, 'Email verified. You can sign in now.');
        Navigator.of(context).popUntil((r) => r.isFirst);
      }
    } catch (e) {
      if (mounted) snack(context, errText(e), error: true);
    }
  }

  Future<void> _resend() async {
    try {
      final r = await Api.I.post('/auth/resend-code', {
        'email': widget.email,
        'purpose': 'verify',
      });
      if (!mounted) return;
      setState(() => _devOtp = r['devOtp'] as String?);
      snack(context, 'A new code was sent');
    } catch (e) {
      if (mounted) snack(context, errText(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.twoFactor ? 'Two-factor verification' : 'Verify your email',
        ),
      ),
      body: SingleChildScrollView(
        padding: pagePadding(context, top: 24, maxWidth: 420),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: IconTile(
                widget.twoFactor
                    ? Icons.shield_outlined
                    : Icons.mark_email_read_outlined,
                size: 64,
              ),
            ),
            const SizedBox(height: 20),
            Text(
              widget.twoFactor
                  ? 'We emailed you a 6-digit code to finish signing in.'
                  : 'We sent a 6-digit code to ${widget.email}. Enter it to activate your account.',
              textAlign: TextAlign.center,
            ),
            if (_devOtp != null) ...[
              const SizedBox(height: 12),
              Notice('Test mode code: $_devOtp', tone: Tone.caution),
            ],
            const SizedBox(height: 20),
            TextField(
              controller: _code,
              keyboardType: TextInputType.number,
              maxLength: 6,
              textAlign: TextAlign.center,
              autofillHints: const [AutofillHints.oneTimeCode],
              style: const TextStyle(
                fontSize: 28,
                letterSpacing: 10,
                fontWeight: FontWeight.w600,
              ),
              decoration: const InputDecoration(counterText: ''),
            ),
            const SizedBox(height: 12),
            BusyButton(label: 'Verify', onPressed: _verify),
            const SizedBox(height: 8),
            if (!widget.twoFactor)
              TextButton(onPressed: _resend, child: const Text('Resend code')),
            if (widget.twoFactor)
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Back to sign in (to get a new code)'),
              ),
          ],
        ),
      ),
    );
  }
}
