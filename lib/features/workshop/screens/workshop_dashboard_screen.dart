import 'package:flutter/material.dart';

import '../../../models/user_settings.dart';
import '../../../services/reminder_calculator.dart';
import '../../../theme/addad_theme.dart';
import '../../../widgets/addad_brand.dart';
import '../models/workshop_models.dart';
import '../services/due_estimator.dart';
import '../services/loyalty_engine.dart';

class WorkshopDashboardScreen extends StatelessWidget {
  const WorkshopDashboardScreen({
    super.key,
    required this.workshop,
    required this.staffAccount,
    required this.rules,
    required this.records,
    required this.onOpenQrScanner,
    required this.onOpenCustomers,
    required this.onOpenLoyalty,
    this.onOpenDueCustomers,
    this.onOpenProfile,
  });

  final WorkshopProfile workshop;
  final UserAccount staffAccount;
  final List<LoyaltyRule> rules;
  final List<WorkshopServiceRecord> records;
  final VoidCallback onOpenQrScanner;
  final VoidCallback onOpenCustomers;
  final VoidCallback onOpenLoyalty;

  /// Opens «الزبائن» on the «مستحقون هذا الأسبوع» tab.
  final VoidCallback? onOpenDueCustomers;
  final VoidCallback? onOpenProfile;

