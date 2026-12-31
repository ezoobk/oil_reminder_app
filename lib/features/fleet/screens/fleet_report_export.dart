import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../../../models/oil_reminder_config.dart';
import '../models/fleet_expense.dart';
import '../services/fleet_expense_service.dart';
import '../services/fleet_report.dart';

/// «تصدير تقرير الشهر»: pick a month, then share or save the CSV file
/// (on a computer the browser downloads it).
Future<void> exportFleetMonthReport(
  BuildContext context, {
  required String companyName,
  required List<OilReminderConfig> cars,
  required FleetExpenseService expenses,
  DateTime? now,
}) async {
  final today = now ?? DateTime.now();
  final options = [
    for (var i = 0; i < 12; i++) DateTime(today.year, today.month - i),
  ];
  final picked = await showModalBottomSheet<DateTime>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: ListView(
        shrinkWrap: true,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text('تقرير أي شهر؟',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
          ),
          for (final m in options)
            () {
              final r = FleetMonthReport(
                companyName: companyName,
                year: m.year,
                month: m.month,
                cars: cars,
                expenses: expenses.items,
              );
              final n = r.lines.length;
              return ListTile(
                leading: const Icon(Icons.calendar_month_outlined),
                title: Text(r.monthLabel),
                subtitle: Text(
                    n == 0 ? 'لا عمليات' : '$n عملية · ${formatLyd(r.total)}'),
                onTap: () => Navigator.pop(ctx, m),
              );
            }(),
        ],
      ),
    ),
  );
  if (picked == null || !context.mounted) return;
  final report = FleetMonthReport(
    companyName: companyName,
    year: picked.year,
    month: picked.month,
    cars: cars,
    expenses: expenses.items,
  );
  final box = context.findRenderObject() as RenderBox?;
  try {
    await SharePlus.instance.share(ShareParams(
      files: [
        XFile.fromData(
          report.toBytes(now: today),
          name: report.fileName,
          mimeType: 'text/csv',
        ),
      ],
      fileNameOverrides: [report.fileName],
      subject: 'تقرير $companyName · ${report.monthLabel}',
      sharePositionOrigin:
          box == null ? null : box.localToGlobal(Offset.zero) & box.size,
    ));
  } catch (e) {
    debugPrint('exportFleetMonthReport: $e');
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('تعذّر تصدير التقرير، حاول مرة أخرى'),
        behavior: SnackBarBehavior.floating,
      ));
    }
  }
}
