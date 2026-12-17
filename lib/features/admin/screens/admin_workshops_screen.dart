import 'package:flutter/material.dart';
import '../models/admin_models.dart';
import '../repositories/admin_repository.dart';

class AdminWorkshopsScreen extends StatefulWidget {
  const AdminWorkshopsScreen({
    super.key,
    required this.repository,
    required this.actor,
  });

  final AdminRepository repository;
  final AdminAccount actor;

  @override
  State<AdminWorkshopsScreen> createState() => _AdminWorkshopsScreenState();
}

class _AdminWorkshopsScreenState extends State<AdminWorkshopsScreen> {
  List<AdminWorkshopSummary> _workshops = [];
  bool _loading = true;
  String _search = '';
  bool? _certifiedFilter;

  bool get _canManage =>
      widget.actor.hasPermission(AdminPermission.manageWorkshops);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final list = await widget.repository.loadWorkshops();
    if (!mounted) return;
    setState(() {
      _workshops = list;
      _loading = false;
    });
  }

  List<AdminWorkshopSummary> get _filtered {
    final q = _search.trim().toLowerCase();
    return _workshops.where((w) {
      if (_certifiedFilter != null &&
          w.profile.isCertified != _certifiedFilter) {
        return false;
      }
      if (q.isEmpty) return true;
      return w.profile.shopName.toLowerCase().contains(q) ||
          w.profile.city.toLowerCase().contains(q) ||
          w.profile.ownerName.toLowerCase().contains(q) ||
          w.profile.phoneNumber.toLowerCase().contains(q);
    }).toList();
  }

  Future<void> _openDetails(AdminWorkshopSummary item) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) {
        final p = item.profile;
        return AlertDialog(
          title: Text(p.shopName),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _DetailRow('المالك', p.ownerName),
                  _DetailRow('الهاتف', p.phoneNumber),
                  _DetailRow('المدينة', p.city),
                  _DetailRow('العنوان', p.address),
                  _DetailRow('ساعات العمل', p.workingHours),
                  _DetailRow('نطاق الولاء', p.loyaltyTrackingScope.arabicLabel),
                  _DetailRow(
                    'الاشتراك',
                    item.subscription == null
                        ? 'غير مشترك'
                        : '${item.subscription!.planNameSnapshot} (${item.subscription!.statusAt().arabicLabel})',
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'طاقم الورشة (${item.staffAccounts.length})',
                    style: Theme.of(ctx).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                  if (item.staffAccounts.isEmpty)
                    const Text('لا توجد حسابات طاقم مرتبطة بهذه الورشة.')
                  else
                    ...item.staffAccounts.map(
                      (s) => ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.person_outline, size: 18),
                        title: Text(s.profile.displayName),
                        subtitle: Text(
                          '${s.username} • ${s.staffRole?.arabicLabel ?? ''}',
                        ),
                      ),
                    ),
                  const SizedBox(height: 12),
                  Text(
                    'قواعد الولاء (${item.loyaltyRules.length})',
                    style: Theme.of(ctx).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                  if (item.loyaltyRules.isEmpty)
                    const Text('لا توجد قواعد ولاء.')
                  else
                    ...item.loyaltyRules.map(
                      (rule) => SwitchListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text('${rule.title} (${rule.rewardSummary})'),
                        subtitle: Text('كل ${rule.requiredVisits} زيارات'),
                        value: rule.isActive,
                        onChanged: _canManage
                            ? (val) async {
                                await widget.repository.toggleLoyaltyRuleActive(
                                  workshopId: p.id,
                                  ruleId: rule.id,
                                  isActive: val,
                                  actor: widget.actor,
                                );
                                if (ctx.mounted) Navigator.of(ctx).pop();
                                await _load();
                              }
                            : null,
                      ),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('إغلاق'),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final list = _filtered;

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 280,
                child: TextField(
                  decoration: const InputDecoration(
                    hintText: 'بحث باسم الورشة، المدينة، الهاتف...',
                    prefixIcon: Icon(Icons.search),
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  onChanged: (v) => setState(() => _search = v),
                ),
              ),
              FilterChip(
                label: const Text('الكل'),
                selected: _certifiedFilter == null,
                onSelected: (_) => setState(() => _certifiedFilter = null),
              ),
              FilterChip(
                label: const Text('معتمدة'),
                selected: _certifiedFilter == true,
                onSelected: (_) => setState(() => _certifiedFilter = true),
              ),
              FilterChip(
                label: const Text('غير معتمدة'),
                selected: _certifiedFilter == false,
                onSelected: (_) => setState(() => _certifiedFilter = false),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : list.isEmpty
                    ? const Center(child: Text('لا توجد ورش مطابقة.'))
                    : ListView.separated(
                        itemCount: list.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 10),
                        itemBuilder: (context, index) {
                          final w = list[index];
                          final p = w.profile;
                          return Card(
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                              side:
                                  BorderSide(color: colorScheme.outlineVariant),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Row(
                                children: [
                                  CircleAvatar(
                                    backgroundColor: p.isCertified
                                        ? colorScheme.primaryContainer
                                        : colorScheme.surfaceContainerHighest,
                                    child: Text(p.shopInitial),
                                  ),
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Flexible(
                                              child: Text(
                                                p.shopName,
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .titleMedium
                                                    ?.copyWith(
                                                      fontWeight:
                                                          FontWeight.bold,
                                                    ),
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            Chip(
                                              label: Text(
                                                p.isCertified
                                                    ? 'معتمدة'
                                                    : 'غير معتمدة',
                                              ),
                                              visualDensity:
                                                  VisualDensity.compact,
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          '${p.city} • الخدمات: ${w.serviceCount} • التقييم: ${w.reviewsCount == 0 ? '—' : w.averageRating.toStringAsFixed(1)} (${w.reviewsCount})',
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
                                  OutlinedButton(
                                    onPressed: () => _openDetails(w),
                                    child: const Text('التفاصيل'),
                                  ),
                                  if (_canManage) ...[
                                    const SizedBox(width: 8),
                                    FilledButton.tonal(
                                      onPressed: () async {
                                        await widget.repository
                                            .setWorkshopCertified(
                                          workshopId: p.id,
                                          isCertified: !p.isCertified,
                                          actor: widget.actor,
                                        );
                                        await _load();
                                      },
                                      child: Text(
                                        p.isCertified
                                            ? 'إلغاء الاعتماد'
                                            : 'اعتماد الورشة',
                                      ),
                                    ),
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
}

class _DetailRow extends StatelessWidget {
  const _DetailRow(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 110,
            child: Text(
              '$label:',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
          Expanded(child: Text(value.isEmpty ? '—' : value)),
        ],
      ),
    );
  }
}
