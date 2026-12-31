import 'package:flutter/material.dart';

import '../../fleet/models/fleet_expense.dart';
import '../models/admin_models.dart';
import '../repositories/admin_repository.dart';

/// «الأساطيل»: rental offices and companies, with suspend / reactivate.
class AdminFleetsScreen extends StatefulWidget {
  const AdminFleetsScreen({
    super.key,
    required this.repository,
    required this.actor,
  });

  final AdminRepository repository;
  final AdminAccount actor;

  @override
  State<AdminFleetsScreen> createState() => _AdminFleetsScreenState();
}

class _AdminFleetsScreenState extends State<AdminFleetsScreen> {
  List<AdminFleetSummary> _fleets = const [];
  bool _loading = true;
  String? _error;
  String _search = '';
  bool? _activeFilter;

  bool get _canManage =>
      widget.actor.hasPermission(AdminPermission.manageWorkshops);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await widget.repository.loadFleets();
      if (!mounted) return;
      setState(() {
        _fleets = list;
        _loading = false;
      });
    } catch (e) {
      debugPrint('AdminFleetsScreen: $e');
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error =
            'تعذّر تحميل الأساطيل. تأكد من تشغيل الترحيل 0018 ومن الاتصال.';
      });
    }
  }

  List<AdminFleetSummary> get _filtered {
    final q = _search.trim().toLowerCase();
    return [
      for (final f in _fleets)
        if ((_activeFilter == null || f.isActive == _activeFilter) &&
            (q.isEmpty ||
                f.companyName.toLowerCase().contains(q) ||
                f.username.toLowerCase().contains(q) ||
                f.managerName.toLowerCase().contains(q) ||
                f.city.toLowerCase().contains(q) ||
                f.phone.contains(q)))
          f,
    ];
  }

  Future<void> _toggle(AdminFleetSummary f) async {
    final suspend = f.isActive;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(suspend
            ? 'إيقاف «${f.companyName}»؟'
            : 'تفعيل «${f.companyName}»؟'),
        content: Text(suspend
            ? 'يبقى الأسطول يرى مركباته ويحدّث بياناتها، لكن لا يضيف مركبات ولا مصاريف جديدة حتى تفعّله.'
            : 'يعود الأسطول لإضافة المركبات والمصاريف.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(suspend ? 'إيقاف' : 'تفعيل')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await widget.repository.setFleetActive(
        fleetId: f.id,
        isActive: !f.isActive,
        actor: widget.actor,
      );
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تعذّر تغيير الحالة: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final list = _filtered;
    return Scaffold(
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SizedBox(
                  width: 320,
                  child: TextField(
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.search),
                      hintText: 'ابحث بالشركة أو المدير أو المدينة أو الهاتف',
                    ),
                    onChanged: (v) => setState(() => _search = v),
                  ),
                ),
                FilterChip(
                  label: Text('الكل (${_fleets.length})'),
                  selected: _activeFilter == null,
                  onSelected: (_) => setState(() => _activeFilter = null),
                ),
                FilterChip(
                  label: const Text('نشطة'),
                  selected: _activeFilter == true,
                  onSelected: (_) => setState(() => _activeFilter = true),
                ),
                FilterChip(
                  label: const Text('موقوفة'),
                  selected: _activeFilter == false,
                  onSelected: (_) => setState(() => _activeFilter = false),
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (_loading)
              const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_error != null)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.error_outline),
                  title: Text(_error!),
                  trailing: TextButton(
                      onPressed: _load, child: const Text('إعادة المحاولة')),
                ),
              )
            else if (list.isEmpty)
              Padding(
                padding: const EdgeInsets.all(32),
                child: Text(
                  _fleets.isEmpty
                      ? 'لا توجد أساطيل مسجلة بعد. تُسجَّل من بوابة «أسطول» في التطبيق.'
                      : 'لا نتائج.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
                ),
              )
            else
              for (final f in list)
                Card(
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: f.isActive
                          ? theme.colorScheme.primaryContainer
                          : theme.colorScheme.errorContainer,
                      child: Icon(
                        Icons.local_shipping_outlined,
                        color: f.isActive
                            ? theme.colorScheme.onPrimaryContainer
                            : theme.colorScheme.onErrorContainer,
                      ),
                    ),
                    title: Text(f.companyName,
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text([
                      '@${f.username}',
                      if (f.managerName.isNotEmpty) 'المدير: ${f.managerName}',
                      if (f.city.isNotEmpty) f.city,
                      if (f.phone.isNotEmpty) f.phone,
                      '${f.vehicleCount} مركبة',
                      'مصاريف الشهر ${formatLyd(f.spentThisMonth)}',
                    ].join(' · ')),
                    isThreeLine: true,
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Chip(
                          label: Text(f.isActive ? 'نشط' : 'موقوف'),
                          visualDensity: VisualDensity.compact,
                        ),
                        if (_canManage) ...[
                          const SizedBox(width: 8),
                          TextButton(
                            onPressed: () => _toggle(f),
                            child: Text(f.isActive ? 'إيقاف' : 'تفعيل'),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
          ],
        ),
      ),
    );
  }
}
