import 'package:flutter/material.dart';
import '../../../models/user_settings.dart';
import '../../../services/reminder_calculator.dart';
import '../models/workshop_models.dart';
import '../widgets/workshop_logo_avatar.dart';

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
  });

  final WorkshopProfile workshop;
  final UserAccount staffAccount;
  final List<LoyaltyRule> rules;
  final List<WorkshopServiceRecord> records;
  final VoidCallback onOpenQrScanner;
  final VoidCallback onOpenCustomers;
  final VoidCallback onOpenLoyalty;

  bool _isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final now = DateTime.now();
    final todayRecords =
        records.where((r) => _isSameDay(r.servicedAt, now)).toList();
    final rewardsGivenCount =
        records.where((r) => r.hasAppliedReward).length;
    final activeRulesCount = rules.where((r) => r.isActive).length;
    final recentRecords = records.take(6).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('لوحة الورشة'),
        actions: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Chip(
              avatar: Icon(
                staffAccount.isWorkshopOwner
                    ? Icons.verified_user_outlined
                    : Icons.badge_outlined,
                size: 16,
              ),
              label: Text(
                staffAccount.staffRole?.arabicLabel ?? 'موظف',
                style: Theme.of(context).textTheme.labelSmall,
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
          children: [
            Card(
              elevation: 0,
              color: colorScheme.surfaceContainerLow,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: BorderSide(color: colorScheme.outlineVariant),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    WorkshopLogoAvatar(workshop: workshop, radius: 30),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            workshop.shopName,
                            style: Theme.of(context)
                                .textTheme
                                .titleMedium
                                ?.copyWith(fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'المستخدم الحالي: ${staffAccount.profile.displayName} (@${staffAccount.username})',
                            style: Theme.of(context)
                                .textTheme
                                .bodySmall
                                ?.copyWith(color: colorScheme.onSurfaceVariant),
                          ),
                          if (workshop.city.isNotEmpty ||
                              workshop.workingHours.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              [
                                if (workshop.city.isNotEmpty) workshop.city,
                                if (workshop.workingHours.isNotEmpty)
                                  workshop.workingHours,
                              ].join(' • '),
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(color: colorScheme.primary),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: onOpenQrScanner,
              icon: const Icon(Icons.qr_code_scanner, size: 24),
              label: const Text('مسح كود السيارة وتسجيل تغييرة زيت'),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(56),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: _StatCard(
                    icon: Icons.today_outlined,
                    label: 'تغييرات اليوم',
                    value: '${todayRecords.length}',
                    color: colorScheme.primary,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _StatCard(
                    icon: Icons.history_outlined,
                    label: 'إجمالي الخدمات',
                    value: '${records.length}',
                    color: colorScheme.secondary,
                    onTap: onOpenCustomers,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _StatCard(
                    icon: Icons.card_giftcard_outlined,
                    label: 'مكافآت الولاء',
                    value: '$rewardsGivenCount',
                    subtitle: '$activeRulesCount قاعدة نشطة',
                    color: Colors.amber.shade800,
                    onTap: onOpenLoyalty,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Icon(Icons.receipt_long_outlined,
                    size: 20, color: colorScheme.primary),
                const SizedBox(width: 8),
                Text(
                  'آخر عمليات تغيير الزيت',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (recentRecords.isEmpty)
              Card(
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: BorderSide(color: colorScheme.outlineVariant),
                ),
                child: const Padding(
                  padding: EdgeInsets.all(24),
                  child: Column(
                    children: [
                      Icon(Icons.qr_code_2, size: 48),
                      SizedBox(height: 10),
                      Text(
                        'لا توجد خدمات مسجلة بعد.\nاضغط على "مسح كود السيارة" لتسجيل أول تغييرة زيت لزبون.',
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              )
            else
              ...recentRecords.map((record) {
                final oilSummary = ReminderCalculator.formatOilSummary(
                  record.oilBrand,
                  record.oilType,
                );
                return Card(
                  elevation: 0,
                  margin: const EdgeInsets.only(bottom: 10),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: BorderSide(color: colorScheme.outlineVariant),
                  ),
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: record.hasAppliedReward
                          ? Colors.amber.withValues(alpha: 0.2)
                          : colorScheme.primaryContainer,
                      foregroundColor: record.hasAppliedReward
                          ? Colors.amber.shade900
                          : colorScheme.onPrimaryContainer,
                      child: Text('#${record.visitNumber}'),
                    ),
                    title: Text(
                      record.carSummary,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${ReminderCalculator.formatArabicDate(record.servicedAt)} • ${ReminderCalculator.formatNumber(record.odometerKm)} كم',
                        ),
                        if (oilSummary.isNotEmpty) Text('الزيت: $oilSummary'),
                        if (record.recordedByName.isNotEmpty)
                          Text(
                            'بواسطة: ${record.recordedByName}',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        if (record.hasAppliedReward)
                          Container(
                            margin: const EdgeInsets.only(top: 4),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.amber.withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              'مكافأة ولاء: ${record.appliedRewardLabel}',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: Colors.amber.shade900,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
    this.subtitle,
    this.onTap,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color color;
  final String? subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: colorScheme.outlineVariant),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
          child: Column(
            children: [
              Icon(icon, color: color, size: 22),
              const SizedBox(height: 6),
              Text(
                value,
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: color,
                    ),
              ),
              const SizedBox(height: 2),
              Text(
                label,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.labelSmall,
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 2),
                Text(
                  subtitle!,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                        fontSize: 10,
                      ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
