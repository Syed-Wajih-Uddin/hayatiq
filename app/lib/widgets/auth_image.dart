import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../core/api.dart';

/// Loads an image that needs the login token (patient photos, Grad-CAM heatmaps).
class AuthImage extends StatefulWidget {
  final String? url;
  final double? height;
  final BoxFit fit;
  const AuthImage(this.url, {super.key, this.height, this.fit = BoxFit.cover});

  static final Map<String, Uint8List> _cache = {};

  @override
  State<AuthImage> createState() => _AuthImageState();
}

class _AuthImageState extends State<AuthImage> {
  Future<Uint8List>? _future;

  @override
  void initState() {
    super.initState();
    final u = widget.url;
    if (u != null) {
      final cached = AuthImage._cache[u];
      _future = cached != null
          ? Future.value(cached)
          : Api.I.getBytes(u).then((b) {
              AuthImage._cache[u] = b;
              return b;
            });
    }
  }

  @override
  Widget build(BuildContext context) {
    final box = Theme.of(context).colorScheme.surfaceContainerHighest;
    if (_future == null) {
      return Container(
        height: widget.height,
        color: box,
        child: const Center(child: Icon(Icons.image_not_supported_outlined)),
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        height: widget.height,
        width: double.infinity,
        child: FutureBuilder<Uint8List>(
          future: _future,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return Container(
                color: box,
                child: const Center(
                  child: CircularProgressIndicator(strokeWidth: 2.5),
                ),
              );
            }
            if (snap.hasError || snap.data == null) {
              return Container(
                color: box,
                child: const Center(child: Icon(Icons.broken_image_outlined)),
              );
            }
            return Image.memory(
              snap.data!,
              fit: widget.fit,
              gaplessPlayback: true,
            );
          },
        ),
      ),
    );
  }
}
