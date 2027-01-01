import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../../../theme/addad_theme.dart';
import '../../../widgets/addad_brand.dart';
import '../models/workshop_models.dart';

/// Where the poster's QR code leads: the app's store page, with the workshop
/// as the install referrer so installs can be counted per workshop later.
/// Customers are linked to the workshop when it scans their car.
String workshopPosterUrl(String workshopId) =>
    'https://play.google.com/store/apps/details?id=ly.addad.app'
    '&referrer=${Uri.encodeComponent('workshop=$workshopId')}';

/// The A5 reception poster: «امسح، ولن تنسى موعد زيتك».
class WorkshopPoster extends StatelessWidget {
  const WorkshopPoster({
    super.key,
    required this.workshop,
    required this.rules,
  });

  final WorkshopProfile workshop;
  final List<LoyaltyRule> rules;

  /// «الزيارة الخامسة: خصم 10%»؛ the first active rule, or nothing.
  String? get _offer {
    final active = rules.where((r) => r.isActive).toList()
      ..sort((a, b) => a.requiredVisits.compareTo(b.requiredVisits));
    if (active.isEmpty) return null;
    final r = active.first;
    return 'الزيارة رقم ${r.requiredVisits}: ${r.rewardSummary}'
        '${r.isRecurring ? ' · تتكرر' : ''}';
  }

  @override
  Widget build(BuildContext context) {
    const ink = AddadColors.petrol;
    final offer = _offer;
    final place = [
      if (workshop.city.trim().isNotEmpty) workshop.city.trim(),
      if (workshop.address.trim().isNotEmpty) workshop.address.trim(),
    ].join(' · ');

    Widget step(String n, String text) => Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Row(
            children: [
              Container(
                width: 30,
                height: 30,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  color: AddadColors.gold,
                  shape: BoxShape.circle,
                ),
                child: Text(
                  n,
                  style: const TextStyle(
                    color: ink,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  text,
                  style:
                      const TextStyle(color: AddadColors.surface, fontSize: 15),
                ),
              ),
            ],
          ),
        );

    return AspectRatio(
      aspectRatio: 148 / 210,
      child: Container(
        color: ink,
        padding: const EdgeInsets.fromLTRB(22, 22, 22, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: AddadColors.gold,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    workshop.shopInitial,
                    style: const TextStyle(
                      color: ink,
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    workshop.shopName,
                    maxLines: 2,
                    style: const TextStyle(
                      color: AddadColors.surface,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const AddadLogo(
                  size: 24,
                  arcColor: AddadColors.surface,
                  dropColor: AddadColors.gold,
                ),
                const SizedBox(width: 4),
                const Text(
                  'عدّاد',
                  style: TextStyle(
                    color: AddadColors.surface,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            const Text(
              'امسح، ولن تنسى موعد زيتك',
              style: TextStyle(
                color: AddadColors.surface,
                fontSize: 26,
                fontWeight: FontWeight.w700,
                height: 1.25,
              ),
            ),
            const SizedBox(height: 18),
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: QrImageView(
                    data: workshopPosterUrl(workshop.id),
                    size: 132,
                    padding: EdgeInsets.zero,
                    semanticsLabel: 'رمز QR للورشة',
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      step('1', 'امسح الرمز بكاميرا هاتفك'),
                      step('2', 'أضف سيارتك في «عدّاد»'),
                      step('3', 'نذكّرك قبل موعد الزيت'),
                    ],
                  ),
                ),
              ],
            ),
            const Spacer(),
            if (offer != null)
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AddadColors.gold,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'وكل زيارة تقرّبك من مكافأة',
                      style: TextStyle(color: ink, fontSize: 13),
                    ),
                    Text(
                      offer,
                      style: const TextStyle(
                        color: ink,
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Text(
                    place,
                    style:
                        const TextStyle(color: Color(0xFF9FB8B6), fontSize: 12),
                  ),
                ),
                if (workshop.phoneNumber.trim().isNotEmpty)
                  Text(
                    workshop.phoneNumber.trim(),
                    textDirection: TextDirection.ltr,
                    style:
                        const TextStyle(color: Color(0xFF9FB8B6), fontSize: 12),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Preview of the poster with a button to share it as an image for printing.
class WorkshopPosterScreen extends StatefulWidget {
  const WorkshopPosterScreen({
    super.key,
    required this.workshop,
    required this.rules,
  });

  final WorkshopProfile workshop;
  final List<LoyaltyRule> rules;

  @override
  State<WorkshopPosterScreen> createState() => _WorkshopPosterScreenState();
}

class _WorkshopPosterScreenState extends State<WorkshopPosterScreen> {
  final _boundary = GlobalKey();
  bool _sharing = false;

  Future<void> _share() async {
    setState(() => _sharing = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final render = _boundary.currentContext!.findRenderObject()!
          as RenderRepaintBoundary;
      // About 1240×1754 px: A5 at 150 dpi, enough for a print shop.
      final image = await render.toImage(
        pixelRatio: 1240 / render.size.width,
      );
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      await SharePlus.instance.share(ShareParams(
        files: [
          XFile.fromData(
            bytes!.buffer.asUint8List(),
            mimeType: 'image/png',
            name: 'addad-poster.png',
          ),
        ],
        fileNameOverrides: const ['addad-poster.png'],
        text: 'ملصق «عدّاد» لـ ${widget.workshop.shopName}. اطبعه بمقاس A5.',
      ));
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(content: Text('تعذّر تجهيز الملصق على هذا الجهاز.')),
      );
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('ملصق الورشة')),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 360),
                child: RepaintBoundary(
                  key: _boundary,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: WorkshopPoster(
                      workshop: widget.workshop,
                      rules: widget.rules,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'علّقه عند الاستقبال بمقاس A5. الرمز يفتح صفحة التطبيق، '
              'ويُربط الزبون بورشتك حين تمسح رمز سيارته في أول تغييرة.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                height: 1.6,
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
              ),
              onPressed: _sharing ? null : _share,
              icon: const Icon(Icons.print_outlined),
              label: const Text('مشاركة للطباعة'),
            ),
          ],
        ),
      ),
    );
  }
}
