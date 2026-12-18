import 'package:flutter/material.dart';

import '../../core/location.dart';
import '../../widgets/common.dart';

Future<bool> confirmDialog(
  BuildContext context,
  String title,
  String message, {
  String confirm = 'Confirm',
}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(confirm),
        ),
      ],
    ),
  );
  return r == true;
}

/// Latitude / longitude inputs with a "use my current location" helper.
class LatLngFields extends StatelessWidget {
  final TextEditingController lat;
  final TextEditingController lng;
  const LatLngFields({super.key, required this.lat, required this.lng});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: TextFormField(
                controller: lat,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                  signed: true,
                ),
                decoration: const InputDecoration(labelText: 'Latitude'),
                validator: _check(90),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextFormField(
                controller: lng,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                  signed: true,
                ),
                decoration: const InputDecoration(labelText: 'Longitude'),
                validator: _check(180),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        OutlinedButton.icon(
          icon: const Icon(Icons.my_location),
          label: const Text('Use my current location'),
          onPressed: () async {
            try {
              final p = await LocationHelper.current();
              lat.text = p.latitude.toStringAsFixed(6);
              lng.text = p.longitude.toStringAsFixed(6);
            } catch (e) {
              if (context.mounted) snack(context, errText(e), error: true);
            }
          },
        ),
        const Padding(
          padding: EdgeInsets.only(top: 4),
          child: Text(
            'Tip: in Google Maps, long-press the place and copy the two numbers shown at the top.',
            style: TextStyle(fontSize: 12),
          ),
        ),
      ],
    );
  }

  static String? Function(String?) _check(double max) => (v) {
    final d = double.tryParse((v ?? '').trim());
    if (d == null || d.abs() > max) return 'Invalid';
    return null;
  };
}

final RegExp phonePattern = RegExp(r'^\+?[0-9\s-]{7,16}$');

String? optionalPhone(String? v) {
  final t = (v ?? '').trim();
  if (t.isEmpty) return null;
  return phonePattern.hasMatch(t)
      ? null
      : 'Use digits only, 7 to 16 characters';
}
