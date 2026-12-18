import 'package:flutter/material.dart';

class ComingSoon extends StatelessWidget {
  final String title;
  final String note;
  final IconData icon;
  const ComingSoon({
    super.key,
    required this.title,
    required this.note,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 64,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(height: 12),
              Text(note, textAlign: TextAlign.center),
            ],
          ),
        ),
      ),
    );
  }
}
