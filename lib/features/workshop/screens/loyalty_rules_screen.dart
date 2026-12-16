import 'package:flutter/material.dart';
import '../../../services/reminder_calculator.dart';
import '../models/workshop_models.dart';

class LoyaltyRulesScreen extends StatefulWidget {
  const LoyaltyRulesScreen({
    super.key,
    required this.workshop,
    required this.isOwner,
    required this.rules,
    required this.records,
    required this.onRulesChanged,
    required this.onTrackingScopeChanged,
  });

  final WorkshopProfile workshop;
  final bool isOwner;
  final List<LoyaltyRule> rules;
  final List<WorkshopServiceRecord> records;
  final ValueChanged<List<LoyaltyRule>> onRulesChanged;
  final ValueChanged<LoyaltyTrackingScope> onTrackingScopeChanged;

  @override
  State<LoyaltyRulesScreen> createState() => _LoyaltyRulesScreenState();
}

class _LoyaltyRulesScreenState extends State<LoyaltyRulesScreen> {
  Future<void> _openRuleDialog({LoyaltyRule? existing}) async {
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    final visitsCtrl = TextEditingController(
      text: (existing?.requiredVisits ?? 5).toString(),
    );
    final discountCtrl = TextEditingController(
      text: existing?.discountValue != null
          ? (existing!.discountValue == existing.discountValue!.roundToDouble()
              ? existing.discountValue!.toInt().toString()
              : existing.discountValue.toString())
          : '10',
    );
    final giftCtrl = TextEditingController(text: existing?.giftTitle ?? '');

    var rewardType =
        existing?.rewardType ?? LoyaltyRewardType.percentageDiscount;
    var isRecurring = existing?.isRecurring ?? true;
    final formKey = GlobalKey<FormState>();

    final saved = await showDialog<LoyaltyRule>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: Text(
                existing == null ? 'إضافة قاعدة ولاء' : 'تعديل قاعدة الولاء',
              ),
              content: SingleChildScrollView(
                child: Form(
                  key: formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextFormField(
                        controller: titleCtrl,
                        decoration: const InputDecoration(
                          labelText: 'اسم القاعدة *',
                          hintText: 'مثال: خصم التغييرة الخامسة',
                          border: OutlineInputBorder(),
                        ),
                        validator: (v) => (v == null || v.trim().isEmpty)
                            ? 'أدخل اسم القاعدة'
                            : null,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: visitsCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'عدد التغييرات المطلوب *',
                          hintText: 'مثال: 5',
                          border: OutlineInputBorder(),
                        ),
                        validator: (v) {
                          final n = int.tryParse((v ?? '').trim());
                          if (n == null || n < 1) {
                            return 'أدخل رقماً صحيحاً (1 فأكثر)';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 10),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('تكرار القاعدة دورياً'),
                        subtitle: Text(
                          isRecurring
                              ? 'تتكرر كل ${visitsCtrl.text.isEmpty ? 'N' : visitsCtrl.text} تغييرات (مثال: 5، 10، 15...)'
                              : 'تُمنح مرة واحدة عند الوصول لهذا العدد',
                        ),
                        value: isRecurring,
                        onChanged: (v) => setDialogState(() => isRecurring = v),
                      ),
                      const SizedBox(height: 10),
                      DropdownButtonFormField<LoyaltyRewardType>(
                        initialValue: rewardType,
                        decoration: const InputDecoration(
                          labelText: 'نوع المكافأة',
                          border: OutlineInputBorder(),
                        ),
                        items: LoyaltyRewardType.values
                            .map(
                              (t) => DropdownMenuItem(
                                value: t,
                                child: Text(t.arabicLabel),
                              ),
                            )
                            .toList(),
                        onChanged: (val) {
                          if (val != null) {
                            setDialogState(() => rewardType = val);
                          }
                        },
                      ),
                      const SizedBox(height: 12),
                      if (rewardType != LoyaltyRewardType.freeGift)
                        TextFormField(
                          controller: discountCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: InputDecoration(
                            labelText:
                                rewardType == LoyaltyRewardType.percentageDiscount
                                    ? 'نسبة الخصم (%) *'
                                    : 'قيمة الخصم *',
                            border: const OutlineInputBorder(),
                          ),
                          validator: (v) {
                            final d = double.tryParse((v ?? '').trim());
                            if (d == null || d <= 0) {
                              return 'أدخل قيمة أكبر من صفر';
                            }
                            if (rewardType ==
                                    LoyaltyRewardType.percentageDiscount &&
                                d > 100) {
                              return 'النسبة لا تتجاوز 100%';
                            }
                            return null;
                          },
                        )
                      else
                        TextFormField(
                          controller: giftCtrl,
                          decoration: const InputDecoration(
                            labelText: 'وصف الهدية / الخدمة المجانية *',
                            hintText: 'مثال: فلتر زيت مجاني أو تغييرة مجانية',
                            border: OutlineInputBorder(),
                          ),
                          validator: (v) => (v == null || v.trim().isEmpty)
                              ? 'أدخل وصف الهدية'
                              : null,
                        ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text('إلغاء'),
                ),
                FilledButton(
                  onPressed: () {
                    if (!(formKey.currentState?.validate() ?? false)) return;
                    final visits = int.parse(visitsCtrl.text.trim());
                    final discountVal = rewardType == LoyaltyRewardType.freeGift
                        ? null
                        : double.tryParse(discountCtrl.text.trim());
                    final now = DateTime.now();
                    final result = LoyaltyRule(
                      id: existing?.id ?? 'rule-${now.microsecondsSinceEpoch}',
                      workshopId: widget.workshop.id,
                      title: titleCtrl.text.trim(),
                      requiredVisits: visits,
                      isRecurring: isRecurring,
                      rewardType: rewardType,
                      discountValue: discountVal,
                      giftTitle: rewardType == LoyaltyRewardType.freeGift
                          ? giftCtrl.text.trim()
                          : '',
                      isActive: existing?.isActive ?? true,
                      createdAt: existing?.createdAt ?? now,
                    );
                    Navigator.of(dialogContext).pop(result);
                  },
                  child: const Text('حفظ'),
                ),
              ],
            );
          },
        );
      },
    );

    if (saved == null) return;
    final next = existing == null
        ? [saved, ...widget.rules]
        : [
            for (final r in widget.rules) r.id == saved.id ? saved : r,
          ];
    widget.onRulesChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final redeemed = widget.records.where((r) => r.hasAppliedReward).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('نظام الولاء والمكافآت'),
        actions: [
          if (widget.isOwner)
            IconButton(
              tooltip: 'إضافة قاعدة ولاء',
              onPressed: () => _openRuleDialog(),
              icon: const Icon(Icons.add_circle_outline),
            ),
        ],
      ),
      floatingActionButton: widget.isOwner
          ? FloatingActionButton.extended(
              onPressed: () => _openRuleDialog(),
              icon: const Icon(Icons.add),
              label: const Text('قاعدة ولاء جديدة'),
            )
          : null,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 90),
          children: [
            Card(
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: BorderSide(color: colorScheme.outlineVariant),
              ),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.track_changes_outlined,
                            color: colorScheme.primary),
                        const SizedBox(width: 8),
                        Text(
                          'نطاق احتساب الولاء',
                          style: Theme.of(context)
                              .textTheme
                              .titleSmall
                              ?.copyWith(fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    SegmentedButton<LoyaltyTrackingScope>(
                      segments: LoyaltyTrackingScope.values
                          .map(
                            (scope) => ButtonSegment(
                              value: scope,
                              label: Text(scope.shortLabel),
                            ),
                          )
                          .toList(),
                      selected: {widget.workshop.loyaltyTrackingScope},
                      onSelectionChanged: widget.isOwner
                          ? (selected) {
                              if (selected.isNotEmpty) {
                                widget.onTrackingScopeChanged(selected.first);
                              }
                            }
                          : null,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      widget.workshop.loyaltyTrackingScope ==
                              LoyaltyTrackingScope.perCar
                          ? 'يتم احتساب عدد تغييرات الزيت لكل سيارة بشكل مستقل (الافتراضي).'
                          : 'يتم جمع تغييرات الزيت لجميع سيارات نفس الزبون في حساب واحد.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'قواعد المكافآت المفعّلة والمخصصة',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
            const SizedBox(height: 10),
            if (widget.rules.isEmpty)
              Card(
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: BorderSide(color: colorScheme.outlineVariant),
                ),
                child: const Padding(
                  padding: EdgeInsets.all(20),
                  child: Text(
                    'لا توجد قواعد ولاء بعد. أضف قاعدة مثل: "عند التغييرة الخامسة خصم 10%".',
                    textAlign: TextAlign.center,
                  ),
                ),
              )
            else
              ...widget.rules.map((rule) {
                return Card(
                  elevation: 0,
                  margin: const EdgeInsets.only(bottom: 10),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: BorderSide(color: colorScheme.outlineVariant),
                  ),
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: rule.isActive
                          ? Colors.amber.withValues(alpha: 0.2)
                          : colorScheme.surfaceContainerHighest,
                      foregroundColor: rule.isActive
                          ? Colors.amber.shade900
                          : colorScheme.onSurfaceVariant,
                      child: Text('${rule.requiredVisits}×'),
                    ),
                    title: Text(
                      rule.title,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    subtitle: Text(
                      '${rule.rewardSummary} • ${rule.isRecurring ? 'كل ${rule.requiredVisits} تغييرات' : 'عند التغييرة رقم ${rule.requiredVisits}'}',
                    ),
                    trailing: widget.isOwner
                        ? Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Switch(
                                value: rule.isActive,
                                onChanged: (enabled) {
                                  widget.onRulesChanged([
                                    for (final r in widget.rules)
                                      if (r.id == rule.id)
                                        r.copyWith(isActive: enabled)
                                      else
                                        r,
                                  ]);
                                },
                              ),
                              PopupMenuButton<String>(
                                onSelected: (action) {
                                  if (action == 'edit') {
                                    _openRuleDialog(existing: rule);
                                  } else if (action == 'delete') {
                                    widget.onRulesChanged(
                                      widget.rules
                                          .where((r) => r.id != rule.id)
                                          .toList(),
                                    );
                                  }
                                },
                                itemBuilder: (_) => const [
                                  PopupMenuItem(
                                    value: 'edit',
                                    child: Text('تعديل'),
                                  ),
                                  PopupMenuItem(
                                    value: 'delete',
                                    child: Text('حذف'),
                                  ),
                                ],
                              ),
                            ],
                          )
                        : Chip(
                            label: Text(rule.isActive ? 'نشطة' : 'معطلة'),
                          ),
                  ),
                );
              }),
            const SizedBox(height: 16),
            Text(
              'سجل المكافآت المصروفة (${redeemed.length})',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
            const SizedBox(height: 8),
            if (redeemed.isEmpty)
              const Text('لم يتم صرف أي مكافآت بعد.')
            else
              ...redeemed.take(15).map((r) {
                return Card(
                  elevation: 0,
                  margin: const EdgeInsets.only(bottom: 8),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: BorderSide(color: colorScheme.outlineVariant),
                  ),
                  child: ListTile(
                    leading: Icon(
                      Icons.workspace_premium,
                      color: Colors.amber.shade800,
                    ),
                    title: Text(r.appliedRewardLabel),
                    subtitle: Text(
                      '${r.carSummary} • الزيارة #${r.visitNumber} • ${ReminderCalculator.formatArabicDate(r.servicedAt)}',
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
