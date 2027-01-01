import 'dart:convert';
import 'package:flutter/material.dart';
import 'workshop_poster_screen.dart';
import '../../../theme/addad_theme.dart';
import '../../../config/feature_flags.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../models/user_settings.dart';
import '../../../services/reminder_calculator.dart';
import '../../../widgets/change_password_dialog.dart';
import '../../../widgets/delete_account_dialog.dart';
import '../models/workshop_models.dart';
import '../services/workshop_storage_service.dart';
import '../widgets/workshop_logo_avatar.dart';

class WorkshopProfileScreen extends StatefulWidget {
  const WorkshopProfileScreen({
    super.key,
    required this.workshop,
    required this.currentAccount,
    required this.staffAccounts,
    required this.storage,
    required this.themePreference,
    required this.onWorkshopUpdated,
    required this.onStaffChanged,
    required this.onThemePreferenceChanged,
    required this.onLogout,
    this.rules = const [],
    this.onServer = false,
    this.subscription,
    this.onAccountDeleted,
  });

  final WorkshopProfile workshop;
  final UserAccount currentAccount;
  final List<UserAccount> staffAccounts;
  final WorkshopStorageService storage;
  final AppThemePreference themePreference;
  final ValueChanged<WorkshopProfile> onWorkshopUpdated;
  final VoidCallback onStaffChanged;
  final ValueChanged<AppThemePreference> onThemePreferenceChanged;
  final VoidCallback onLogout;

  /// For the poster's loyalty offer.
  final List<LoyaltyRule> rules;

  /// Signed in on the server: shows the subscription and password rows.
  final bool onServer;

  /// The admin-recorded subscription; null when none (or not read).
  final ShopSubscription? subscription;

  /// Called once the workshop account was deleted on the server.
  final VoidCallback? onAccountDeleted;

  @override
  State<WorkshopProfileScreen> createState() => _WorkshopProfileScreenState();
}

class _WorkshopProfileScreenState extends State<WorkshopProfileScreen> {
  final ImagePicker _picker = ImagePicker();

  bool get _isOwner => widget.currentAccount.isWorkshopOwner;

