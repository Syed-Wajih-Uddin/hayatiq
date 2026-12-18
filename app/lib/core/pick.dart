import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../widgets/common.dart';

/// Asks "camera or gallery?" and returns the chosen image (or null).
Future<XFile?> chooseImage(BuildContext context) async {
  final src = await showModalBottomSheet<ImageSource>(
    context: context,
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.photo_camera_outlined),
            title: const Text('Take a photo'),
            onTap: () => Navigator.pop(ctx, ImageSource.camera),
          ),
          ListTile(
            leading: const Icon(Icons.photo_library_outlined),
            title: const Text('Choose from gallery'),
            onTap: () => Navigator.pop(ctx, ImageSource.gallery),
          ),
        ],
      ),
    ),
  );
  if (src == null) return null;
  try {
    return await ImagePicker().pickImage(
      source: src,
      imageQuality: 92,
      maxWidth: 2400,
    );
  } catch (_) {
    if (context.mounted)
      snack(
        context,
        'Could not open the camera or gallery. Check app permissions.',
        error: true,
      );
    return null;
  }
}

String mimeFor(String path) {
  final p = path.toLowerCase();
  if (p.endsWith('.png')) return 'image/png';
  if (p.endsWith('.webp')) return 'image/webp';
  if (p.endsWith('.pdf')) return 'application/pdf';
  return 'image/jpeg';
}

class PickedDoc {
  final String path;
  final String mime;
  const PickedDoc(this.path, this.mime);
}

/// Lab reports: photo, gallery image, or a PDF/image file (for example one received on WhatsApp).
Future<PickedDoc?> chooseReportFile(BuildContext context) async {
  final choice = await showModalBottomSheet<String>(
    context: context,
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.photo_camera_outlined),
            title: const Text('Take a photo of the report'),
            onTap: () => Navigator.pop(ctx, 'camera'),
          ),
          ListTile(
            leading: const Icon(Icons.photo_library_outlined),
            title: const Text('Choose a photo from gallery'),
            onTap: () => Navigator.pop(ctx, 'gallery'),
          ),
          ListTile(
            leading: const Icon(Icons.picture_as_pdf_outlined),
            title: const Text('Choose a PDF or file'),
            subtitle: const Text('e.g. a report sent on WhatsApp'),
            onTap: () => Navigator.pop(ctx, 'file'),
          ),
        ],
      ),
    ),
  );
  if (choice == null) return null;
  try {
    if (choice == 'file') {
      const group = XTypeGroup(
        label: 'Reports',
        extensions: ['pdf', 'jpg', 'jpeg', 'png', 'webp'],
        mimeTypes: ['application/pdf', 'image/jpeg', 'image/png', 'image/webp'],
      );
      final f = await openFile(acceptedTypeGroups: [group]);
      if (f == null) return null;
      return PickedDoc(f.path, mimeFor(f.name.contains('.') ? f.name : f.path));
    }
    final img = await ImagePicker().pickImage(
      source: choice == 'camera' ? ImageSource.camera : ImageSource.gallery,
      imageQuality: 92,
      maxWidth: 2400,
    );
    return img == null ? null : PickedDoc(img.path, mimeFor(img.path));
  } catch (_) {
    if (context.mounted)
      snack(
        context,
        'Could not open the file picker. Check app permissions.',
        error: true,
      );
    return null;
  }
}
