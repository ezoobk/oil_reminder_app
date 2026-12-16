import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../models/oil_reminder_config.dart';
import '../services/reminder_calculator.dart';

class CarQrCodeIconButton extends StatelessWidget {
  const CarQrCodeIconButton({
    super.key,
    required this.car,
    required this.username,
    this.iconSize = 22,
  });

  final OilReminderConfig car;
  final String username;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: 'عرض رمز QR للسيارة',
      iconSize: iconSize,
      icon: const Icon(Icons.qr_code_2),
      onPressed: () => showCarQrCodeDialog(
        context,
        car: car,
        username: username,
      ),
    );
  }
}

Future<void> showCarQrCodeDialog(
  BuildContext context, {
  required OilReminderConfig car,
  required String username,
}) {
  final payload = ReminderCalculator.buildCarQrPayload(
    car,
    username: username,
  );
  final codeId = ReminderCalculator.buildCarQrCodeIdentifier(
    car,
    username: username,
  );

  return showDialog<void>(
    context: context,
    builder: (dialogContext) {
      return AlertDialog(
        title: Text(
          'رمز QR - ${car.carName}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        content: SizedBox(
          width: 280,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Colors.black12),
                ),
                child: QrImageView(
                  data: payload,
                  version: QrVersions.auto,
                  size: 220,
                  backgroundColor: Colors.white,
                  errorCorrectionLevel: QrErrorCorrectLevel.M,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                codeId,
                textDirection: TextDirection.ltr,
                style: Theme.of(dialogContext).textTheme.labelLarge?.copyWith(
                      fontFamily: 'monospace',
                      fontWeight: FontWeight.bold,
                      letterSpacing: 1.0,
                    ),
              ),
              const SizedBox(height: 8),
              Text(
                'المستخدم: @$username',
                style: Theme.of(dialogContext).textTheme.bodySmall,
              ),
              Text(
                'معرّف السيارة: ${car.id}',
                textDirection: TextDirection.ltr,
                style: Theme.of(dialogContext).textTheme.bodySmall?.copyWith(
                      color: Theme.of(dialogContext)
                          .colorScheme
                          .onSurfaceVariant,
                    ),
              ),
              if (car.plateNumber.trim().isNotEmpty)
                Text(
                  'اللوحة: ${car.plateNumber}',
                  style: Theme.of(dialogContext).textTheme.bodySmall,
                ),
              if (car.vin.trim().isNotEmpty)
                Text(
                  'الشاصي: ${car.vin}',
                  style: Theme.of(dialogContext).textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton.icon(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: payload));
              if (!dialogContext.mounted) return;
              Navigator.of(dialogContext).pop();
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('تم نسخ بيانات رمز QR بنجاح'),
                  behavior: SnackBarBehavior.floating,
                ),
              );
            },
            icon: const Icon(Icons.copy_outlined, size: 18),
            label: const Text('نسخ البيانات'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('إغلاق'),
          ),
        ],
      );
    },
  );
}
