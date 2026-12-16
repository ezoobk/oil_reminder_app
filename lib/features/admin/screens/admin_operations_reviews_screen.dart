import 'package:flutter/material.dart';
import '../../../services/reminder_calculator.dart';
import '../models/admin_models.dart';
import '../repositories/admin_repository.dart';

class AdminOperationsReviewsScreen extends StatefulWidget {
  const AdminOperationsReviewsScreen({
    super.key,
    required this.repository,
    required this.actor,
  });

  final AdminRepository repository;
  final AdminAccount actor;

  @override
  State<AdminOperationsReviewsScreen> createState() =>
      _AdminOperationsReviewsScreenState();
}

class _AdminOperationsReviewsScreenState
    extends State<AdminOperationsReviewsScreen> {
  List<AdminServiceRecordItem> _records = [];
  List<AdminReviewItem> _reviews = [];
  bool _loading = true;
  bool _onlyWithRewards = false;

  bool get _canModerateReviews =>
      widget.actor.hasPermission(AdminPermission.moderateReviews);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final res = await Future.wait([
      widget.repository.loadAllServiceRecords(),
      widget.repository.loadAllReviews(),
    ]);
    if (!mounted) return;
    setState(() {
      _records = res[0] as List<AdminServiceRecordItem>;
      _reviews = res[1] as List<AdminReviewItem>;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final filteredRecords = _onlyWithRewards
        ? _records
            .where((r) => r.record.appliedRewardLabel.trim().isNotEmpty)
            .toList()
        : _records;

    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          const TabBar(
            tabs: [
              Tab(
                icon: Icon(Icons.oil_barrel_outlined),
                text: 'سجلات الصيانة والولاء',
              ),
              Tab(
                icon: Icon(Icons.reviews_outlined),
                text: 'التقييمات والمحتوى',
              ),
            ],
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : TabBarView(
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Wrap(
                              spacing: 10,
                              children: [
                                FilterChip(
                                  label: const Text('كل العمليات'),
                                  selected: !_onlyWithRewards,
                                  onSelected: (_) =>
                                      setState(() => _onlyWithRewards = false),
                                ),
                                FilterChip(
                                  label: const Text('تحتوي على مكافأة ولاء'),
                                  selected: _onlyWithRewards,
                                  onSelected: (_) =>
                                      setState(() => _onlyWithRewards = true),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Expanded(
                              child: filteredRecords.isEmpty
                                  ? const Center(
                                      child: Text('لا توجد سجلات مطابقة.'),
                                    )
                                  : ListView.separated(
                                      itemCount: filteredRecords.length,
                                      separatorBuilder: (_, __) =>
                                          const SizedBox(height: 8),
                                      itemBuilder: (context, index) {
                                        final item = filteredRecords[index];
                                        final r = item.record;
                                        return Card(
                                          elevation: 0,
                                          shape: RoundedRectangleBorder(
                                            borderRadius:
                                                BorderRadius.circular(14),
                                            side: BorderSide(
                                              color: colorScheme.outlineVariant,
                                            ),
                                          ),
                                          child: ListTile(
                                            title: Text(
                                              '${item.workshopName} — ${r.carSummary}',
                                              style: const TextStyle(
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                            subtitle: Text(
                                              '${ReminderCalculator.formatArabicDate(r.servicedAt)} • العداد: ${ReminderCalculator.formatNumber(r.odometerKm)} كم • الزيت: ${r.oilBrand} ${r.oilType}'
                                              '${r.appliedRewardLabel.isNotEmpty ? ' • المكافأة: ${r.appliedRewardLabel}' : ''}',
                                            ),
                                            trailing: Text(
                                              r.price == null
                                                  ? '—'
                                                  : '${r.price!.toStringAsFixed(0)} د.ل',
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ),
                                        );
                                      },
                                    ),
                            ),
                          ],
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.all(20),
                        child: _reviews.isEmpty
                            ? const Center(child: Text('لا توجد تقييمات.'))
                            : ListView.separated(
                                itemCount: _reviews.length,
                                separatorBuilder: (_, __) =>
                                    const SizedBox(height: 8),
                                itemBuilder: (context, index) {
                                  final item = _reviews[index];
                                  final rev = item.review;
                                  return Card(
                                    elevation: 0,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(14),
                                      side: BorderSide(
                                        color: colorScheme.outlineVariant,
                                      ),
                                    ),
                                    child: ListTile(
                                      leading: CircleAvatar(
                                        child: Text('${rev.rating}★'),
                                      ),
                                      title: Text(
                                        '${item.workshopName} — ${rev.authorName}',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      subtitle: Text(
                                        '${rev.comment.isEmpty ? 'بدون تعليق' : rev.comment}\n${ReminderCalculator.formatArabicDate(rev.createdAt)}',
                                      ),
                                      isThreeLine: true,
                                      trailing: _canModerateReviews
                                          ? IconButton(
                                              tooltip: 'حذف التقييم',
                                              color: colorScheme.error,
                                              onPressed: () async {
                                                await widget.repository
                                                    .deleteReview(
                                                  workshopId: rev.workshopId,
                                                  reviewId: rev.id,
                                                  actor: widget.actor,
                                                );
                                                await _load();
                                              },
                                              icon: const Icon(
                                                Icons.delete_outline,
                                              ),
                                            )
                                          : null,
                                    ),
                                  );
                                },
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
