import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../models/oil_reminder_config.dart';
import '../services/car_qr_service.dart';
import '../services/reminder_calculator.dart';
import '../theme/addad_theme.dart';
import 'addad_brand.dart';

/// «رمز سيارتك»: the car's opaque code as a QR and as text to read out.
/// The code means nothing by itself: only an active workshop can turn it
/// into the car's name and plate, through the server. No username, car id
/// or VIN is shown or encoded.
///
/// Local demo accounts (no server) keep the old payload, so the local
/// workshop demo still works; such accounts never leave the device.
Future<void> showCarQrCodeDialog(
  BuildContext context, {
  required OilReminderConfig car,
  required String username,
  ValueChanged<OilReminderConfig>? onCarUpdated,
  CarQrService service = const CarQrService(),
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => _CarQrDialog(
      car: car,
      username: username,
      onCarUpdated: onCarUpdated,
      service: service,
    ),
  );
}

class _CarQrDialog extends StatefulWidget {
  const _CarQrDialog({
    required this.car,
    required this.username,
    required this.onCarUpdated,
    required this.service,
  });

  final OilReminderConfig car;
  final String username;
  final ValueChanged<OilReminderConfig>? onCarUpdated;
  final CarQrService service;

  @override
  State<_CarQrDialog> createState() => _CarQrDialogState();
}

class _CarQrDialogState extends State<_CarQrDialog> {
  late OilReminderConfig _car = widget.car;
  bool _rotating = false;

  bool get _onServer => widget.service.isAvailable;
  String? get _token => _car.qrToken;

  void _snack(String text) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(text), behavior: SnackBarBehavior.floating),
    );
  }

  Future<void> _rotate() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تجديد الرمز؟'),
        content: const Text(
          'يتوقف الرمز الحالي عن العمل فوراً، حتى لو صوّره أحد. استعمل هذا إن انتشرت صورة الرمز.',
          style: TextStyle(height: 1.6),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('تجديد'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _rotating = true);
    try {
      final token = await widget.service.rotate(_car.id);
      if (!mounted) return;
      setState(() => _car = _car.copyWith(qrToken: token));
      widget.onCarUpdated?.call(_car);
      _snack('صار لسيارتك رمز جديد، والقديم لم يعد يعمل.');
    } catch (_) {
      if (mounted) _snack('تعذّر تجديد الرمز. تأكد من الاتصال وحاول مجدداً.');
    } finally {
      if (mounted) setState(() => _rotating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final token = _token;
    final String? qrData = token ??
        (_onServer
            ? null
            : ReminderCalculator.buildCarQrPayload(
                _car,
                username: widget.username,
              ));
    final plate = _car.plateNumber.trim();

    return Dialog(
      backgroundColor: AddadColors.petrol,
      insetPadding: const EdgeInsets.all(16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'رمز سيارتك',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: AddadColors.surface,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'إغلاق',
                  onPressed: () => Navigator.of(context).pop(),
                  style: IconButton.styleFrom(
                    backgroundColor: AddadColors.surface.withValues(alpha: 0.1),
                    foregroundColor: AddadColors.surface,
                  ),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(28),
              ),
              child: Column(
                children: [
                  Text(
                    _car.carName,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: AddadColors.petrol,
                    ),
                  ),
                  if (plate.isNotEmpty)
                    Text(
                      'اللوحة \u2066$plate\u2069',
                      style: const TextStyle(
                        fontSize: 13,
                        color: AddadColors.inkMuted,
                      ),
                    ),
                  const SizedBox(height: 14),
                  if (qrData == null)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 40),
                      child: Text(
                        'يظهر الرمز بعد أن تُحفظ السيارة على الخادم. افتح التطبيق وأنت متصل ثم حاول مجدداً.',
                        textAlign: TextAlign.center,
                        style:
                            TextStyle(color: AddadColors.inkMuted, height: 1.6),
                      ),
                    )
                  else
                    Stack(
                      alignment: Alignment.center,
                      children: [
                        QrImageView(
                          data: qrData,
                          version: QrVersions.auto,
                          size: 236,
                          backgroundColor: Colors.white,
                          // High correction leaves room for the logo.
                          errorCorrectionLevel: QrErrorCorrectLevel.H,
                          eyeStyle: const QrEyeStyle(
                            eyeShape: QrEyeShape.square,
                            color: AddadColors.ink,
                          ),
                          dataModuleStyle: const QrDataModuleStyle(
                            dataModuleShape: QrDataModuleShape.square,
                            color: AddadColors.ink,
                          ),
                        ),
                        if (token != null)
                          Container(
                            width: 48,
                            height: 48,
                            decoration: BoxDecoration(
                              color: AddadColors.petrol,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: Colors.white, width: 5),
                            ),
                            alignment: Alignment.center,
                            child: const AddadLogo(
                              size: 26,
                              arcColor: AddadColors.surface,
                              dropColor: AddadColors.gold,
                              showGoldZone: false,
                            ),
                          ),
                      ],
                    ),
                  if (token != null) ...[
                    const SizedBox(height: 12),
                    const Text(
                      'أو أعطِ الورشة هذا الرمز',
                      style:
                          TextStyle(fontSize: 12, color: AddadColors.inkMuted),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      token,
                      textDirection: TextDirection.ltr,
                      style: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 2,
                        color: AddadColors.petrol,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'أظهر هذا الرمز للورشة عند تغيير الزيت، فيُسجَّل التغيير في سجلك وتُحتسب زيارتك في بطاقة الولاء تلقائياً. لا يكشف الرمز بياناتك، والورشة المسجّلة وحدها تقرؤه.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                color: Color(0xFFC9D8D6),
                height: 1.7,
              ),
            ),
            if (token != null) ...[
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(text: token));
                        if (mounted) _snack('نُسخ الرمز');
                      },
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AddadColors.surface,
                        side: BorderSide(
                          color: AddadColors.surface.withValues(alpha: 0.28),
                        ),
                        minimumSize: const Size.fromHeight(52),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      icon: const Icon(Icons.copy_outlined, size: 20),
                      label: const Text('نسخ الرمز'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () => SharePlus.instance.share(
                        ShareParams(
                          text: 'رمز سيارتي في عدّاد: $token',
                        ),
                      ),
                      style: FilledButton.styleFrom(
                        backgroundColor: AddadColors.gold,
                        foregroundColor: AddadColors.petrol,
                        minimumSize: const Size.fromHeight(52),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      icon: const Icon(Icons.ios_share, size: 20),
                      label: const Text('مشاركة'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              TextButton.icon(
                onPressed: _rotating ? null : _rotate,
                style: TextButton.styleFrom(
                  foregroundColor: const Color(0xFFC9D8D6),
                ),
                icon: _rotating
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.autorenew, size: 18),
                label: const Text('تجديد الرمز'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
