import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../../../theme/addad_theme.dart';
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

    final url = workshop.logoUrl.trim();
    if (url.startsWith('https://')) {
      return CircleAvatar(
        radius: radius,
        backgroundColor: colorScheme.surfaceContainerHighest,
        backgroundImage: NetworkImage(url),
        onBackgroundImageError: (_, __) {},
      );
    }

    // No logo: the shop's initial in gold on petrol, as in the identity file.
    return Container(
      width: radius * 2,
      height: radius * 2,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: AddadColors.petrol,
        borderRadius: BorderRadius.circular(radius * 0.55),
      ),
      child: Text(
        workshop.shopInitial,
        style: TextStyle(
          color: AddadColors.gold,
          fontSize: radius * 0.9,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
