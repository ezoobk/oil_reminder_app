import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../models/user_settings.dart';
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
    final colorScheme = Theme.of(context).colorScheme;
    final workshop = widget.workshop;

    return Scaffold(
      appBar: AppBar(
        title: const Text('ملف الورشة والإعدادات'),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          children: [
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
                        WorkshopLogoAvatar(workshop: workshop, radius: 34),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                workshop.shopName,
                                style: Theme.of(context)
                                    .textTheme
                                    .titleMedium
                                    ?.copyWith(fontWeight: FontWeight.bold),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'الحساب النشط: ${widget.currentAccount.profile.displayName} (@${widget.currentAccount.username})',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                              if (workshop.phoneNumber.isNotEmpty)
                                Text(
                                  'الهاتف: ${workshop.phoneNumber}',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              if (workshop.city.isNotEmpty ||
                                  workshop.address.isNotEmpty)
                                Text(
                                  [
                                    if (workshop.city.isNotEmpty) workshop.city,
                                    if (workshop.address.isNotEmpty)
                                      workshop.address,
                                  ].join(' • '),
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
                      ],
                    ),
                    if (_isOwner) ...[
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: _pickLogo,
                              icon: const Icon(Icons.image_outlined),
                              label: Text(
                                workshop.logoBase64.isEmpty
                                    ? 'تحميل اللوقو'
                                    : 'تغيير اللوقو',
                              ),
                            ),
                          ),
                          if (workshop.logoBase64.isNotEmpty) ...[
                            const SizedBox(width: 8),
                            IconButton(
                              tooltip: 'إزالة اللوقو',
                              onPressed: () => widget.onWorkshopUpdated(
                                workshop.copyWith(clearLogo: true),
                              ),
                              icon: const Icon(Icons.delete_outline),
                            ),
                          ],
                          const SizedBox(width: 8),
                          Expanded(
                            child: FilledButton.tonalIcon(
                              onPressed: _openEditWorkshopDialog,
                              icon: const Icon(Icons.edit_outlined),
                              label: const Text('تعديل البيانات'),
                            ),
                          ),
                        ],
                      ),
                    ],
                    if (workshop.hasLocation) ...[
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        onPressed: _openGoogleMaps,
                        icon: const Icon(Icons.location_on_outlined),
                        label: const Text('فتح موقع الورشة في Google Maps'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Icon(Icons.group_outlined,
                    size: 20, color: colorScheme.primary),
                const SizedBox(width: 8),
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
            const SizedBox(height: 8),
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
                      leading: CircleAvatar(
                        child: Text(
                          widget.staffAccounts[i].profile.avatarInitial,
                        ),
                      ),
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
                          : widget.staffAccounts[i].id ==
                                  widget.currentAccount.id
                              ? const Chip(label: Text('الحالي'))
                              : null,
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 16),
            Card(
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: BorderSide(color: colorScheme.outlineVariant),
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'مظهر التطبيق',
                      style: Theme.of(context).textTheme.bodyLarge,
                    ),
                    const SizedBox(height: 10),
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
                      onSelectionChanged: (selected) {
                        if (selected.isNotEmpty) {
                          widget.onThemePreferenceChanged(selected.first);
                        }
                      },
                    ),
                    const SizedBox(height: 14),
                    OutlinedButton.icon(
                      onPressed: _confirmLogout,
                      icon: const Icon(Icons.logout),
                      label: const Text('تسجيل الخروج / تبديل الحساب'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: colorScheme.error,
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
