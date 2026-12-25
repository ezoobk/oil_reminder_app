import 'package:flutter/material.dart';
import '../widgets/temporary_password_dialog.dart';
import '../../../models/user_settings.dart';
import '../../../services/reminder_calculator.dart';
import '../models/admin_models.dart';
import '../repositories/admin_repository.dart';

class AdminUsersScreen extends StatefulWidget {
  const AdminUsersScreen({
    super.key,
    required this.repository,
    required this.actor,
  });

  final AdminRepository repository;
  final AdminAccount actor;

  @override
  State<AdminUsersScreen> createState() => _AdminUsersScreenState();
}

class _AdminUsersScreenState extends State<AdminUsersScreen> {
  List<AdminUserSummary> _users = [];
  bool _loading = true;
  String _search = '';
  AccountRole? _roleFilter;

  bool get _canSuspend =>
      widget.actor.hasPermission(AdminPermission.suspendUsers);

  bool get _canDelete =>
      widget.actor.hasPermission(AdminPermission.deleteUsers);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final list = await widget.repository.loadUsers();
    if (!mounted) return;
    setState(() {
      _users = list;
      _loading = false;
    });
  }

  List<AdminUserSummary> get _filtered {
    final q = _search.trim().toLowerCase();
    return _users.where((u) {
      if (_roleFilter != null && u.account.role != _roleFilter) return false;
      if (q.isEmpty) return true;
      return u.account.username.toLowerCase().contains(q) ||
          u.account.profile.displayName.toLowerCase().contains(q) ||
          u.account.profile.phoneNumber.toLowerCase().contains(q) ||
          u.account.profile.city.toLowerCase().contains(q);
    }).toList();
  }

  Future<void> _openUserDetails(AdminUserSummary user) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(user.account.profile.displayName),
        content: SizedBox(
          width: 480,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('اسم المستخدم: ${user.account.username}'),
                Text('الدور: ${user.account.role.arabicLabel}'),
                Text(
                    'المدينة: ${user.account.profile.city.isEmpty ? '—' : user.account.profile.city}'),
                Text(
                    'الهاتف: ${user.account.profile.phoneNumber.isEmpty ? '—' : user.account.profile.phoneNumber}'),
                Text(
                  'تاريخ الإنشاء: ${ReminderCalculator.formatArabicDate(user.account.createdAt)}',
                ),
                const SizedBox(height: 12),
                Text(
                  'السيارات المسجلة (${user.cars.length})',
                  style: Theme.of(ctx).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                ),
                const SizedBox(height: 6),
                if (user.cars.isEmpty)
                  const Text('لا توجد سيارات مسجلة لهذا الحساب.')
                else
                  ...user.cars.map(
                    (car) => ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.directions_car_outlined),
                      title: Text(car.carName),
                      subtitle: Text(
                        'العداد: ${ReminderCalculator.formatNumber(car.currentKm)} كم • اللوحة: ${car.plateNumber.isEmpty ? '—' : car.plateNumber}',
                      ),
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
      ),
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
                    hintText: 'بحث بالاسم، المستخدم، الهاتف...',
                    prefixIcon: Icon(Icons.search),
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  onChanged: (v) => setState(() => _search = v),
                ),
              ),
              FilterChip(
                label: const Text('الكل'),
                selected: _roleFilter == null,
                onSelected: (_) => setState(() => _roleFilter = null),
              ),
              ...AccountRole.values.map(
                (r) => FilterChip(
                  label: Text(r.arabicLabel),
                  selected: _roleFilter == r,
                  onSelected: (_) => setState(() => _roleFilter = r),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : list.isEmpty
                    ? const Center(child: Text('لا توجد حسابات مطابقة.'))
                    : ListView.separated(
                        itemCount: list.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 10),
                        itemBuilder: (context, index) {
                          final u = list[index];
                          final acc = u.account;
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
                                    child: Text(acc.profile.avatarInitial),
                                  ),
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Wrap(
                                          spacing: 8,
                                          crossAxisAlignment:
                                              WrapCrossAlignment.center,
                                          children: [
                                            Text(
                                              acc.profile.displayName,
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .titleMedium
                                                  ?.copyWith(
                                                    fontWeight: FontWeight.bold,
                                                  ),
                                            ),
                                            Chip(
                                              label: Text(acc.role.arabicLabel),
                                              visualDensity:
                                                  VisualDensity.compact,
                                            ),
                                            if (u.isSuspended)
                                              Chip(
                                                label: const Text('مجمّد'),
                                                backgroundColor:
                                                    colorScheme.errorContainer,
                                                visualDensity:
                                                    VisualDensity.compact,
                                              ),
                                          ],
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          '@${acc.username} • ${acc.profile.city.isEmpty ? 'بدون مدينة' : acc.profile.city} • السيارات: ${u.cars.length}',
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
                                    onPressed: () => _openUserDetails(u),
                                    child: const Text('التفاصيل'),
                                  ),
                                  if (_canSuspend) ...[
                                    const SizedBox(width: 8),
                                    FilledButton.tonal(
                                      onPressed: () async {
                                        await widget.repository
                                            .setUserSuspended(
                                          accountId: acc.id,
                                          suspended: !u.isSuspended,
                                          actor: widget.actor,
                                        );
                                        await _load();
                                      },
                                      child: Text(
                                        u.isSuspended ? 'فك التجميد' : 'تجميد',
                                      ),
                                    ),
                                  ],
                                  if (_canSuspend && !acc.isDemo) ...[
                                    const SizedBox(width: 4),
                                    IconButton(
                                      tooltip: 'كلمة مرور مؤقتة',
                                      onPressed: () =>
                                          showTemporaryPasswordDialog(
                                        context,
                                        username: acc.username,
                                        onSet: (pw) => widget.repository
                                            .setTemporaryPassword(
                                          accountId: acc.id,
                                          password: pw,
                                          actor: widget.actor,
                                        ),
                                      ),
                                      icon: const Icon(Icons.key_outlined),
                                    ),
                                  ],
                                  if (_canDelete && !acc.isDemo) ...[
                                    const SizedBox(width: 4),
                                    IconButton(
                                      tooltip: 'حذف الحساب',
                                      color: colorScheme.error,
                                      onPressed: () async {
                                        await widget.repository.deleteUser(
                                          accountId: acc.id,
                                          actor: widget.actor,
                                        );
                                        await _load();
                                      },
                                      icon: const Icon(Icons.delete_outline),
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
