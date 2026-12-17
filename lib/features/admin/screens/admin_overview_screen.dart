import 'package:flutter/material.dart';
import '../../../theme/addad_theme.dart';
import '../../../services/reminder_calculator.dart';
import '../models/admin_models.dart';
import '../repositories/admin_repository.dart';

class AdminOverviewScreen extends StatefulWidget {
  const AdminOverviewScreen({
    super.key,
    required this.repository,
    required this.actor,
    this.onOpenSection,
  });

  final AdminRepository repository;
  final AdminAccount actor;

  /// Opens another section of the panel (by its id, e.g. `workshops`).
  final ValueChanged<String>? onOpenSection;

  @override
  State<AdminOverviewScreen> createState() => _AdminOverviewScreenState();
}

class _AdminOverviewScreenState extends State<AdminOverviewScreen> {
  AdminOverviewStats? _stats;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final stats = await widget.repository.loadOverviewStats();
    if (!mounted) return;
    setState(() {
      _stats = stats;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    if (_loading || _stats == null) {
      return const Center(child: CircularProgressIndicator());
    }

    final s = _stats!;
    final kpis = [
      _KpiData(
        title: 'أصحاب السيارات',
        value: '${s.totalCustomers}',
        subtitle: 'إجمالي السيارات: ${s.totalCars}',
        icon: Icons.people_outline,
        color: colorScheme.primary,
      ),
      _KpiData(
        title: 'الورش والمراكز',
        value: '${s.totalWorkshops}',
        subtitle:
            'معتمدة: ${s.certifiedWorkshops} | طاقم: ${s.totalWorkshopStaff}',
        icon: Icons.store_mall_directory_outlined,
        color: Colors.teal,
      ),
      _KpiData(
        title: 'الاشتراكات النشطة',
        value: '${s.activeSubscriptions}',
        subtitle: 'تنتهي قريباً: ${s.expiringSubscriptions}',
        icon: Icons.card_membership_outlined,
        color: Colors.indigo,
      ),
      _KpiData(
        title: 'عمليات تغيير الزيت',
        value: '${s.totalServiceRecords}',
        subtitle: 'مكافآت ولاء مطبقة: ${s.totalRewardsApplied}',
        icon: Icons.build_circle_outlined,
        color: Colors.orange.shade700,
      ),
      _KpiData(
        title: 'الأخبار المنشورة',
        value: '${s.publishedNewsCount}',
        subtitle: 'إجمالي الأخبار: ${s.totalNewsCount}',
        icon: Icons.campaign_outlined,
        color: Colors.deepPurple,
      ),
      _KpiData(
        title: 'تقييمات الورش',
        value: s.averageRating == 0 ? '—' : s.averageRating.toStringAsFixed(1),
        subtitle: 'عدد الآراء: ${s.totalReviews}',
        icon: Icons.star_outline,
        color: Colors.amber.shade800,
      ),
    ];

    return RefreshIndicator(
      onRefresh: _load,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 8,
              children: [
                Text(
                  'النظرة العامة',
                  style: TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w700,
                    color: colorScheme.primary,
                  ),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: AddadColors.goldBg,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: const Text(
                        'مرحلة التجربة الميدانية',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF7A5108),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      tooltip: 'تحديث البيانات',
                      onPressed: _load,
                      icon: const Icon(Icons.refresh),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 16),
            _ActionCards(
              pendingWorkshops:
                  (s.pilotMetrics?['workshops_pending'] as num?)?.toInt() ??
                      (s.totalWorkshops - s.certifiedWorkshops),
              expiringSubscriptions: s.expiringSubscriptions,
              onOpenSection: widget.onOpenSection,
            ),
            const SizedBox(height: 16),
            LayoutBuilder(
              builder: (context, constraints) {
                final columns = constraints.maxWidth >= 1000
                    ? 3
                    : constraints.maxWidth >= 620
                        ? 2
                        : 1;
                final spacing = 14.0;
                final itemWidth =
                    (constraints.maxWidth - spacing * (columns - 1)) / columns;
                return Wrap(
                  spacing: spacing,
                  runSpacing: spacing,
                  children: kpis
                      .map((kpi) => SizedBox(
                            width: itemWidth,
                            child: _KpiCard(data: kpi),
                          ))
                      .toList(),
                );
              },
            ),
            if (s.pilotMetrics != null) ...[
              const SizedBox(height: 20),
              _PilotGatesCard(metrics: s.pilotMetrics!),
            ],
            const SizedBox(height: 20),
            LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth >= 900;
                final cityCard = _CityDistributionCard(
                  distribution: s.cityWorkshopDistribution,
                  total: s.totalWorkshops,
                );
                final auditCard = _RecentAuditCard(
                  logs: s.recentAuditLogs,
                  canViewFullAudit:
                      widget.actor.hasPermission(AdminPermission.viewAuditLog),
                );
                if (wide) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: cityCard),
                      const SizedBox(width: 16),
                      Expanded(child: auditCard),
                    ],
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    cityCard,
                    const SizedBox(height: 16),
                    auditCard,
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _KpiData {
  const _KpiData({
    required this.title,
    required this.value,
    required this.subtitle,
    required this.icon,
    required this.color,
  });

  final String title;
  final String value;
  final String subtitle;
  final IconData icon;
  final Color color;
}

class _KpiCard extends StatelessWidget {
  const _KpiCard({required this.data});

  final _KpiData data;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  data.title,
                  style: TextStyle(
                    fontSize: 13,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  data.value,
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w700,
                    color: theme.colorScheme.primary,
                  ),
                ),
                Text(
                  data.subtitle,
                  style: TextStyle(
                    fontSize: 12,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: const Color(0xFFE0EBEA),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(data.icon, color: AddadColors.petrol, size: 22),
          ),
        ],
      ),
    );
  }
}

