import 'package:flutter/material.dart';
import '../../../services/reminder_calculator.dart';
import '../models/admin_models.dart';
import '../repositories/admin_repository.dart';

class AdminOverviewScreen extends StatefulWidget {
  const AdminOverviewScreen({
    super.key,
    required this.repository,
    required this.actor,
  });

  final AdminRepository repository;
  final AdminAccount actor;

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
            Row(
              children: [
                Text(
                  'ملخص المنصة',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                ),
                const Spacer(),
                OutlinedButton.icon(
                  onPressed: _load,
                  icon: const Icon(Icons.refresh, size: 18),
                  label: const Text('تحديث البيانات'),
                ),
              ],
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
    final colorScheme = Theme.of(context).colorScheme;
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: data.color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(data.icon, color: data.color, size: 28),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    data.title,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    data.value,
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    data.subtitle,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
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
            color: met ? Colors.green.shade700 : theme.colorScheme.outline,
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
