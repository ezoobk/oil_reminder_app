import 'package:flutter/material.dart';
import '../models/user_settings.dart';
import '../services/reminder_calculator.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.profile,
    this.username = '',
    required this.onProfileChanged,
    this.onLogout,
  });

  final UserProfile profile;
  final String username;
  final ValueChanged<UserProfile> onProfileChanged;
  final VoidCallback? onLogout;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  Future<void> _openEditProfileDialog() async {
    final nameCtrl = TextEditingController(text: widget.profile.displayName);
    final phoneCtrl = TextEditingController(text: widget.profile.phoneNumber);
    final emailCtrl = TextEditingController(text: widget.profile.email);
    final cityCtrl = TextEditingController(text: widget.profile.city);
    final formKey = GlobalKey<FormState>();

    final saved = await showDialog<UserProfile>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('تخصيص بيانات الحساب'),
          content: SingleChildScrollView(
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'الاسم *',
                      prefixIcon: Icon(Icons.person_outline),
                      border: OutlineInputBorder(),
                    ),
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) {
                        return 'يرجى إدخال الاسم';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: phoneCtrl,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(
                      labelText: 'رقم الجوال (اختياري)',
                      prefixIcon: Icon(Icons.phone_outlined),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: emailCtrl,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(
                      labelText: 'البريد الإلكتروني (اختياري)',
                      prefixIcon: Icon(Icons.email_outlined),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: cityCtrl,
                    decoration: const InputDecoration(
                      labelText: 'المدينة (اختياري)',
                      prefixIcon: Icon(Icons.location_city_outlined),
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () {
                if (!(formKey.currentState?.validate() ?? false)) return;
                Navigator.of(context).pop(
                  widget.profile.copyWith(
                    displayName: nameCtrl.text.trim(),
                    phoneNumber: phoneCtrl.text.trim(),
                    email: emailCtrl.text.trim(),
                    city: cityCtrl.text.trim(),
                  ),
                );
              },
              child: const Text('حفظ'),
            ),
          ],
        );
      },
    );

    if (saved != null) {
      widget.onProfileChanged(saved);
    }
  }

  Future<void> _pickDefaultTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: widget.profile.defaultReminderHour,
        minute: widget.profile.defaultReminderMinute,
      ),
    );
    if (picked != null) {
      widget.onProfileChanged(
        widget.profile.copyWith(
          defaultReminderHour: picked.hour,
          defaultReminderMinute: picked.minute,
        ),
      );
    }
  }

  Future<void> _confirmLogout() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('تسجيل الخروج'),
        content: const Text(
          'هل تريد تسجيل الخروج والعودة إلى صفحة تسجيل الدخول؟ تبقى بيانات هذا الحساب محفوظة.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('تسجيل الخروج'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      widget.onLogout?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final profile = widget.profile;

    final accountDetails = [
      if (profile.phoneNumber.isNotEmpty) profile.phoneNumber,
      if (profile.email.isNotEmpty) profile.email,
      if (profile.city.isNotEmpty) profile.city,
    ].join(' • ');

    return Scaffold(
      appBar: AppBar(
        title: const Text('الإعدادات'),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          children: [
            const _SettingsSectionHeader(
              icon: Icons.account_circle_outlined,
              title: 'حساب المستخدم',
            ),
            const SizedBox(height: 10),
            Card(
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: BorderSide(color: colorScheme.outlineVariant),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        CircleAvatar(
                          radius: 26,
                          backgroundColor: colorScheme.primaryContainer,
                          foregroundColor: colorScheme.onPrimaryContainer,
                          child: Text(
                            profile.avatarInitial,
                            style: Theme.of(context)
                                .textTheme
                                .titleLarge
                                ?.copyWith(fontWeight: FontWeight.bold),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                profile.displayName,
                                style: Theme.of(context)
                                    .textTheme
                                    .titleMedium
                                    ?.copyWith(fontWeight: FontWeight.bold),
                              ),
                              if (widget.username.trim().isNotEmpty) ...[
                                const SizedBox(height: 2),
                                Text(
                                  '@${widget.username.trim()}',
                                  textDirection: TextDirection.ltr,
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodySmall
                                      ?.copyWith(
                                        color: colorScheme.primary,
                                        fontWeight: FontWeight.w600,
                                      ),
                                ),
                              ],
                              const SizedBox(height: 2),
                              Text(
                                accountDetails.isNotEmpty
                                    ? accountDetails
                                    : 'أضف رقم الجوال أو البريد أو المدينة لتخصيص حسابك',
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
                        IconButton(
                          tooltip: 'تعديل الحساب',
                          onPressed: _openEditProfileDialog,
                          icon: const Icon(Icons.edit_outlined),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: _openEditProfileDialog,
                      icon: const Icon(Icons.manage_accounts_outlined),
                      label: const Text('تخصيص بيانات الحساب'),
                    ),
                    if (widget.onLogout != null) ...[
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: _confirmLogout,
                        icon: const Icon(Icons.logout),
                        label: const Text('تسجيل الخروج / تبديل الحساب'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: colorScheme.error,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Card(
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: BorderSide(color: colorScheme.outlineVariant),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SwitchListTile(
                      secondary: const Icon(Icons.notifications_active_outlined),
                      title: const Text('تفعيل إشعارات التطبيق'),
                      subtitle: const Text(
                        'تشغيل أو إيقاف جدولة جميع التنبيهات والتذكيرات',
                      ),
                      value: profile.notificationsEnabled,
                      onChanged: (enabled) {
                        widget.onProfileChanged(
                          profile.copyWith(notificationsEnabled: enabled),
                        );
                      },
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.alarm_outlined),
                      title: const Text('وقت التنبيه الافتراضي'),
                      subtitle: Text(
                        ReminderCalculator.formatTime(
                          profile.defaultReminderHour,
                          profile.defaultReminderMinute,
                        ),
                      ),
                      trailing: const Text('تعديل'),
                      onTap: _pickDefaultTime,
                    ),
                    const Divider(height: 1),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.palette_outlined, size: 22),
                              const SizedBox(width: 12),
                              Text(
                                'مظهر التطبيق',
                                style: Theme.of(context).textTheme.bodyLarge,
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          SizedBox(
                            width: double.infinity,
                            child: SegmentedButton<AppThemePreference>(
                              segments: AppThemePreference.values
                                  .map(
                                    (pref) => ButtonSegment(
                                      value: pref,
                                      label: Text(pref.arabicLabel),
                                    ),
                                  )
                                  .toList(),
                              selected: {profile.themePreference},
                              onSelectionChanged: (selected) {
                                if (selected.isNotEmpty) {
                                  widget.onProfileChanged(
                                    profile.copyWith(
                                      themePreference: selected.first,
                                    ),
                                  );
                                }
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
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

class _SettingsSectionHeader extends StatelessWidget {
  const _SettingsSectionHeader({required this.icon, required this.title});

  final IconData icon;
  final String title;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        Icon(icon, size: 20, color: colorScheme.primary),
        const SizedBox(width: 8),
        Text(
          title,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
                color: colorScheme.primary,
              ),
        ),
      ],
    );
  }
}
