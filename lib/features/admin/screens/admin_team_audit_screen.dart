import 'package:flutter/material.dart';
import '../../../services/reminder_calculator.dart';
import '../models/admin_models.dart';
import '../repositories/admin_repository.dart';

class AdminTeamAuditScreen extends StatefulWidget {
  const AdminTeamAuditScreen({
    super.key,
    required this.repository,
    required this.actor,
  });

  final AdminRepository repository;
  final AdminAccount actor;

  @override
  State<AdminTeamAuditScreen> createState() => _AdminTeamAuditScreenState();
}

class _AdminTeamAuditScreenState extends State<AdminTeamAuditScreen> {
  List<AdminAccount> _admins = [];
  List<AdminAuditLog> _logs = [];
  PlatformSettings _settings = const PlatformSettings();
  final _cityCtrl = TextEditingController();
  final _bannerCtrl = TextEditingController();
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _cityCtrl.dispose();
    _bannerCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final res = await Future.wait([
      widget.repository.loadAdminAccounts(),
      widget.repository.loadPlatformSettings(),
      widget.repository.loadAuditLogs(),
    ]);
    if (!mounted) return;
    final settings = res[1] as PlatformSettings;
    setState(() {
      _admins = res[0] as List<AdminAccount>;
      _settings = settings;
      _bannerCtrl.text = settings.announcementBanner;
      _logs = res[2] as List<AdminAuditLog>;
      _loading = false;
    });
  }

  void _showSnackBar(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating),
    );
  }

  Future<void> _openAddAdminDialog() async {
    final formKey = GlobalKey<FormState>();
    final usernameCtrl = TextEditingController();
    final nameCtrl = TextEditingController();
    final passCtrl = TextEditingController();
    var role = AdminRole.moderator;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('إضافة مشرف جديد'),
          content: SizedBox(
            width: 420,
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: usernameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'اسم المستخدم *',
                      border: OutlineInputBorder(),
                    ),
                    validator: (v) => (v == null || v.trim().length < 3)
                        ? 'أدخل 3 أحرف على الأقل'
                        : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'الاسم المعروض *',
                      border: OutlineInputBorder(),
                    ),
                    validator: (v) =>
                        (v == null || v.trim().isEmpty) ? 'أدخل الاسم' : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: passCtrl,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: 'كلمة المرور *',
                      border: OutlineInputBorder(),
                    ),
                    validator: (v) => (v == null || v.trim().length < 4)
                        ? 'كلمة المرور 4 أحرف على الأقل'
                        : null,
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<AdminRole>(
                    initialValue: role,
                    decoration: const InputDecoration(
                      labelText: 'الصلاحية',
                      border: OutlineInputBorder(),
                    ),
                    items: AdminRole.values
                        .map(
                          (r) => DropdownMenuItem(
                            value: r,
                            child: Text(r.arabicLabel),
                          ),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setDialogState(() => role = v);
                    },
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () {
                if (formKey.currentState?.validate() ?? false) {
                  Navigator.of(ctx).pop(true);
                }
              },
              child: const Text('حفظ'),
            ),
          ],
        ),
      ),
    );

    if (ok != true) return;
    final now = DateTime.now();
    await widget.repository.upsertAdminAccount(
      account: AdminAccount(
        id: 'adm-${now.microsecondsSinceEpoch}',
        username: usernameCtrl.text.trim(),
        displayName: nameCtrl.text.trim(),
        passwordHash: '',
        salt: '',
        role: role,
        createdAt: now,
      ),
      plainPassword: passCtrl.text,
      actor: widget.actor,
    );
    await _load();
    _showSnackBar('تم إضافة المشرف بنجاح');
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return DefaultTabController(
      length: 3,
      child: Column(
        children: [
          const TabBar(
            tabs: [
              Tab(
                  icon: Icon(Icons.admin_panel_settings_outlined),
                  text: 'الطاقم الإداري'),
              Tab(icon: Icon(Icons.tune), text: 'إعدادات المنصة'),
              Tab(icon: Icon(Icons.history), text: 'سجل التدقيق'),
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
                            Row(
                              children: [
                                Text(
                                  'أعضاء الإدارة (${_admins.length})',
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleMedium
                                      ?.copyWith(fontWeight: FontWeight.bold),
                                ),
                                const Spacer(),
                                FilledButton.icon(
                                  onPressed: _openAddAdminDialog,
                                  icon: const Icon(Icons.person_add_alt_1),
                                  label: const Text('إضافة مشرف'),
                                ),
                              ],
                            ),
                            const SizedBox(height: 14),
                            Expanded(
                              child: ListView.separated(
                                itemCount: _admins.length,
                                separatorBuilder: (_, __) =>
                                    const SizedBox(height: 10),
                                itemBuilder: (context, index) {
                                  final a = _admins[index];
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
                                        child: Text(a.role.arabicLabel[0]),
                                      ),
                                      title: Text(
                                        '${a.displayName} (@${a.username})',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      subtitle: Text(
                                        '${a.role.arabicLabel} — ${a.role.description}',
                                      ),
                                      trailing: Switch(
                                        value: a.isActive,
                                        onChanged: a.id == widget.actor.id
                                            ? null
                                            : (val) async {
                                                await widget.repository
                                                    .toggleAdminActive(
                                                  adminId: a.id,
                                                  isActive: val,
                                                  actor: widget.actor,
                                                );
                                                await _load();
                                              },
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                          ],
                        ),
                      ),
                      SingleChildScrollView(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            SwitchListTile(
                              title: const Text('وضع الصيانة للمنصة'),
                              subtitle: const Text(
                                'إظهار تنبيه توقف مؤقت للصيانة',
                              ),
                              value: _settings.maintenanceMode,
                              onChanged: (v) => setState(
                                () => _settings = _settings.copyWith(
                                  maintenanceMode: v,
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                            TextField(
                              controller: _bannerCtrl,
                              decoration: const InputDecoration(
                                labelText: 'شريط الإعلان العام (اختياري)',
                                border: OutlineInputBorder(),
                              ),
                            ),
                            const SizedBox(height: 16),
                            Text(
                              'المدن المدعومة',
                              style: Theme.of(context)
                                  .textTheme
                                  .titleSmall
                                  ?.copyWith(fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: _settings.supportedCities
                                  .map(
                                    (c) => Chip(
                                      label: Text(c),
                                      onDeleted: () => setState(() {
                                        _settings = _settings.copyWith(
                                          supportedCities: _settings
                                              .supportedCities
                                              .where((x) => x != c)
                                              .toList(),
                                        );
                                      }),
                                    ),
                                  )
                                  .toList(),
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Expanded(
                                  child: TextField(
                                    controller: _cityCtrl,
                                    decoration: const InputDecoration(
                                      labelText: 'إضافة مدينة جديدة',
                                      border: OutlineInputBorder(),
                                      isDense: true,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                OutlinedButton(
                                  onPressed: () {
                                    final city = _cityCtrl.text.trim();
                                    if (city.isEmpty) return;
                                    if (!_settings.supportedCities
                                        .contains(city)) {
                                      setState(() {
                                        _settings = _settings.copyWith(
                                          supportedCities: [
                                            ..._settings.supportedCities,
                                            city,
                                          ],
                                        );
                                        _cityCtrl.clear();
                                      });
                                    }
                                  },
                                  child: const Text('إضافة'),
                                ),
                              ],
                            ),
                            const SizedBox(height: 20),
                            Align(
                              alignment: AlignmentDirectional.centerStart,
                              child: FilledButton.icon(
                                onPressed: () async {
                                  await widget.repository.savePlatformSettings(
                                    settings: _settings.copyWith(
                                      announcementBanner: _bannerCtrl.text,
                                    ),
                                    actor: widget.actor,
                                  );
                                  await _load();
                                  _showSnackBar('تم حفظ إعدادات المنصة');
                                },
                                icon: const Icon(Icons.save_outlined),
                                label: const Text('حفظ الإعدادات'),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.all(20),
                        child: _logs.isEmpty
                            ? const Center(
                                child: Text('سجل التدقيق فارغ حالياً.'))
                            : ListView.separated(
                                itemCount: _logs.length,
                                separatorBuilder: (_, __) =>
                                    const SizedBox(height: 8),
                                itemBuilder: (context, index) {
                                  final log = _logs[index];
                                  return Card(
                                    elevation: 0,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      side: BorderSide(
                                        color: colorScheme.outlineVariant,
                                      ),
                                    ),
                                    child: ListTile(
                                      leading: const Icon(Icons.history),
                                      title: Text(
                                        '${log.action} — ${log.details}',
                                      ),
                                      subtitle: Text(
                                        '${log.adminUsername} (${log.adminRole.arabicLabel}) • ${ReminderCalculator.formatArabicDate(log.createdAt)}',
                                      ),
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
