import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import '../services/remote_auth_service.dart';
import '../services/phone_number.dart';
import '../widgets/change_password_dialog.dart';
import '../widgets/delete_account_dialog.dart';
import '../config/app_info.dart';
import '../theme/addad_theme.dart';
import '../models/user_settings.dart';
import '../services/reminder_calculator.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.profile,
    this.username = '',
    required this.onProfileChanged,
    this.onLogout,
    this.onAccountDeleted,
    this.onOpenSharedVehicles,
  });

  final UserProfile profile;
  final String username;
  final ValueChanged<UserProfile> onProfileChanged;
  final VoidCallback? onLogout;

  /// Called once the account was deleted on the server.
  final VoidCallback? onAccountDeleted;

  /// «مركبات مشتركة معي» (accounts on the server).
  final VoidCallback? onOpenSharedVehicles;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  Future<void> _openEditProfileDialog() async {
    final nameCtrl = TextEditingController(text: widget.profile.displayName);
    final phoneCtrl = TextEditingController(
        text: PhoneNumber.local(widget.profile.phoneNumber));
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
                    inputFormatters: PhoneNumber.inputFormatters,
                    textDirection: TextDirection.ltr,
                    decoration: const InputDecoration(
                      labelText: 'رقم الجوال *',
                      hintText: '0912345678',
                      prefixIcon: Icon(Icons.phone_outlined),
                      border: OutlineInputBorder(),
                    ),
                    validator: PhoneNumber.validate,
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

    if (saved == null) return;
    // On the server first: it refuses a number another account uses.
    final remote = RemoteAuthService.instance;
    if (remote.hasSession) {
      final error = await remote.updateProfile(
        displayName: saved.displayName,
        phone: saved.phoneNumber,
        city: saved.city,
      );
      if (error != null) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error), behavior: SnackBarBehavior.floating),
        );
        return;
      }
    }
    widget.onProfileChanged(saved);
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
    final theme = Theme.of(context);
    final profile = widget.profile;
    final muted = theme.colorScheme.onSurfaceVariant;
    final card = theme.brightness == Brightness.light
        ? Colors.white
        : theme.colorScheme.surfaceContainerHigh;
    final divider = Divider(height: 1, color: theme.colorScheme.outlineVariant);

    Widget section({required Widget child, EdgeInsets? padding}) => Container(
          padding: padding ??
              const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          decoration: BoxDecoration(
            color: card,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: theme.colorScheme.outlineVariant),
          ),
          child: child,
        );

    Widget row({
      required String title,
      required String subtitle,
      required Widget trailing,
      VoidCallback? onTap,
    }) =>
        InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 64),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      Text(subtitle,
                          style: TextStyle(fontSize: 12, color: muted)),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                trailing,
              ],
            ),
          ),
        );

    final details = [
      if (profile.city.isNotEmpty) profile.city,
      if (profile.phoneNumber.isNotEmpty) profile.phoneNumber,
      if (profile.email.isNotEmpty) profile.email,
    ].join(' · ');

    return Scaffold(
      appBar: AppBar(title: const Text('الإعدادات')),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AddadColors.petrol,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 56,
                        height: 56,
                        alignment: Alignment.center,
                        decoration: const BoxDecoration(
                          color: AddadColors.gold,
                          shape: BoxShape.circle,
                        ),
                        child: Text(
                          profile.avatarInitial,
                          style: const TextStyle(
                            color: AddadColors.petrol,
                            fontSize: 24,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              profile.displayName,
                              style: const TextStyle(
                                color: AddadColors.surface,
                                fontSize: 17,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            if (widget.username.trim().isNotEmpty)
                              Text(
                                '@${widget.username.trim()}',
                                textDirection: TextDirection.ltr,
                                style: const TextStyle(
                                  color: Color(0xFF9FB8B6),
                                  fontSize: 13,
                                ),
                              ),
                            Text(
                              details.isNotEmpty
                                  ? details
                                  : 'أضف مدينتك ورقم جوالك من «تعديل بيانات الحساب»',
                              style: const TextStyle(
                                color: Color(0xFFC9D8D6),
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  OutlinedButton.icon(
                    onPressed: _openEditProfileDialog,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AddadColors.surface,
                      side: const BorderSide(color: Color(0x47F3F6F5)),
                      minimumSize: const Size.fromHeight(44),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: const Icon(Icons.edit_outlined, size: 20),
                    label: const Text('تعديل بيانات الحساب'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            section(
              child: Column(
                children: [
                  row(
                    title: 'الإشعارات',
                    subtitle: kIsWeb
                        ? 'تعمل في تطبيق Android. على الويب أضف الموعد للتقويم من الرئيسية'
                        : 'مواعيد الزيت والوثائق والمنبهات',
                    onTap: () => widget.onProfileChanged(
                      profile.copyWith(
                        notificationsEnabled: !profile.notificationsEnabled,
                      ),
                    ),
                    trailing: Switch(
                      value: profile.notificationsEnabled,
                      onChanged: (enabled) => widget.onProfileChanged(
                        profile.copyWith(notificationsEnabled: enabled),
                      ),
                    ),
                  ),
                  divider,
                  row(
                    title: 'وقت التنبيه الافتراضي',
                    subtitle: 'لكل سيارة جديدة',
                    onTap: _pickDefaultTime,
                    trailing: OutlinedButton(
                      onPressed: _pickDefaultTime,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: theme.colorScheme.onSurface,
                        side:
                            BorderSide(color: theme.colorScheme.outlineVariant),
                        minimumSize: const Size(0, 40),
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      child: Text(
                        ReminderCalculator.formatTime(
                          profile.defaultReminderHour,
                          profile.defaultReminderMinute,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            section(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'المظهر',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
                  ),
                  const SizedBox(height: 8),
                  _Segmented<AppThemePreference>(
                    label: 'المظهر',
                    values: AppThemePreference.values,
                    selected: profile.themePreference,
                    labelOf: (p) => p.arabicLabel,
                    onChanged: (p) => widget.onProfileChanged(
                      profile.copyWith(themePreference: p),
                    ),
                  ),
                ],
              ),
            ),
            // Accounts on the server only; local demo accounts have no password
            // to change here.
            if (RemoteAuthService.instance.hasSession) ...[
              if (widget.onOpenSharedVehicles != null) ...[
                const SizedBox(height: 14),
                section(
                  child: row(
                    title: 'مركبات مشتركة معي',
                    subtitle: 'سيارات شركة أو أسطول تحدّث عدادها ومصاريفها',
                    onTap: widget.onOpenSharedVehicles,
                    trailing: Icon(
                      Icons.chevron_left,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 14),
              section(
                child: row(
                  title: 'كلمة المرور',
                  subtitle: 'لحسابك على عدّاد',
                  onTap: () => showChangePasswordDialog(
                    context,
                    username: widget.username,
                  ),
                  trailing: Icon(
                    Icons.chevron_left,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              if (widget.onAccountDeleted != null)
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton(
                    style: TextButton.styleFrom(
                      foregroundColor: AddadColors.statusLate,
                    ),
                    onPressed: () async {
                      final deleted = await showDeleteAccountDialog(
                        context,
                        username: widget.username,
                      );
                      if (deleted) widget.onAccountDeleted!();
                    },
                    child: const Text('حذف الحساب'),
                  ),
                ),
            ],
            if (widget.onLogout != null) ...[
              const SizedBox(height: 14),
              OutlinedButton.icon(
                onPressed: _confirmLogout,
                style: OutlinedButton.styleFrom(
                  backgroundColor: card,
                  foregroundColor: const Color(0xFF9C1F18),
                  side: BorderSide(color: theme.colorScheme.outlineVariant),
                  minimumSize: const Size.fromHeight(52),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                icon: const Icon(Icons.logout, size: 20),
                label: const Text(
                  'تسجيل الخروج / تبديل الحساب',
                  style: TextStyle(fontSize: 15),
                ),
              ),
            ],
            const SizedBox(height: 14),
            Text(
              'عدّاد · الإصدار $kAppVersion',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: muted),
            ),
          ],
        ),
      ),
    );
  }
}

/// Track-style segmented control from the design (المظهر).
class _Segmented<T> extends StatelessWidget {
  const _Segmented({
    required this.label,
    required this.values,
    required this.selected,
    required this.labelOf,
    required this.onChanged,
  });

  final String label;
  final List<T> values;
  final T selected;
  final String Function(T) labelOf;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final light = theme.brightness == Brightness.light;
    return Semantics(
      label: label,
      container: true,
      child: Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: light
              ? const Color(0xFFE3EAE8)
              : theme.colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            for (final v in values)
              Expanded(
                child: Semantics(
                  selected: v == selected,
                  inMutuallyExclusiveGroup: true,
                  button: true,
                  child: GestureDetector(
                    onTap: () => onChanged(v),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      height: 40,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: v == selected
                            ? (light ? Colors.white : theme.colorScheme.surface)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(9),
                        boxShadow: v == selected
                            ? const [
                                BoxShadow(
                                  color: Color(0x1F0E3B43),
                                  offset: Offset(0, 1),
                                  blurRadius: 2,
                                ),
                              ]
                            : null,
                      ),
                      child: Text(
                        labelOf(v),
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight:
                              v == selected ? FontWeight.w600 : FontWeight.w400,
                          color: v == selected
                              ? theme.colorScheme.primary
                              : theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