/// «بانتظار إجراءك»: what the admin should act on now.
class _ActionCards extends StatelessWidget {
  const _ActionCards({
    required this.pendingWorkshops,
    required this.expiringSubscriptions,
    this.onOpenSection,
  });

  final int pendingWorkshops;
  final int expiringSubscriptions;
  final ValueChanged<String>? onOpenSection;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget card({
      required String title,
      required String subtitle,
      required String action,
      required String section,
      required bool strong,
      Color? actionColor,
    }) =>
        SizedBox(
          width: 300,
          child: Material(
            color: strong ? AddadColors.petrol : Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
              side: strong
                  ? BorderSide.none
                  : BorderSide(color: theme.colorScheme.outlineVariant),
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap:
                  onOpenSection == null ? null : () => onOpenSection!(section),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: strong ? AddadColors.surface : null,
                            ),
                          ),
                          Text(
                            subtitle,
                            style: TextStyle(
                              fontSize: 12,
                              color: strong
                                  ? const Color(0xFF9FB8B6)
                                  : theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (strong)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: AddadColors.gold,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          action,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: AddadColors.petrol,
                          ),
                        ),
                      )
                    else
                      Text(
                        action,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: actionColor,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );

    final cards = [
      if (pendingWorkshops > 0)
        card(
          title: pendingWorkshops == 1
              ? 'طلب ورشة جديد'
              : '$pendingWorkshops طلبات ورش جديدة',
          subtitle: 'بانتظار المراجعة والتفعيل',
          action: 'مراجعة',
          section: 'workshops',
          strong: true,
        ),
      if (expiringSubscriptions > 0)
        card(
          title: '$expiringSubscriptions اشتراك ينتهي قريباً',
          subtitle: 'تواصل قبل الانقطاع',
          action: 'عرض',
          section: 'subscriptions',
          strong: false,
          actionColor: AddadColors.statusSoonText,
        ),
    ];
    if (cards.isEmpty) {
      return Text(
        'لا شيء بانتظار إجراءك الآن.',
        style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
      );
    }
    return Semantics(
      label: 'بانتظار إجراءك',
      container: true,
      child: Wrap(spacing: 12, runSpacing: 12, children: cards),
    );
  }
}

class _CityDistributionCard extends StatelessWidget {
  const _CityDistributionCard({
    required this.distribution,
    required this.total,
  });

