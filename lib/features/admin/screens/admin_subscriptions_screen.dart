import 'package:flutter/material.dart';
import '../../../theme/addad_theme.dart';
import '../../../services/reminder_calculator.dart';
import '../models/admin_models.dart';
import '../repositories/admin_repository.dart';

class AdminSubscriptionsScreen extends StatefulWidget {
  const AdminSubscriptionsScreen({
    super.key,
    required this.repository,
    required this.actor,
  });

  final AdminRepository repository;
  final AdminAccount actor;

  @override
  State<AdminSubscriptionsScreen> createState() =>
      _AdminSubscriptionsScreenState();
}

class _AdminSubscriptionsScreenState extends State<AdminSubscriptionsScreen> {
  List<AdminWorkshopSummary> _workshops = [];
  List<SubscriptionPlan> _plans = [];
  bool _loading = true;
  WorkshopSubscriptionStatus? _statusFilter;

  bool get _canManageSubs =>
      widget.actor.hasPermission(AdminPermission.manageWorkshopSubscriptions);

  bool get _canManagePlans =>
      widget.actor.hasPermission(AdminPermission.manageSubscriptionPlans);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final results = await Future.wait([
      widget.repository.loadWorkshops(),
      widget.repository.loadPlans(),
    ]);
    if (!mounted) return;
    setState(() {
      _workshops = results[0] as List<AdminWorkshopSummary>;
      _plans = results[1] as List<SubscriptionPlan>;
      _loading = false;
    });
  }

  void _showSnackBar(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating),
    );
  }

  Future<void> _openAssignSubscriptionDialog(
    AdminWorkshopSummary workshop,
  ) async {
    if (!_canManageSubs || _plans.isEmpty) return;
    SubscriptionPlan selectedPlan = _plans.firstWhere(
      (p) => p.id == workshop.subscription?.planId,
      orElse: () => _plans.first,
    );
    final daysCtrl = TextEditingController(
      text: selectedPlan.durationDays.toString(),
    );
    final priceCtrl = TextEditingController(
      text: selectedPlan.priceLyd.toStringAsFixed(0),
    );
    final notesCtrl = TextEditingController(
      text: workshop.subscription?.notes ?? '',
    );
    var method = 'cash';
    var paidOn = DateTime.now();

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text('تفعيل / تجديد اشتراك — ${workshop.profile.shopName}'),
          content: SizedBox(
            width: 440,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DropdownButtonFormField<SubscriptionPlan>(
                  initialValue: selectedPlan,
                  decoration: const InputDecoration(
                    labelText: 'الباقة',
                    border: OutlineInputBorder(),
                  ),
                  items: _plans
                      .map(
                        (p) => DropdownMenuItem(
                          value: p,
                          child: Text(
                            '${p.name} (${p.priceLyd.toStringAsFixed(0)} د.ل)',
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v != null) {
                      setDialogState(() {
                        selectedPlan = v;
                        daysCtrl.text = v.durationDays.toString();
                        priceCtrl.text = v.priceLyd.toStringAsFixed(0);
                      });
                    }
                  },
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: daysCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'المدة (بالأيام)',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        controller: priceCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'المبلغ (د.ل)',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: method,
                        decoration: const InputDecoration(
                          labelText: 'طريقة الدفع',
                          border: OutlineInputBorder(),
                        ),
                        items: const [
                          DropdownMenuItem(value: 'cash', child: Text('نقداً')),
                          DropdownMenuItem(
                            value: 'transfer',
                            child: Text('تحويل مصرفي'),
                          ),
                          DropdownMenuItem(
                            value: 'wallet',
                            child: Text('محفظة إلكترونية'),
                          ),
                          DropdownMenuItem(value: 'other', child: Text('أخرى')),
                        ],
                        onChanged: (v) => method = v ?? 'cash',
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: InkWell(
                        onTap: () async {
                          final picked = await showDatePicker(
                            context: ctx,
                            initialDate: paidOn,
                            firstDate: DateTime(2025),
                            lastDate: DateTime.now(),
                          );
                          if (picked != null) {
                            setDialogState(() => paidOn = picked);
                          }
                        },
                        child: InputDecorator(
                          decoration: const InputDecoration(
                            labelText: 'تاريخ الدفع',
                            border: OutlineInputBorder(),
                          ),
                          child: Text(
                            '${paidOn.day}/${paidOn.month}/${paidOn.year}',
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: notesCtrl,
                  decoration: const InputDecoration(
                    labelText: 'ملاحظات الدفع / التجديد',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('تأكيد وحفظ'),
            ),
          ],
        ),
      ),
    );

    if (ok != true) return;
    await widget.repository.assignOrRenewSubscription(
      workshopId: workshop.profile.id,
      plan: selectedPlan,
      actor: widget.actor,
      customDays: int.tryParse(daysCtrl.text),
      customPriceLyd: double.tryParse(priceCtrl.text),
      notes: notesCtrl.text,
      paymentMethod: method,
      paidOn: paidOn,
    );
    await _load();
    _showSnackBar('تم تحديث اشتراك ${workshop.profile.shopName}');
  }

  Future<void> _openPlanEditor([SubscriptionPlan? existing]) async {
    if (!_canManagePlans) return;
    final formKey = GlobalKey<FormState>();
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final descCtrl = TextEditingController(text: existing?.description ?? '');
    final priceCtrl = TextEditingController(
      text: (existing?.priceLyd ?? 100).toStringAsFixed(0),
    );
    final daysCtrl = TextEditingController(
      text: (existing?.durationDays ?? 30).toString(),
    );
    final staffCtrl = TextEditingController(
      text: (existing?.maxStaff ?? 5).toString(),
    );
    var featured = existing?.featuredInDirectory ?? true;
    var loyalty = existing?.loyaltyEnabled ?? true;

    final saved = await showDialog<SubscriptionPlan>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(existing == null ? 'إضافة باقة جديدة' : 'تعديل الباقة'),
          content: SizedBox(
            width: 460,
            child: Form(
              key: formKey,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextFormField(
                      controller: nameCtrl,
                      decoration: const InputDecoration(
                        labelText: 'اسم الباقة *',
                        border: OutlineInputBorder(),
                      ),
                      validator: (v) => (v == null || v.trim().isEmpty)
                          ? 'أدخل اسم الباقة'
                          : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: descCtrl,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: 'الوصف',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: priceCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'السعر (د.ل)',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextFormField(
                            controller: daysCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'المدة (يوم)',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextFormField(
                            controller: staffCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'حد الموظفين',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('تمييز في دليل الورش'),
                      value: featured,
                      onChanged: (v) => setDialogState(() => featured = v),
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('تفعيل نظام الولاء'),
                      value: loyalty,
                      onChanged: (v) => setDialogState(() => loyalty = v),
                    ),
                  ],
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () {
                if (!(formKey.currentState?.validate() ?? false)) return;
                Navigator.of(ctx).pop(
                  SubscriptionPlan(
                    id: existing?.id ??
                        'plan-${DateTime.now().microsecondsSinceEpoch}',
                    name: nameCtrl.text.trim(),
                    description: descCtrl.text.trim(),
                    priceLyd: double.tryParse(priceCtrl.text) ?? 0,
                    durationDays: int.tryParse(daysCtrl.text) ?? 30,
                    maxStaff: int.tryParse(staffCtrl.text) ?? 5,
                    featuredInDirectory: featured,
                    loyaltyEnabled: loyalty,
                  ),
                );
              },
              child: const Text('حفظ'),
            ),
          ],
        ),
      ),
    );

    if (saved == null) return;
    await widget.repository.savePlan(plan: saved, actor: widget.actor);
    await _load();
    _showSnackBar('تم حفظ الباقة');
  }

  @override
  Widget build(BuildContext context) {
    final filteredWorkshops = _workshops.where((w) {
      if (_statusFilter == null) return true;
      return w.subscription?.statusAt() == _statusFilter;
    }).toList();

    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          const TabBar(
            tabs: [
              Tab(
                icon: Icon(Icons.storefront_outlined),
                text: 'اشتراكات الورش',
              ),
              Tab(
                icon: Icon(Icons.layers_outlined),
                text: 'الباقات والخطط',
              ),
            ],
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : TabBarView(
                    children: [
                      _buildSubscriptionsTab(filteredWorkshops),
                      _buildPlansTab(),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildSubscriptionsTab(List<AdminWorkshopSummary> list) {
    final colorScheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilterChip(
                label: const Text('الكل'),
                selected: _statusFilter == null,
                onSelected: (_) => setState(() => _statusFilter = null),
              ),
              ...WorkshopSubscriptionStatus.values.map(
                (st) => FilterChip(
                  label: Text(st.arabicLabel),
                  selected: _statusFilter == st,
                  onSelected: (_) => setState(() => _statusFilter = st),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Expanded(
            child: list.isEmpty
                ? const Center(child: Text('لا توجد اشتراكات مطابقة.'))
                : ListView.separated(
                    itemCount: list.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final w = list[index];
                      final sub = w.subscription;
                      final status = sub?.statusAt();
                      final statusColor = switch (status) {
                        WorkshopSubscriptionStatus.active =>
                          AddadColors.statusGood,
                        WorkshopSubscriptionStatus.expiringSoon =>
                          AddadColors.statusSoon,
                        WorkshopSubscriptionStatus.expired => colorScheme.error,
                        WorkshopSubscriptionStatus.suspended => Colors.grey,
                        null => Colors.grey,
                      };
                      return Card(
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                          side: BorderSide(color: colorScheme.outlineVariant),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Text(
                                          w.profile.shopName,
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleMedium
                                              ?.copyWith(
                                                fontWeight: FontWeight.bold,
                                              ),
                                        ),
                                        const SizedBox(width: 8),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            color: statusColor.withValues(
                                              alpha: 0.14,
                                            ),
                                            borderRadius: BorderRadius.circular(
                                              8,
                                            ),
                                          ),
                                          child: Text(
                                            status?.arabicLabel ?? 'بدون باقة',
                                            style: TextStyle(
                                              color: statusColor,
                                              fontWeight: FontWeight.w600,
                                              fontSize: 12,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      sub == null
                                          ? 'لم يتم ربط الورشة بأي باقة بعد'
                                          : 'الباقة: ${sub.planNameSnapshot} • ينتهي: ${ReminderCalculator.formatArabicDate(sub.expiresAt)} (${sub.daysRemaining()} يوم متبقي)',
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall
                                          ?.copyWith(
                                            color: colorScheme.onSurfaceVariant,
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                              if (_canManageSubs) ...[
                                FilledButton.tonalIcon(
                                  onPressed: () =>
                                      _openAssignSubscriptionDialog(w),
                                  icon: const Icon(Icons.autorenew, size: 18),
                                  label: Text(sub == null ? 'تفعيل' : 'تجديد'),
                                ),
                                if (sub != null) ...[
                                  const SizedBox(width: 8),
                                  OutlinedButton(
                                    onPressed: () async {
                                      await widget.repository
                                          .setSubscriptionSuspended(
                                        workshopId: w.profile.id,
                                        suspended: !sub.isSuspended,
                                        actor: widget.actor,
                                      );
                                      await _load();
                                    },
                                    child: Text(
                                      sub.isSuspended ? 'استئناف' : 'إيقاف',
                                    ),
                                  ),
                                ],
                              ],
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildPlansTab() {
    final colorScheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                'باقات المنصة المتاحة للورش',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
              const Spacer(),
              if (_canManagePlans)
                FilledButton.icon(
                  onPressed: () => _openPlanEditor(),
                  icon: const Icon(Icons.add),
                  label: const Text('إضافة باقة'),
                ),
            ],
          ),
          const SizedBox(height: 14),
          Expanded(
            child: ListView.separated(
              itemCount: _plans.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final plan = _plans[index];
                return Card(
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: BorderSide(color: colorScheme.outlineVariant),
                  ),
                  child: ListTile(
                    contentPadding: const EdgeInsets.all(16),
                    title: Text(
                      '${plan.name} — ${plan.priceLyd.toStringAsFixed(0)} د.ل / ${plan.durationDays} يوم',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    subtitle: Text(
                      '${plan.description}\nحد الموظفين: ${plan.maxStaff} • ${plan.featuredInDirectory ? 'ظهور مميز' : 'ظهور عادي'}',
                    ),
                    isThreeLine: true,
                    trailing: _canManagePlans
                        ? Wrap(
                            spacing: 4,
                            children: [
                              IconButton(
                                tooltip: 'تعديل الباقة',
                                onPressed: () => _openPlanEditor(plan),
                                icon: const Icon(Icons.edit_outlined),
                              ),
                              IconButton(
                                tooltip: 'حذف الباقة',
                                color: colorScheme.error,
                                onPressed: () async {
                                  await widget.repository.deletePlan(
                                    planId: plan.id,
                                    actor: widget.actor,
                                  );
                                  await _load();
                                },
                                icon: const Icon(Icons.delete_outline),
                              ),
                            ],
                          )
                        : null,
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
