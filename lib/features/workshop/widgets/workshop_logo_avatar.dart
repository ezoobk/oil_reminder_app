import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../models/workshop_models.dart';

class WorkshopLogoAvatar extends StatelessWidget {
  const WorkshopLogoAvatar({
    super.key,
    required this.workshop,
    this.radius = 26,
  });

  final WorkshopProfile workshop;
  final double radius;

  Uint8List? _decodeLogo() {
    final raw = workshop.logoBase64.trim();
    if (raw.isEmpty) return null;
    try {
      return base64Decode(raw);
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final bytes = _decodeLogo();

    if (bytes != null && bytes.isNotEmpty) {
      return CircleAvatar(
        radius: radius,
        backgroundColor: colorScheme.surfaceContainerHighest,
        backgroundImage: MemoryImage(bytes),
      );
    }

    return CircleAvatar(
      radius: radius,
      backgroundColor: colorScheme.tertiaryContainer,
      foregroundColor: colorScheme.onTertiaryContainer,
      child: Icon(
        Icons.build_circle_outlined,
        size: radius * 1.15,
      ),
    );
  }
}