  Future<void> _pickLogo() async {
    if (!_isOwner) return;
    try {
      final file = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 512,
        maxHeight: 512,
        imageQuality: 80,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      final encoded = base64Encode(bytes);
      widget.onWorkshopUpdated(widget.workshop.copyWith(logoBase64: encoded));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تعذر تحميل الصورة من الجهاز'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _openEditWorkshopDialog() async {
    final nameCtrl = TextEditingController(text: widget.workshop.shopName);
    final ownerCtrl = TextEditingController(text: widget.workshop.ownerName);
    final phoneCtrl = TextEditingController(text: widget.workshop.phoneNumber);
    final cityCtrl = TextEditingController(text: widget.workshop.city);
    final addressCtrl = TextEditingController(text: widget.workshop.address);
    final hoursCtrl = TextEditingController(text: widget.workshop.workingHours);
    final mapsCtrl = TextEditingController(text: widget.workshop.googleMapsUrl);
    final latCtrl = TextEditingController(
      text: widget.workshop.latitude?.toString() ?? '',
    );
    final lngCtrl = TextEditingController(
      text: widget.workshop.longitude?.toString() ?? '',
    );
    final formKey = GlobalKey<FormState>();

    final saved = await showDialog<WorkshopProfile>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('بيانات الورشة والموقع'),
          content: SingleChildScrollView(
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'اسم الورشة / محل الزيوت *',
                      border: OutlineInputBorder(),
                    ),
                    validator: (v) => (v == null || v.trim().isEmpty)
                        ? 'يرجى إدخال اسم الورشة'
                        : null,
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: ownerCtrl,
                    decoration: const InputDecoration(
                      labelText: 'اسم المسؤول',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: phoneCtrl,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(
                      labelText: 'رقم الهاتف',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: cityCtrl,
                          decoration: const InputDecoration(
                            labelText: 'المدينة',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextFormField(
                          controller: hoursCtrl,
                          decoration: const InputDecoration(
                            labelText: 'ساعات العمل',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: addressCtrl,
                    decoration: const InputDecoration(
                      labelText: 'العنوان التفصيلي',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: mapsCtrl,
                    textDirection: TextDirection.ltr,
                    decoration: const InputDecoration(
                      labelText: 'رابط موقع Google Maps',
                      hintText: 'https://maps.google.com/?q=...',
                      prefixIcon: Icon(Icons.map_outlined),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: latCtrl,
                          textDirection: TextDirection.ltr,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                            signed: true,
                          ),
                          decoration: const InputDecoration(
                            labelText: 'خط العرض (Lat)',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextFormField(
                          controller: lngCtrl,
                          textDirection: TextDirection.ltr,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                            signed: true,
                          ),
                          decoration: const InputDecoration(
                            labelText: 'خط الطول (Lng)',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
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
                final lat = double.tryParse(latCtrl.text.trim());
                final lng = double.tryParse(lngCtrl.text.trim());
                Navigator.of(dialogContext).pop(
                  widget.workshop.copyWith(
                    shopName: nameCtrl.text.trim(),
                    ownerName: ownerCtrl.text.trim(),
                    phoneNumber: phoneCtrl.text.trim(),
                    city: cityCtrl.text.trim(),
                    address: addressCtrl.text.trim(),
                    workingHours: hoursCtrl.text.trim(),
                    googleMapsUrl: mapsCtrl.text.trim(),
                    latitude: lat,
                    clearLatitude: lat == null,
                    longitude: lng,
                    clearLongitude: lng == null,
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
      widget.onWorkshopUpdated(saved);
    }
  }

  Future<void> _openGoogleMaps() async {
    final url = widget.workshop.effectiveGoogleMapsUrl;
    if (url.isEmpty) return;
    final uri = Uri.tryParse(url);
    if (uri != null) {
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تعذر فتح رابط الخرائط'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  Future<void> _openAddStaffDialog() async {
    final usernameCtrl = TextEditingController();
    final nameCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final passwordCtrl = TextEditingController();
    var role = WorkshopStaffRole.staff;
    final formKey = GlobalKey<FormState>();
    String? dialogError;

    final created = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('إضافة حساب فرعي لموظف'),
              content: SingleChildScrollView(
                child: Form(
                  key: formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (dialogError != null) ...[
                        Text(
                          dialogError!,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                        const SizedBox(height: 8),
                      ],
                      TextFormField(
                        controller: nameCtrl,
                        decoration: const InputDecoration(
                          labelText: 'اسم الموظف *',
                          border: OutlineInputBorder(),
                        ),
                        validator: (v) => (v == null || v.trim().isEmpty)
                            ? 'أدخل اسم الموظف'
                            : null,
                      ),
                      const SizedBox(height: 10),
                      TextFormField(
                        controller: usernameCtrl,
                        textDirection: TextDirection.ltr,
                        decoration: const InputDecoration(
                          labelText: 'اسم المستخدم للدخول *',
                          border: OutlineInputBorder(),
                        ),
                        validator: (v) {
                          final norm = UserAccount.normalizeUsername(v ?? '');
                          if (norm.length < 3 || norm.contains(RegExp(r'\s'))) {
                            return '3 أحرف على الأقل وبدون مسافات';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 10),
                      TextFormField(
                        controller: passwordCtrl,
                        obscureText: true,
                        decoration: const InputDecoration(
                          labelText: 'كلمة المرور *',
                          border: OutlineInputBorder(),
                        ),
                        validator: (v) => (v == null || v.length < 4)
                            ? '4 أحرف على الأقل'
                            : null,
                      ),
                      const SizedBox(height: 10),
                      TextFormField(
                        controller: phoneCtrl,
                        keyboardType: TextInputType.phone,
                        decoration: const InputDecoration(
                          labelText: 'رقم الجوال (اختياري)',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 10),
                      DropdownButtonFormField<WorkshopStaffRole>(
                        initialValue: role,
                        decoration: const InputDecoration(
                          labelText: 'الصلاحية',
                          border: OutlineInputBorder(),
                        ),
                        items: WorkshopStaffRole.values
                            .map(
                              (r) => DropdownMenuItem(
                                value: r,
                                child: Text(r.arabicLabel),
                              ),
                            )
                            .toList(),
                        onChanged: (val) {
                          if (val != null) setDialogState(() => role = val);
                        },
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(false),
                  child: const Text('إلغاء'),
                ),
                FilledButton(
                  onPressed: () async {
                    if (!(formKey.currentState?.validate() ?? false)) return;
                    final res = await widget.storage.createStaffSubAccount(
                      workshopId: widget.workshop.id,
                      username: usernameCtrl.text,
                      displayName: nameCtrl.text,
                      password: passwordCtrl.text,
                      phoneNumber: phoneCtrl.text,
                      staffRole: role,
                    );
                    if (!dialogContext.mounted) return;
                    if (res.isSuccess) {
                      Navigator.of(dialogContext).pop(true);
                    } else {
                      setDialogState(() {
                        dialogError = res.error ?? 'تعذر إنشاء الحساب';
                      });
                    }
                  },
                  child: const Text('إنشاء الحساب'),
                ),
              ],
            );
          },
        );
      },
    );

    if (created == true) {
      widget.onStaffChanged();
    }
  }

  Future<void> _confirmLogout() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('تسجيل الخروج'),
        content: const Text('هل تريد تسجيل الخروج من حساب الورشة؟'),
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
      widget.onLogout();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final workshop = widget.workshop;
    final muted = colorScheme.onSurfaceVariant;
    final card = theme.brightness == Brightness.light
        ? Colors.white
        : colorScheme.surfaceContainerHigh;

    Widget section({required List<Widget> children}) => Container(
          margin: const EdgeInsets.only(bottom: 14),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          decoration: BoxDecoration(
            color: card,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: colorScheme.outlineVariant),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        );

    Widget row(String label, String value, {TextDirection? dir}) =>
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Row(
            children: [
              Text(label, style: TextStyle(fontSize: 13, color: muted)),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  value.isEmpty ? '—' : value,
                  textAlign: TextAlign.left,
                  textDirection: dir,
                  style: const TextStyle(fontSize: 14),
                ),
              ),
            ],
          ),
        );

    final divider = Divider(height: 1, color: colorScheme.outlineVariant);
    final place = [
      if (workshop.city.trim().isNotEmpty) workshop.city.trim(),
      if (workshop.address.trim().isNotEmpty) workshop.address.trim(),
    ].join(' · ');

    return Scaffold(
      appBar: AppBar(title: const Text('الورشة')),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Row(
                children: [
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      WorkshopLogoAvatar(workshop: workshop, radius: 32),
                      if (_isOwner)
                        PositionedDirectional(
                          end: -4,
                          bottom: -4,
                          child: Material(
                            color: AddadColors.gold,
                            shape: const CircleBorder(),
                            child: IconButton(
                              tooltip: workshop.logoBase64.isEmpty
                                  ? 'تحميل الشعار'
                                  : 'تغيير الشعار',
                              iconSize: 14,
                              constraints: const BoxConstraints.tightFor(
                                width: 26,
                                height: 26,
                              ),
                              padding: EdgeInsets.zero,
                              onPressed: _pickLogo,
                              icon: const Icon(
                                Icons.photo_camera_outlined,
                                color: AddadColors.petrol,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          workshop.shopName,
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: colorScheme.primary,
                          ),
                        ),
                        Text(
                          '@${widget.currentAccount.username}',
                          textDirection: TextDirection.ltr,
                          style: TextStyle(fontSize: 13, color: muted),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Container(
              margin: const EdgeInsets.only(bottom: 14),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AddadColors.petrol,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: QrImageView(
                      data: workshopPosterUrl(workshop.id),
                      size: 84,
                      padding: EdgeInsets.zero,
                      semanticsLabel: 'رمز QR للورشة',
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'رمز ورشتك لزبائنك',
                          style: TextStyle(
                            color: AddadColors.surface,
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        const Text(
                          'علّقه عند الاستقبال ليثبّت زبائنك «عدّاد».',
                          style: TextStyle(
                            color: Color(0xFFC9D8D6),
                            fontSize: 12,
                          ),
                        ),
                        const SizedBox(height: 8),
                        FilledButton(
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(0, 40),
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                          ),
                          onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => WorkshopPosterScreen(
                                workshop: workshop,
                                rules: widget.rules,
                              ),
                            ),
                          ),
                          child: const Text('طباعة الملصق'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            section(children: [
              SizedBox(
                height: 48,
                child: Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'بيانات الورشة',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (_isOwner)
                      TextButton(
                        onPressed: _openEditWorkshopDialog,
                        child: const Text('تعديل'),
                      ),
                  ],
                ),
              ),
              divider,
              row('الهاتف', workshop.phoneNumber.trim(),
                  dir: TextDirection.ltr),
              divider,
              row('العنوان', place),
              divider,
              row('ساعات العمل', workshop.workingHours.trim()),
              divider,
              InkWell(
                onTap: workshop.hasLocation ? _openGoogleMaps : null,
                child: row(
                  'الموقع على الخريطة',
                  workshop.hasLocation ? 'مضاف' : 'غير مضاف',
                ),
              ),
            ]),
            if (widget.onServer)
              section(children: [
                ..._subscriptionRows(row, divider),
                divider,
                InkWell(
                  onTap: () => showChangePasswordDialog(
                    context,
                    username: widget.currentAccount.username,
                  ),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: Row(
                      children: [
                        Text(
                          'كلمة المرور',
                          style: TextStyle(fontSize: 13, color: muted),
                        ),
                        const Spacer(),
                        Text(
                          'تغيير',
                          style: TextStyle(
                            fontSize: 13,
                            color: colorScheme.primary,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ]),
            if (widget.onServer && _isOwner && widget.onAccountDeleted != null)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: TextButton(
                    style: TextButton.styleFrom(
                      foregroundColor: AddadColors.statusLate,
                    ),
                    onPressed: () async {
                      final deleted = await showDeleteAccountDialog(
                        context,
                        username: widget.currentAccount.username,
                        workshopId: widget.workshop.id,
                      );
                      if (deleted) widget.onAccountDeleted!();
                    },
                    child: const Text('حذف حساب الورشة'),
                  ),
                ),
              ),
            if (FeatureFlags.enableStaffAccounts) _buildStaffSection(context),
            section(children: [
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'المظهر',
                      style:
                          TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
                    ),
                    const SizedBox(height: 8),
                    SegmentedButton<AppThemePreference>(
                      segments: AppThemePreference.values
                          .map(
                            (pref) => ButtonSegment(
                              value: pref,
                              label: Text(pref.arabicLabel),
                            ),
                          )
                          .toList(),
                      selected: {widget.themePreference},
                      showSelectedIcon: false,
                      onSelectionChanged: (selected) {
                        if (selected.isNotEmpty) {
                          widget.onThemePreferenceChanged(selected.first);
                        }
                      },
                    ),
                  ],
                ),
              ),
            ]),
            OutlinedButton.icon(
              onPressed: _confirmLogout,
              style: OutlinedButton.styleFrom(
                backgroundColor: card,
                foregroundColor: const Color(0xFF9C1F18),
                side: BorderSide(color: colorScheme.outlineVariant),
                minimumSize: const Size.fromHeight(52),
              ),
              icon: const Icon(Icons.logout, size: 20),
              label: const Text('تسجيل الخروج / تبديل الحساب'),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _subscriptionRows(
    Widget Function(String, String, {TextDirection? dir}) row,
    Widget divider,
  ) {
    final sub = widget.subscription;
    if (sub == null) {
      return [row('الاشتراك', 'لم يُسجَّل بعد. تواصل مع إدارة عدّاد')];
    }
    final status = sub.status();
    final (Color bg, Color fg) = switch (status) {
      ShopSubscriptionStatus.active => (
          AddadColors.statusGoodBg,
          AddadColors.statusGood
        ),
      ShopSubscriptionStatus.endingSoon => (
          AddadColors.statusSoonBg,
          AddadColors.statusSoonText
        ),
      _ => (AddadColors.statusLateBg, AddadColors.statusLate),
    };
    final left = sub.daysLeft();
    final ends = ReminderCalculator.formatArabicDate(sub.expiresOn);
    return [
      ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Row(
          children: [
            Text(
              'الاشتراك',
              style: TextStyle(
                fontSize: 13,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const Spacer(),
            Flexible(
              child: Text(
                sub.planName,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 14),
              ),
            ),
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                status.arabicLabel,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: fg,
                ),
              ),
            ),
          ],
        ),
      ),
      divider,
      row(
        left < 0 ? 'انتهى في' : 'ينتهي في',
        left >= 0 && left <= 30
            ? '$ends (${switch (left) {
                0 => 'اليوم',
                1 => 'غداً',
                2 => 'بعد يومين',
                <= 10 => 'بعد $left أيام',
                _ => 'بعد $left يوماً',
              }})'
            : ends,
      ),
    ];
  }

  Widget _buildStaffSection(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'الحسابات الفرعية للموظفين (${widget.staffAccounts.length})',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                ),
              ),
              if (_isOwner)
                TextButton.icon(
                  onPressed: _openAddStaffDialog,
                  icon: const Icon(Icons.person_add_alt_1, size: 18),
                  label: const Text('إضافة موظف'),
                ),
            ],
          ),
          Card(
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
              side: BorderSide(color: colorScheme.outlineVariant),
            ),
            child: Column(
              children: [
                for (int i = 0; i < widget.staffAccounts.length; i++) ...[
                  if (i > 0) const Divider(height: 1),
                  ListTile(
                    title: Text(widget.staffAccounts[i].profile.displayName),
                    subtitle: Text(
                      '@${widget.staffAccounts[i].username} • ${widget.staffAccounts[i].staffRole?.arabicLabel ?? 'موظف'}',
                    ),
                    trailing: _isOwner &&
                            widget.staffAccounts[i].id !=
                                widget.currentAccount.id
                        ? IconButton(
                            tooltip: 'حذف حساب الموظف',
                            icon: const Icon(Icons.delete_outline),
                            onPressed: () async {
                              await widget.storage.deleteStaffSubAccount(
                                widget.staffAccounts[i].id,
                              );
                              widget.onStaffChanged();
                            },
                          )
                        : null,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
