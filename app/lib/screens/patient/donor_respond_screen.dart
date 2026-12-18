import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../core/api.dart';
import '../../state/auth_state.dart';
import '../../widgets/common.dart';

/// Opened from a "someone nearby needs blood" notification.
class DonorRespondScreen extends StatefulWidget {
  final String requestId;
  final String title;
  final String body;
  const DonorRespondScreen({
    super.key,
    required this.requestId,
    required this.title,
    required this.body,
  });
  @override
  State<DonorRespondScreen> createState() => _DonorRespondScreenState();
}

class _DonorRespondScreenState extends State<DonorRespondScreen> {
  final _phone = TextEditingController();
  final _message = TextEditingController();

  @override
  void initState() {
    super.initState();
    _phone.text = (context.read<AuthState>().user?['phone'] ?? '') as String;
  }

  @override
  void dispose() {
    _phone.dispose();
    _message.dispose();
    super.dispose();
  }

  Future<void> _respond() async {
    final body = <String, dynamic>{};
    if (_phone.text.trim().isNotEmpty) body['phone'] = _phone.text.trim();
    if (_message.text.trim().isNotEmpty) body['message'] = _message.text.trim();
    try {
      await Api.I.post(
        '/blood/requests/${widget.requestId}/donor-respond',
        body,
      );
      if (!mounted) return;
      snack(context, 'Thank you! The patient can now contact you.');
      Navigator.pop(context);
    } catch (e) {
      if (mounted) snack(context, errText(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Can you donate?')),
      body: ListView(
        padding: pagePadding(context),
        children: [
          Icon(Icons.bloodtype, size: 64, color: AppColors.critical),
          const SizedBox(height: 10),
          Text(
            widget.title,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleLarge
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Text(widget.body, textAlign: TextAlign.center),
          const SizedBox(height: 20),
          const Text(
            'If you tap “I can donate”, the patient will see your name and phone number so they can contact you. You can decline by simply going back.',
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(
              labelText: 'Phone number to share',
              prefixIcon: Icon(Icons.phone),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _message,
            maxLength: 150,
            decoration: const InputDecoration(
              labelText: 'Message (optional)',
              hintText: 'e.g. I can reach in 30 minutes',
            ),
          ),
          const SizedBox(height: 8),
          BusyButton(
            label: 'I can donate',
            icon: Icons.favorite,
            color: AppColors.critical,
            onPressed: _respond,
          ),
          const SizedBox(height: 8),
          Text(
            'Only donate if you are healthy and it has been 3+ months since your last donation.',
            style: Theme.of(context).textTheme.bodySmall,
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}
