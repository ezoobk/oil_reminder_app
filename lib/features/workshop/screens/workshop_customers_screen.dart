import 'package:flutter/material.dart';
import '../../../services/reminder_calculator.dart';
import '../models/workshop_models.dart';
import '../services/loyalty_engine.dart';

class WorkshopCustomersScreen extends StatefulWidget {
  const WorkshopCustomersScreen({
    super.key,
    required this.workshop,
    required this.rules,
    required this.records,
    required this.onQuickServiceForCustomer,
  });

  final WorkshopProfile workshop;
  final List<LoyaltyRule> rules;
  final List<WorkshopServiceRecord> records;
  final ValueChanged<CarQrData> onQuickServiceForCustomer;

  @override
  State<WorkshopCustomersScreen> createState() =>
      _WorkshopCustomersScreenState();
}

class _WorkshopCustomersScreenState extends State<WorkshopCustomersScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final summaries = LoyaltyEngine.buildCustomerSummaries(
      records: widget.records,
      rules: widget.rules,
      scope: widget.workshop.loyaltyTrackingScope,
    );

    final normalized = _query.trim().toLowerCase();
    final filtered = normalized.isEmpty
        ? summaries
        : summaries.where((s) {
            return s.carSummary.toLowerCase().contains(normalized) ||
                s.plateNumber.toLowerCase().contains(normalized) ||
                s.carCode.toLowerCase().contains(normalized) ||
                s.customerUsername.toLowerCase().contains(normalized);
          }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('الزبائن وسجل الخدمات'),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: TextField(
                decoration: InputDecoration(
                  hintText: 'ابحث باسم السيارة، اللوحة، الكود، أو @المستخدم',
                  prefixIcon: const Icon(Icons.search),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  isDense: true,
                ),
                onChanged: (value) => setState(() => _query = value),
              ),
            ),
            Expanded(
              child: filtered.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          summaries.isEmpty
                              ? 'لا يوجد زبائن مسجلون بعد.\nامسح كود QR لأول زبون من الشاشة الرئيسية.'
                              : 'لا توجد نتائج مطابقة للبحث.',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                      itemCount: filtered.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (context, index) {
                        final item = filtered[index];
                        final eval = item.evaluation;
                        return Card(
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                            side: BorderSide(color: colorScheme.outlineVariant),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    CircleAvatar(
                                      backgroundColor: eval.hasEarnedReward
                                          ? Colors.amber.withValues(alpha: 0.2)
                                          : colorScheme.primaryContainer,
                                      foregroundColor: eval.hasEarnedReward
                                          ? Colors.amber.shade900
                                          : colorScheme.onPrimaryContainer,
                                      child: Text('${item.completedVisits}'),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            item.carSummary,
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleSmall
                                                ?.copyWith(
                                                  fontWeight: FontWeight.bold,
                                                ),
                                          ),
                                          Text(
                                            [
                                              if (item.customerUsername
                                                  .isNotEmpty)
                                                '@${item.customerUsername}',
                                              if (item.plateNumber.isNotEmpty)
                                                item.plateNumber,
                                            ].join(' • '),
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodySmall
                                                ?.copyWith(
                                                  color: colorScheme
                                                      .onSurfaceVariant,
                                                ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    FilledButton.tonalIcon(
                                      // The theme's full-width minimum size
                                      // cannot be laid out inside a Row.
                                      style: FilledButton.styleFrom(
                                        minimumSize: const Size(0, 44),
                                      ),
                                      onPressed: () {
                                        widget.onQuickServiceForCustomer(
                                          CarQrData(
                                            code: item.carCode,
                                            username: item.customerUsername,
                                            carId: item.carId,
                                            plate: item.plateNumber,
                                          ),
                                        );
                                      },
                                      icon: const Icon(
                                        Icons.add_circle_outline,
                                        size: 18,
                                      ),
                                      label: const Text('تغييرة'),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  'آخر زيارة: ${ReminderCalculator.formatArabicDate(item.lastVisitAt)} • ${ReminderCalculator.formatNumber(item.lastOdometerKm)} كم'
                                  '${item.lastOilSummary.isNotEmpty ? ' • ${item.lastOilSummary}' : ''}',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                                const SizedBox(height: 6),
                                if (eval.hasEarnedReward)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 6,
                                    ),
                                    decoration: BoxDecoration(
                                      color:
                                          Colors.amber.withValues(alpha: 0.16),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Text(
                                      'الزيارة القادمة (#${eval.upcomingVisitNumber}) مستحقة: ${eval.earnedRewards.map((r) => r.rewardSummary).join(' • ')}',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.amber.shade900,
                                      ),
                                    ),
                                  )
                                else if (eval.nextRule != null)
                                  Text(
                                    'متبقي ${eval.visitsUntilNextRule} زيارات للحصول على: ${eval.nextRule!.rewardSummary}',
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall
                                        ?.copyWith(color: colorScheme.primary),
                                  ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