  static bool _isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  static String _time(DateTime d) {
    final now = DateTime.now();
    final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
    final clock =
        '$h:${d.minute.toString().padLeft(2, '0')} ${d.hour < 12 ? 'ص' : 'م'}';
    if (_isSameDay(d, now)) return 'اليوم، $clock';
    if (_isSameDay(d, now.subtract(const Duration(days: 1)))) {
      return 'أمس، $clock';
    }
    return ReminderCalculator.formatArabicDate(d);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final now = DateTime.now();
    final today = records.where((r) => _isSameDay(r.servicedAt, now)).length;
    final rewards = records.where((r) => r.hasAppliedReward).length;
    final due = DueEstimator.dueThisWeek(
      summaries: LoyaltyEngine.buildCustomerSummaries(
        records: records,
        rules: rules,
        scope: workshop.loyaltyTrackingScope,
        anyService: workshop.loyaltyAnyService,
        expiryMonths: workshop.loyaltyExpiryMonths,
      ),
      records: records,
    ).length;
    final recent = records.take(6).toList();
    final place = [
      if (workshop.city.trim().isNotEmpty) workshop.city.trim(),
      if (workshop.address.trim().isNotEmpty) workshop.address.trim(),
      'المسجّل: ${staffAccount.profile.displayName}',
    ].join(' · ');

    Widget stat(
      String value,
      String label, {
      required Color bg,
      required Color fg,
      bool outlined = false,
      VoidCallback? onTap,
    }) =>
        Expanded(
          child: Material(
            color: bg,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: outlined
                  ? BorderSide(color: theme.colorScheme.outlineVariant)
                  : BorderSide.none,
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      value,
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w700,
                        color: fg,
                      ),
                    ),
                    Text(
                      label,
                      maxLines: 2,
                      style: TextStyle(
                        fontSize: 12,
                        color:
                            outlined ? theme.colorScheme.onSurfaceVariant : fg,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );

    return Scaffold(
      body: ListView(
        padding: EdgeInsets.zero,
        children: [
          Container(
            color: AddadColors.petrol,
            padding: EdgeInsets.fromLTRB(
              16,
              MediaQuery.paddingOf(context).top + 12,
              16,
              20,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const AddadLogo(
                      size: 28,
                      arcColor: AddadColors.surface,
                      dropColor: AddadColors.gold,
                    ),
                    const SizedBox(width: 8),
                    const Text.rich(
                      TextSpan(children: [
                        TextSpan(
                          text: 'عدّاد ',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                        TextSpan(
                          text: 'للورش',
                          style: TextStyle(
                            fontWeight: FontWeight.w300,
                            color: Color(0xFF9FB8B6),
                          ),
                        ),
                      ]),
                      style:
                          TextStyle(color: AddadColors.surface, fontSize: 18),
                    ),
                    const Spacer(),
                    if (onOpenProfile != null)
                      Tooltip(
                        message: 'ملف الورشة',
                        child: Material(
                          color: const Color(0x1AF3F6F5),
                          borderRadius: BorderRadius.circular(14),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: onOpenProfile,
                            child: const SizedBox.square(
                              dimension: 44,
                              child: Icon(
                                Icons.storefront_outlined,
                                color: AddadColors.surface,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Container(
                      width: 52,
                      height: 52,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: AddadColors.gold,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Text(
                        workshop.shopInitial,
                        style: const TextStyle(
                          color: AddadColors.petrol,
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            workshop.shopName,
                            style: const TextStyle(
                              color: AddadColors.surface,
                              fontSize: 17,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            place,
                            style: const TextStyle(
                              color: Color(0xFF9FB8B6),
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                FilledButton.icon(
                  onPressed: onOpenQrScanner,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(56),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  icon: const Icon(Icons.qr_code_scanner, size: 24),
                  label: const Text('مسح كود السيارة وتسجيل تغييرة'),
                ),
              ],
            ),
          ),
          if (!workshop.isCertified) const _PendingActivationBanner(),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(
                  label: 'إحصائيات الورشة',
                  container: true,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      stat(
                        '$today',
                        'تغييرات اليوم',
                        bg: theme.brightness == Brightness.light
                            ? Colors.white
                            : theme.colorScheme.surfaceContainerHigh,
                        fg: theme.colorScheme.primary,
                        outlined: true,
                      ),
                      const SizedBox(width: 8),
                      stat(
                        '$due',
                        'مستحقون هذا الأسبوع',
                        bg: AddadColors.statusSoonBg,
                        fg: AddadColors.statusSoonText,
                        onTap: onOpenDueCustomers ?? onOpenCustomers,
                      ),
                      const SizedBox(width: 8),
                      stat(
                        '$rewards',
                        'مكافآت ولاء',
                        bg: AddadColors.goldBg,
                        fg: const Color(0xFF5E3E06),
                        onTap: onOpenLoyalty,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'أحدث العمليات',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (records.isNotEmpty)
                      TextButton(
                        onPressed: onOpenCustomers,
                        child: const Text('عرض السجل'),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                if (recent.isEmpty)
                  _EmptyRecent(onScan: onOpenQrScanner)
                else
                  for (final r in recent) ...[
                    _RecentRecordCard(record: r, time: _time(r.servicedAt)),
                    const SizedBox(height: 10),
                  ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RecentRecordCard extends StatelessWidget {
  const _RecentRecordCard({required this.record, required this.time});

  final WorkshopServiceRecord record;
  final String time;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final oil = ReminderCalculator.formatOilSummary(
      record.oilBrand,
      record.oilType,
    );
    final filters = [
      if (record.oilFilterChanged) 'فلتر الزيت',
      if (record.airFilterChanged) 'فلتر الهواء',
    ].join(' + ');
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.brightness == Brightness.light
            ? Colors.white
            : theme.colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      record.carSummary,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      [
                        'العداد ${ReminderCalculator.formatNumber(record.odometerKm)} كم',
                        if (oil.isNotEmpty) oil,
                      ].join(' · '),
                      style: TextStyle(fontSize: 12, color: muted),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                decoration: BoxDecoration(
                  color: const Color(0xFFE3EAE8),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  'الزيارة ${record.visitNumber}',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AddadColors.ink,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Divider(height: 1, color: theme.colorScheme.outlineVariant),
          const SizedBox(height: 10),
          Row(
            children: [
              if (record.hasAppliedReward)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                  decoration: BoxDecoration(
                    color: AddadColors.goldBg,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    'مكافأة: ${record.appliedRewardLabel}',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: Color(0xFF7A5108),
                    ),
                  ),
                )
              else
                Expanded(
                  child: Text(
                    filters.isEmpty ? 'تغيير زيت' : filters,
                    style: TextStyle(fontSize: 12, color: muted),
                  ),
                ),
              if (record.hasAppliedReward) const Spacer(),
              Text(time, style: TextStyle(fontSize: 12, color: muted)),
            ],
          ),
        ],
      ),
    );
  }
}

class _EmptyRecent extends StatelessWidget {
  const _EmptyRecent({required this.onScan});

  final VoidCallback onScan;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Column(
        children: [
          Icon(Icons.qr_code_2, size: 44, color: theme.colorScheme.primary),
          const SizedBox(height: 10),
          Text(
            'لا توجد تغييرات مسجلة بعد. امسح كود سيارة أول زبون '
            'عند تغيير زيتها لتبدأ بطاقة الولاء.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              height: 1.6,
            ),
          ),
        ],
      ),
    );
  }
}

/// A new workshop waits for the admin: say so before it tries to record.
class _PendingActivationBanner extends StatelessWidget {
  const _PendingActivationBanner();

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AddadColors.statusSoonBg,
        borderRadius: BorderRadius.circular(16),
        border:
            Border.all(color: AddadColors.statusSoon.withValues(alpha: 0.4)),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.hourglass_top_rounded, color: AddadColors.statusSoonText),
          SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'حسابك بانتظار التفعيل',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: AddadColors.statusSoonText,
                  ),
                ),
                SizedBox(height: 4),
                Text(
                  'تراجع إدارة عدّاد بيانات ورشتك وتفعّل الحساب، وغالباً نتواصل معك على رقم الجوال المسجّل. '
                  'حتى ذلك الحين يمكنك تجهيز بطاقة الولاء وملف الورشة، لكن تسجيل تغييرات الزيت يبدأ بعد التفعيل.',
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.6,
                    color: AddadColors.statusSoonText,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
