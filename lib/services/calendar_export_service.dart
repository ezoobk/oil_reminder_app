import 'dart:ui';
import 'package:share_plus/share_plus.dart';
import '../models/oil_reminder_config.dart';
import 'calendar_file_stub.dart'
    if (dart.library.io) 'calendar_file_io.dart';
import 'reminder_calculator.dart';

class CalendarExportService {
  Future<void> exportAndShareCalendarAlarm(
    OilReminderConfig config, {
    Rect? sharePositionOrigin,
  }) async {
    final status = ReminderCalculator.evaluate(config);
    final icsContent = ReminderCalculator.buildIcsContent(config, status);
    final xFile = await createCalendarXFile(
      icsContent,
      'oil_change_reminder.ics',
    );

    await SharePlus.instance.share(
      ShareParams(
        files: [xFile],
        subject: 'منبه تغيير زيت ${config.carName}',
        text:
            'ملف تذكير التقويم لموعد تغيير زيت ${config.carName} بتاريخ ${ReminderCalculator.formatArabicDate(status.nextDueDate)}',
        sharePositionOrigin: sharePositionOrigin,
      ),
    );
  }
}