  final Map<String, int> distribution;
  final int total;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final entries = distribution.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'توزيع الورش حسب المدن',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
            const SizedBox(height: 12),
            if (entries.isEmpty)
              const Text('لا توجد ورش مسجلة بعد.')
            else
              ...entries.map((entry) {
                final ratio = total == 0 ? 0.0 : entry.value / total;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Text(entry.key),
                          const Spacer(),
                          Text('${entry.value} ورشة'),
                        ],
                      ),
                      const SizedBox(height: 4),
                      LinearProgressIndicator(
                        value: ratio,
                        minHeight: 8,
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ],
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }
}

class _RecentAuditCard extends StatelessWidget {
  const _RecentAuditCard({
    required this.logs,
    required this.canViewFullAudit,
  });

  final List<AdminAuditLog> logs;
  final bool canViewFullAudit;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'أحدث الإجراءات الإدارية',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
            const SizedBox(height: 12),
            if (!canViewFullAudit)
              const Text('سجل التدقيق متاح لصلاحية المسؤول الأعلى فقط.')
            else if (logs.isEmpty)
              const Text('لم يتم تسجيل أي إجراءات إدارية بعد.')
            else
              ...logs.map((log) {
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  leading: const Icon(Icons.history, size: 20),
                  title: Text('${log.action} — ${log.details}'),
                  subtitle: Text(
                    'بواسطة ${log.adminUsername} • ${ReminderCalculator.formatArabicDate(log.createdAt)}',
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }
}

/// The launch plan's decision gates, measured on the server.
class _PilotGatesCard extends StatelessWidget {
  const _PilotGatesCard({required this.metrics});

  final Map<String, dynamic> metrics;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    int n(String k) => (metrics[k] as num?)?.toInt() ?? 0;
    final customers = n('customers');
    final updated = n('customers_updated_odometer_30d');
    final perWorkshop = [
      for (final e in (metrics['customers_per_workshop'] as List? ?? const []))
        (e as Map).cast<String, dynamic>(),
    ];
    Widget gate(String label, String value, String target, bool met) =>
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(
            met ? Icons.check_circle : Icons.radio_button_unchecked,
            color: met ? AddadColors.statusGood : theme.colorScheme.outline,
          ),
          title: Text(label),
          subtitle: Text('الهدف: $target'),
          trailing: Text(
            value,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
        );
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: theme.colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'مؤشرات التجربة (بوابات القرار)',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            gate(
              'ورش بانتظار التفعيل',
              '${n('workshops_pending')}',
              'تُراجع خلال يوم',
              n('workshops_pending') == 0,
            ),
            gate(
              'ورش دفعت اشتراكاً',
              '${n('paying_workshops')}',
              'ورشتان على الأقل (الأسبوع 12)',
              n('paying_workshops') >= 2,
            ),
            gate(
              'زبائن حدّثوا العداد في آخر 30 يوماً',
              customers == 0 ? '—' : '$updated من $customers',
              'نصف الزبائن على الأقل',
              customers > 0 && updated * 2 >= customers,
            ),
            gate(
              'عادوا لورشتهم خلال 14 يوماً من التذكير',
              n('reminded_cars') == 0
                  ? '—'
                  : '${(n('reminded_cars_returned') * 100 / n('reminded_cars')).round()}٪',
              '20٪ على الأقل من المستحقين',
              n('reminded_cars') > 0 &&
                  n('reminded_cars_returned') * 5 >= n('reminded_cars'),
            ),
            gate(
              'ورش لديها 20 زبوناً أو أكثر',
              '${perWorkshop.where((w) => ((w['customers'] as num?) ?? 0) >= 20).length}',
              '3 ورش (الأسبوع 8)',
              perWorkshop
                      .where((w) => ((w['customers'] as num?) ?? 0) >= 20)
                      .length >=
                  3,
            ),
            if (perWorkshop.isNotEmpty) ...[
              const Divider(),
              for (final w in perWorkshop)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Expanded(child: Text('${w['workshop']}')),
                      Text('${w['customers']} زبون'),
                    ],
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
