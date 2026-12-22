// ignore_for_file: curly_braces_in_flow_control_structures

import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import '../l10n/ui.dart';

/// Picks an image and stores a small PNG thumbnail with the product.
Future<String?> pickProductPhoto() async {
  final file = await FilePicker.pickFile(type: FileType.image);
  if (file == null) return null;
  final size = await file.length();
  if (size == null || size > 10 * 1024 * 1024) {
    throw const FormatException('ပုံဖိုင်သည် 10 MB ထက် မကျော်ရပါ။');
  }
  final bytes = await file.readAsBytes();
  if (bytes.length > 10 * 1024 * 1024) {
    throw const FormatException('ပုံဖိုင်သည် 10 MB ထက် မကျော်ရပါ။');
  }
  final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
  try {
    final descriptor = await ui.ImageDescriptor.encoded(buffer);
    try {
      final wide = descriptor.width >= descriptor.height;
      final codec = await descriptor.instantiateCodec(
        targetWidth: wide && descriptor.width > 512 ? 512 : null,
        targetHeight: !wide && descriptor.height > 512 ? 512 : null,
      );
      try {
        final frame = await codec.getNextFrame();
        try {
          final data = await frame.image.toByteData(
            format: ui.ImageByteFormat.png,
          );
          if (data == null) throw const FormatException('ပုံဖတ်၍ မရပါ။');
          return base64Encode(
            data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
          );
        } finally {
          frame.image.dispose();
        }
      } finally {
        codec.dispose();
      }
    } finally {
      descriptor.dispose();
    }
  } finally {
    buffer.dispose();
  }
}

final Map<String, Uint8List?> _decodedPhotoCache = {};

Uint8List? _decodePhoto(String? photoBase64) {
  if (photoBase64 == null || photoBase64.isEmpty) return null;
  if (_decodedPhotoCache.containsKey(photoBase64)) {
    return _decodedPhotoCache[photoBase64];
  }
  Uint8List? bytes;
  try {
    bytes = base64Decode(photoBase64);
  } on FormatException {
    bytes = null;
  }
  if (_decodedPhotoCache.length >= 1000) {
    _decodedPhotoCache.remove(_decodedPhotoCache.keys.first);
  }
  _decodedPhotoCache[photoBase64] = bytes;
  return bytes;
}

class ProductPhoto extends StatelessWidget {
  const ProductPhoto({
    super.key,
    required this.photoBase64,
    this.size = 48,
    this.radius = 9,
  });

  final String? photoBase64;
  final double? size;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final bytes = _decodePhoto(photoBase64);
    final iconSize = (size ?? 48) * 0.45;
    final placeholder = ColoredBox(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: Center(child: Icon(Icons.image_outlined, size: iconSize)),
    );
    final image = bytes == null
        ? placeholder
        : Image.memory(
            bytes,
            fit: BoxFit.cover,
            gaplessPlayback: true,
            filterQuality: FilterQuality.medium,
            errorBuilder: (_, _, _) => ColoredBox(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              child: Center(
                child: Icon(Icons.broken_image_outlined, size: iconSize),
              ),
            ),
          );
    return RepaintBoundary(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: size == null
            ? SizedBox.expand(child: image)
            : SizedBox.square(dimension: size, child: image),
      ),
    );
  }
}

/// Returns an empty string to remove the photo, or null when cancelled.
Future<String?> editProductPhoto(BuildContext context, String? initial) {
  return showDialog<String>(
    context: context,
    builder: (_) => _ProductPhotoDialog(initial: initial),
  );
}

class _ProductPhotoDialog extends StatefulWidget {
  const _ProductPhotoDialog({this.initial});
  final String? initial;

  @override
  State<_ProductPhotoDialog> createState() => _ProductPhotoDialogState();
}

class _ProductPhotoDialogState extends State<_ProductPhotoDialog> {
  late String? _photo = widget.initial;
  String? _error;
  bool _picking = false;

  Future<void> _pick() async {
    setState(() { _picking = true; _error = null; });
    try {
      final photo = await pickProductPhoto();
      if (mounted && photo != null) setState(() => _photo = photo);
    } catch (e) {
      if (mounted) setState(() => _error = e is FormatException
          ? e.message : 'ပုံဖိုင်ကို ဖတ်၍မရပါ။');
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('ပစ္စည်းပုံ ထည့်ရန်'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ProductPhoto(photoBase64: _photo, size: 160),
        if (_error != null) Text(_error!),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: _picking ? null : _pick,
          icon: const Icon(Icons.photo_library_outlined),
          label: const Text('ပုံရွေးမည်'),
        ),
        if (_photo != null)
          TextButton(
            onPressed: () => setState(() => _photo = null),
            child: const Text('ပုံဖယ်မည်'),
          ),
      ],
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('မလုပ်တော့ပါ')),
      FilledButton(
        onPressed: _picking ? null : () => Navigator.pop(context, _photo ?? ''),
        child: const Text('အတည်ပြုမည်'),
      ),
    ],
  );
}
