import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../theme/addad_theme.dart';

/// Optional photo (invoice, odometer): a dashed button, then a thumbnail
/// with «حذف». Hands back JPEG bytes, already shrunk for upload.
class PhotoAttachButton extends StatefulWidget {
  const PhotoAttachButton({
    super.key,
    required this.label,
    required this.onChanged,
    this.picker,
  });

  final String label;
  final ValueChanged<Uint8List?> onChanged;

  /// For tests.
  final ImagePicker? picker;

  @override
  State<PhotoAttachButton> createState() => _PhotoAttachButtonState();
}

class _PhotoAttachButtonState extends State<PhotoAttachButton> {
  Uint8List? _bytes;

  Future<void> _pick() async {
    final source = kIsWeb
        ? ImageSource.gallery
        : await showModalBottomSheet<ImageSource>(
            context: context,
            showDragHandle: true,
            builder: (context) => SafeArea(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ListTile(
                    leading: const Icon(Icons.photo_camera_outlined),
                    title: const Text('التقاط صورة'),
                    onTap: () => Navigator.pop(context, ImageSource.camera),
                  ),
                  ListTile(
                    leading: const Icon(Icons.photo_library_outlined),
                    title: const Text('من المعرض'),
                    onTap: () => Navigator.pop(context, ImageSource.gallery),
                  ),
                ],
              ),
            ),
          );
    if (source == null) return;
    try {
      final file = await (widget.picker ?? ImagePicker()).pickImage(
        source: source,
        maxWidth: 1600,
        imageQuality: 70,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      setState(() => _bytes = bytes);
      widget.onChanged(bytes);
    } catch (e) {
      debugPrint('PhotoAttachButton: $e');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تعذّر فتح الكاميرا أو المعرض'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final bytes = _bytes;
    if (bytes != null) {
      return Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child:
                Image.memory(bytes, width: 56, height: 56, fit: BoxFit.cover),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              '${widget.label}: مرفقة',
              style: const TextStyle(fontSize: 13),
            ),
          ),
          TextButton(
            onPressed: () {
              setState(() => _bytes = null);
              widget.onChanged(null);
            },
            child: const Text('حذف'),
          ),
        ],
      );
    }
    return OutlinedButton.icon(
      onPressed: _pick,
      style: OutlinedButton.styleFrom(
        foregroundColor: AddadColors.petrol,
        minimumSize: const Size.fromHeight(46),
        side: const BorderSide(color: Color(0xFF9FB0AE)),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      icon: const Icon(Icons.photo_camera_outlined, size: 20),
      label: Text(widget.label),
    );
  }
}
