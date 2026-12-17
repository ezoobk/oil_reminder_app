import 'package:flutter/material.dart';

import '../features/workshop/services/customer_workshop.dart';
import '../theme/addad_theme.dart';

/// The customer's answer to «تغيير ورشتك؟».
class ChangeWorkshopDecision {
  const ChangeWorkshopDecision({required this.approve, this.reason = ''});

  final bool approve;
  final String reason;
}

const _reasons = [
  'انتقلت إلى منطقة أخرى',
  'السعر',
  'جودة الخدمة',
  'وقت الانتظار',
  'سبب آخر',
];

/// Asks the customer whether [newWorkshopName] may become the car's
/// workshop, showing the loyalty progress they would lose at the current
/// one. Nothing changes until they choose. Returns null when dismissed.
Future<ChangeWorkshopDecision?> showChangeWorkshopSheet(
  BuildContext context, {
  required String newWorkshopName,
  CustomerWorkshopView? current,
}) {
  return showModalBottomSheet<ChangeWorkshopDecision>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => _ChangeWorkshopSheet(
      newWorkshopName: newWorkshopName,
      current: current,
    ),
  );
}

class _ChangeWorkshopSheet extends StatefulWidget {
  const _ChangeWorkshopSheet({required this.newWorkshopName, this.current});

  final String newWorkshopName;
  final CustomerWorkshopView? current;

  @override
  State<_ChangeWorkshopSheet> createState() => _ChangeWorkshopSheetState();
}

class _ChangeWorkshopSheetState extends State<_ChangeWorkshopSheet> {
  String? _reason;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final current = widget.current;
    final currentName = current?.link?.workshopName;
    final progress = current?.rules == null || current?.link == null
        ? null
        : LoyaltyCardProgress.build(
            rules: current!.rules!,
            completedVisits: current.visitCount,
          );
    const lateInk = Color(0xFF7A1A14);

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'تغيير ورشتك؟',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: theme.colorScheme.primary,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'مسحت «${widget.newWorkshopName}» رمز سيارتك وطلبت ربطها بها. '
              'لن يُحفظ أي تغيير قبل أن تؤكد.',
              style: theme.textTheme.bodyMedium?.copyWith(height: 1.7),
            ),
            if (currentName != null) ...[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AddadColors.statusLateBg,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: DefaultTextStyle.merge(
                  style: const TextStyle(color: lateInk),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'ستفقد تقدمك في $currentName',
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (progress != null) ...[
                        const SizedBox(height: 10),
                        Semantics(
                          label:
                              '${progress.filled} من ${progress.slots} زيارات',
                          excludeSemantics: true,
                          child: Row(
                            children: [
                              for (var i = 0;
                                  i < progress.slots.clamp(0, 8);
                                  i++)
                                Container(
                                  width: 18,
                                  height: 18,
                                  margin:
                                      const EdgeInsetsDirectional.only(end: 8),
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: i < progress.filled
                                        ? const Color(0xFF9C1F18)
                                        : null,
                                    border: i < progress.filled
                                        ? null
                                        : Border.all(
                                            color: const Color(0x599C1F18),
                                            width: 2,
                                          ),
                                  ),
                                ),
                              Text(
                                '${progress.filled} من ${progress.slots} زيارات',
                                style: const TextStyle(fontSize: 13),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'كنت على بعد ${arabicVisitCount(progress.remaining)} '
                          'من ${progress.rule.rewardSummary}. سجلّ صيانتك يبقى محفوظاً لديك.',
                          style: const TextStyle(fontSize: 13, height: 1.6),
                        ),
                      ] else ...[
                        const SizedBox(height: 6),
                        const Text(
                          'سجلّ صيانتك يبقى محفوظاً لديك.',
                          style: TextStyle(fontSize: 13),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: 14),
            Text(
              'لماذا تريد التغيير؟',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 8),
            RadioGroup<String>(
              groupValue: _reason,
              onChanged: (v) => setState(() => _reason = v),
              child: Column(
                children: [
                  for (final r in _reasons)
                    RadioListTile<String>(
                      value: r,
                      title: Text(r),
                      controlAffinity: ListTileControlAffinity.leading,
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: theme.colorScheme.primary,
                foregroundColor: theme.colorScheme.onPrimary,
                minimumSize: const Size.fromHeight(54),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              onPressed: () => Navigator.of(context).pop(
                const ChangeWorkshopDecision(approve: false),
              ),
              child: Text(
                currentName == null ? 'رفض الطلب' : 'إبقاء ورشتي',
                style:
                    const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              ),
            ),
            const SizedBox(height: 8),
            TextButton(
              style: TextButton.styleFrom(
                foregroundColor: const Color(0xFF9C1F18),
                minimumSize: const Size.fromHeight(48),
              ),
              onPressed: () => Navigator.of(context).pop(
                ChangeWorkshopDecision(approve: true, reason: _reason ?? ''),
              ),
              child: Text(
                currentName == null
                    ? 'الموافقة وربط السيارة بها'
                    : 'متابعة التغيير وفقدان التقدم',
                style:
                    const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
