// ignore_for_file: unnecessary_import, curly_braces_in_flow_control_structures

import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';

import '../l10n/ui.dart';

/// Target size (pixels) for stored product photos. Photos are center-cropped
/// to a square and saved as compressed JPEG before storing in SQLite.
const int kProductPhotoMaxSize = 300;
const int _kProductPhotoJpegQuality = 80;

/// True on Android/iOS where camera capture is available.
bool get productCameraAvailable =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS);

bool _isMobileGallerySupported() =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS);

/// Picks a photo from the camera or gallery, resizes it to about 300x300
/// and returns a compressed JPEG as base64. Returns null when cancelled.
Future<String?> pickProductPhoto({bool fromCamera = false}) async {
  if (fromCamera) {
    if (!productCameraAvailable) {
      throw const FormatException('ဤစက်တွင် ကင်မရာဖြင့် ရိုက်ခြင်း မရနိုင်ပါ။');
    }
    return _pickWithImagePicker(ImageSource.camera);
  }
  if (_isMobileGallerySupported()) {
    return _pickWithImagePicker(ImageSource.gallery);
  }
  // Desktop fallback: file picker.
  final file = await FilePicker.pickFile(type: FileType.image);
  if (file == null) return null;
  final bytes = await file.readAsBytes();
  if (bytes.length > 10 * 1024 * 1024) {
    throw const FormatException('ပုံဖိုင်သည် 10 MB ထက် မကျော်ရပါ။');
  }
  return encodeProductPhoto(bytes);
}

Future<String?> _pickWithImagePicker(ImageSource source) async {
  final picked = await ImagePicker().pickImage(
    source: source,
    maxWidth: 1600,
    maxHeight: 1600,
    imageQuality: 90,
  );
  if (picked == null) return null;
  final bytes = await picked.readAsBytes();
  if (bytes.length > 10 * 1024 * 1024) {
    throw const FormatException('ပုံဖိုင်သည် 10 MB ထက် မကျော်ရပါ။');
  }
  return encodeProductPhoto(bytes);
}

/// Center-crops the image to a square, resizes to [kProductPhotoMaxSize]
/// and encodes it as JPEG (quality 80). Returns base64 text.
Future<String> encodeProductPhoto(Uint8List bytes) {
  return compute(_encodeProductPhotoSync, bytes);
}

String _encodeProductPhotoSync(Uint8List bytes) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) throw const FormatException('ပုံဖတ်၍ မရပါ။');
  final oriented = img.bakeOrientation(decoded);
  final resized = img.copyResizeCropSquare(
    oriented,
    size: kProductPhotoMaxSize,
    interpolation: img.Interpolation.average,
  );
  final jpeg = img.encodeJpg(resized, quality: _kProductPhotoJpegQuality);
  return base64Encode(jpeg);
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

  Future<void> _pick({bool fromCamera = false}) async {
    setState(() { _picking = true; _error = null; });
    try {
      final photo = await pickProductPhoto(fromCamera: fromCamera);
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
        if (productCameraAvailable) ...[
          FilledButton.icon(
            key: const Key('take_product_photo_button'),
            onPressed: _picking ? null : () => _pick(fromCamera: true),
            icon: const Icon(Icons.camera_alt_outlined),
            label: const Text('ကင်မရာဖြင့် ရိုက်မည်'),
          ),
          const SizedBox(height: 8),
        ],
        OutlinedButton.icon(
          key: const Key('pick_product_photo_button'),
          onPressed: _picking ? null : () => _pick(),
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
