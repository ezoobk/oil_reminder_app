import 'package:flutter/material.dart';

import '../services/vehicle_sharing_service.dart';

/// On the vehicle page: who else may update this vehicle (odometer, oil
/// change, expenses). They cannot change or delete it.
class VehicleEditorsCard extends StatefulWidget {
  const VehicleEditorsCard({
    super.key,
    required this.vehicleId,
    this.service = const VehicleSharingService(),
  });

  final String vehicleId;
  final VehicleSharingService service;

  @override
  State<VehicleEditorsCard> createState() => _VehicleEditorsCardState();
}

class _VehicleEditorsCardState extends State<VehicleEditorsCard> {
  List<VehicleEditor>? _editors;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final list = await widget.service.editorsOf(widget.vehicleId);
      if (mounted) setState(() => (_editors = list, _error = null));
    } catch (e) {
      if (mounted) {
        setState(() => _error = VehicleSharingService.errorMessage(e));
      }
    }
  }

  void _say(String text) => ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(text), behavior: SnackBarBehavior.floating));

  Future<void> _add() async {
    final ctrl = TextEditingController();
    final username = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('مشاركة المركبة'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'يستطيع تحديث العداد وتسجيل تغيير الزيت والمصاريف من حسابه، '
              'ولا يغيّر بيانات المركبة ولا يحذفها.',
              style: TextStyle(fontSize: 13, height: 1.6),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              autofocus: true,
              textDirection: TextDirection.ltr,
              decoration: const InputDecoration(
                labelText: 'اسم المستخدم في عدّاد',
                prefixIcon: Icon(Icons.alternate_email),
              ),
              onSubmitted: (v) => Navigator.pop(ctx, v),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, ctrl.text),
              child: const Text('مشاركة')),
        ],
      ),
    );
    if (username == null || username.trim().isEmpty) return;
    try {
      await widget.service.add(widget.vehicleId, username);
      await _load();
      _say('شاركت المركبة مع @${username.trim().toLowerCase()}');
    } catch (e) {
      _say(VehicleSharingService.errorMessage(e));
    }
  }

  Future<void> _remove(VehicleEditor ed) async {
    try {
      await widget.service.remove(widget.vehicleId, ed.userId);
      await _load();
    } catch (e) {
      _say(VehicleSharingService.errorMessage(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final editors = _editors;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 8, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text('من يحدّث هذه المركبة',
                      style:
                          TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                ),
                if (_error == null)
                  TextButton.icon(
                    onPressed: _add,
                    icon: const Icon(Icons.person_add_alt_1_outlined, size: 20),
                    label: const Text('مشاركة'),
                  ),
              ],
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(_error!,
                    style:
                        TextStyle(color: theme.colorScheme.onSurfaceVariant)),
              )
            else if (editors == null)
              const Padding(
                padding: EdgeInsets.all(8),
                child: LinearProgressIndicator(),
              )
            else if (editors.isEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 8, left: 8),
                child: Text(
                  'أنت وحدك. شاركها مع سائق أو موظف ليحدّث عدادها من هاتفه.',
                  style: TextStyle(
                      fontSize: 13, color: theme.colorScheme.onSurfaceVariant),
                ),
              )
            else
              for (final ed in editors)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.person_outline),
                  title: Text(
                      ed.displayName.isNotEmpty ? ed.displayName : ed.username),
                  subtitle: Text('@${ed.username}',
                      textDirection: TextDirection.ltr,
                      textAlign: TextAlign.right),
                  trailing: IconButton(
                    tooltip: 'إيقاف المشاركة',
                    icon: const Icon(Icons.person_remove_outlined),
                    onPressed: () => _remove(ed),
                  ),
                ),
          ],
        ),
      ),
    );
  }
}
