import 'package:flutter/material.dart';
import '../config/feature_flags.dart';
import '../features/workshop/services/workshop_storage_service.dart';
import '../models/user_settings.dart';
import '../services/auth_repository.dart';
import '../services/remote_auth_service.dart';
import '../services/storage_service.dart';

enum _AuthMode { login, register }

class AuthScreen extends StatefulWidget {
  const AuthScreen({
    super.key,
    required this.onAuthenticated,
    this.storage,
  });

  final ValueChanged<UserAccount> onAuthenticated;
  final StorageService? storage;

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  late final StorageService _storage = widget.storage ?? StorageService();
  late final WorkshopStorageService _workshopStorage =
      WorkshopStorageService(storage: _storage);
  late final AuthRepository _auth = AuthRepository(
    storage: _storage,
    workshopStorage: _workshopStorage,
  );
  final _formKey = GlobalKey<FormState>();

  final _usernameCtrl = TextEditingController();
  final _displayNameCtrl = TextEditingController();
  final _shopNameCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _confirmPasswordCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _cityCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  final _mapsUrlCtrl = TextEditingController();

  AccountRole _portal = AccountRole.customer;
  _AuthMode _mode = _AuthMode.login;
  bool _obscurePassword = true;
  bool _submitting = false;
  String? _errorMessage;
  List<UserAccount> _savedAccounts = const [];

  @override
  void initState() {
    super.initState();
    _loadSavedAccounts();
  }

  @override
  void dispose() {
    _usernameCtrl.dispose();
    _displayNameCtrl.dispose();
    _shopNameCtrl.dispose();
    _passwordCtrl.dispose();
    _confirmPasswordCtrl.dispose();
    _phoneCtrl.dispose();
    _cityCtrl.dispose();
    _addressCtrl.dispose();
    _mapsUrlCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadSavedAccounts() async {
    final accounts = await _storage.loadAccounts();
    if (!mounted) return;
    setState(() => _savedAccounts = accounts);
  }

  Future<void> _submit() async {
    if (_submitting) return;
    setState(() => _errorMessage = null);
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _submitting = true);
    try {
      final AuthResult result;
      if (_mode == _AuthMode.login) {
        result = await _auth.login(
          username: _usernameCtrl.text,
          password: _passwordCtrl.text,
          expectedRole: _portal,
        );
      } else if (_portal == AccountRole.workshop) {
        result = await _auth.registerWorkshop(
          shopName: _shopNameCtrl.text,
          ownerName: _displayNameCtrl.text,
          username: _usernameCtrl.text,
          password: _passwordCtrl.text,
          phoneNumber: _phoneCtrl.text,
          city: _cityCtrl.text,
          address: _addressCtrl.text,
          googleMapsUrl: _mapsUrlCtrl.text,
        );
      } else {
        result = await _auth.registerCustomer(
          username: _usernameCtrl.text,
          displayName: _displayNameCtrl.text,
          password: _passwordCtrl.text,
          phoneNumber: _phoneCtrl.text,
          city: _cityCtrl.text,
        );
      }

      if (!mounted) return;
      if (result.isSuccess) {
        widget.onAuthenticated(result.account!);
      } else {
        setState(() {
          _errorMessage = result.error ?? 'تعذر إتمام العملية';
          _submitting = false;
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'حدث خطأ غير متوقع، حاول مرة أخرى';
        _submitting = false;
      });
    }
  }

  Future<void> _loginWithDemo() async {
    if (_submitting) return;
    setState(() {
      _errorMessage = null;
      _submitting = true;
    });
    try {
      final result = _portal == AccountRole.workshop
          ? await _storage.loginWithDemoWorkshop()
          : await _storage.loginWithDemo();
      if (!mounted) return;
      if (result.isSuccess) {
        widget.onAuthenticated(result.account!);
      } else {
        setState(() {
          _errorMessage = result.error ?? 'تعذر تسجيل الدخول بالحساب التجريبي';
          _submitting = false;
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'تعذر تسجيل الدخول بالحساب التجريبي';
        _submitting = false;
      });
    }
  }

  void _switchPortal(AccountRole portal) {
    if (_portal == portal) return;
    setState(() {
      _portal = portal;
      _errorMessage = null;
      _usernameCtrl.clear();
      _passwordCtrl.clear();
      _confirmPasswordCtrl.clear();
    });
  }

  void _switchMode(_AuthMode mode) {
    if (_mode == mode) return;
    setState(() {
      _mode = mode;
      _errorMessage = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final isRegister = _mode == _AuthMode.register;
    final isWorkshop = _portal == AccountRole.workshop;
    final portalSavedAccounts = _savedAccounts
        .where((acc) => acc.role == _portal)
        .toList();

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  CircleAvatar(
                    radius: 34,
                    backgroundColor: isWorkshop
                        ? colorScheme.tertiaryContainer
                        : colorScheme.primaryContainer,
                    foregroundColor: isWorkshop
                        ? colorScheme.onTertiaryContainer
                        : colorScheme.onPrimaryContainer,
                    child: Icon(
                      isWorkshop
                          ? Icons.build_circle_outlined
                          : Icons.directions_car_filled,
                      size: 34,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    isWorkshop ? 'بوابة الورش ومراكز الزيوت' : 'منبه تغيير الزيت',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    isWorkshop
                        ? 'بوابة مستقلة لإدارة تغييرات الزيوت، مسح كود السيارة، ونظام الولاء'
                        : 'سجّل الدخول أو أنشئ حساباً لإدارة سياراتك وتنبيهاتك',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                  ),
                  const SizedBox(height: 16),
                  if (FeatureFlags.enableWorkshopPortal)
                  SegmentedButton<AccountRole>(
                    segments: const [
                      ButtonSegment(
                        value: AccountRole.customer,
                        icon: Icon(Icons.directions_car_outlined),
                        label: Text('أصحاب السيارات'),
                      ),
                      ButtonSegment(
                        value: AccountRole.workshop,
                        icon: Icon(Icons.storefront_outlined),
                        label: Text('الورش ومراكز الزيوت'),
                      ),
                    ],
                    selected: {_portal},
                    onSelectionChanged: (selected) {
                      if (selected.isNotEmpty) {
                        _switchPortal(selected.first);
                      }
                    },
                  ),
                  const SizedBox(height: 12),
                  SegmentedButton<_AuthMode>(
                    segments: [
                      const ButtonSegment(
                        value: _AuthMode.login,
                        icon: Icon(Icons.login),
                        label: Text('تسجيل الدخول'),
                      ),
                      ButtonSegment(
                        value: _AuthMode.register,
                        icon: const Icon(Icons.person_add_outlined),
                        label: Text(
                          isWorkshop ? 'تسجيل ورشة جديدة' : 'حساب جديد',
                        ),
                      ),
                    ],
                    selected: {_mode},
                    onSelectionChanged: (selected) {
                      if (selected.isNotEmpty) {
                        _switchMode(selected.first);
                      }
                    },
                  ),
                  const SizedBox(height: 16),
                  Card(
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                      side: BorderSide(color: colorScheme.outlineVariant),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Form(
                        key: _formKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (_errorMessage != null) ...[
                              Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: colorScheme.errorContainer,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      Icons.error_outline,
                                      color: colorScheme.onErrorContainer,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        _errorMessage!,
                                        style: TextStyle(
                                          color: colorScheme.onErrorContainer,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 14),
                            ],
                            if (isRegister && isWorkshop) ...[
                              TextFormField(
                                controller: _shopNameCtrl,
                                textInputAction: TextInputAction.next,
                                decoration: const InputDecoration(
                                  labelText: 'اسم الورشة / محل الزيوت *',
                                  hintText: 'مثال: مركز النخبة للزيوت',
                                  prefixIcon: Icon(Icons.store_outlined),
                                  border: OutlineInputBorder(),
                                ),
                                validator: (value) {
                                  if (isRegister &&
                                      isWorkshop &&
                                      (value == null || value.trim().isEmpty)) {
                                    return 'أدخل اسم الورشة أو محل الزيوت';
                                  }
                                  return null;
                                },
                              ),
                              const SizedBox(height: 14),
                            ],
                            TextFormField(
                              controller: _usernameCtrl,
                              textInputAction: TextInputAction.next,
                              decoration: InputDecoration(
                                labelText: 'اسم المستخدم *',
                                hintText: isWorkshop
                                    ? 'مثال: elite_oil'
                                    : 'مثال: ahmed99',
                                prefixIcon: const Icon(Icons.alternate_email),
                                border: const OutlineInputBorder(),
                              ),
                              validator: (value) {
                                final normalized =
                                    UserAccount.normalizeUsername(value ?? '');
                                if (normalized.isEmpty) {
                                  return 'أدخل اسم المستخدم';
                                }
                                if (isRegister && _auth.isRemote) {
                                  return RemoteAuthService.instance
                                      .validateUsername(normalized);
                                }
                                if (isRegister &&
                                    (normalized.length < 3 ||
                                        normalized.contains(RegExp(r'\s')))) {
                                  return '3 أحرف على الأقل وبدون مسافات';
                                }
                                return null;
                              },
                            ),
                            if (!isRegister && portalSavedAccounts.isNotEmpty) ...[
                              const SizedBox(height: 10),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: portalSavedAccounts.map((acc) {
                                  return ActionChip(
                                    avatar: Icon(
                                      acc.isWorkshop
                                          ? Icons.store_outlined
                                          : Icons.person_outline,
                                      size: 16,
                                    ),
                                    label: Text('@${acc.username}'),
                                    onPressed: () {
                                      setState(() {
                                        _usernameCtrl.text = acc.username;
                                        if (acc.isDemo &&
                                            FeatureFlags.enableDemoShortcuts) {
                                          _passwordCtrl.text =
                                              acc.isWorkshop
                                                  ? UserAccount
                                                      .demoWorkshopPassword
                                                  : UserAccount.demoPassword;
                                        } else {
                                          _passwordCtrl.clear();
                                        }
                                        _errorMessage = null;
                                      });
                                    },
                                  );
                                }).toList(),
                              ),
                            ],
                            if (isRegister) ...[
                              const SizedBox(height: 14),
                              TextFormField(
                                controller: _displayNameCtrl,
                                textInputAction: TextInputAction.next,
                                decoration: InputDecoration(
                                  labelText: isWorkshop
                                      ? 'اسم المسؤول / المدير *'
                                      : 'الاسم الكامل *',
                                  hintText: 'مثال: أحمد محمد',
                                  prefixIcon: const Icon(Icons.person_outline),
                                  border: const OutlineInputBorder(),
                                ),
                                validator: (value) {
                                  if (isRegister &&
                                      (value == null || value.trim().isEmpty)) {
                                    return isWorkshop
                                        ? 'أدخل اسم المسؤول'
                                        : 'أدخل الاسم الكامل';
                                  }
                                  return null;
                                },
                              ),
                            ],
                            const SizedBox(height: 14),
                            TextFormField(
                              controller: _passwordCtrl,
                              obscureText: _obscurePassword,
                              textInputAction: isRegister
                                  ? TextInputAction.next
                                  : TextInputAction.done,
                              onFieldSubmitted: (_) {
                                if (!isRegister) _submit();
                              },
                              decoration: InputDecoration(
                                labelText: 'كلمة المرور *',
                                prefixIcon: const Icon(Icons.lock_outline),
                                border: const OutlineInputBorder(),
                                suffixIcon: IconButton(
                                  tooltip: _obscurePassword
                                      ? 'إظهار كلمة المرور'
                                      : 'إخفاء كلمة المرور',
                                  icon: Icon(
                                    _obscurePassword
                                        ? Icons.visibility_outlined
                                        : Icons.visibility_off_outlined,
                                  ),
                                  onPressed: () => setState(
                                    () => _obscurePassword = !_obscurePassword,
                                  ),
                                ),
                              ),
                              validator: (value) {
                                final pwd = value ?? '';
                                if (pwd.isEmpty) {
                                  return 'أدخل كلمة المرور';
                                }
                                if (isRegister && pwd.length < 6) {
                                  return '6 أحرف على الأقل';
                                }
                                return null;
                              },
                            ),
                            if (isRegister) ...[
                              const SizedBox(height: 14),
                              TextFormField(
                                controller: _confirmPasswordCtrl,
                                obscureText: _obscurePassword,
                                textInputAction: TextInputAction.next,
                                decoration: const InputDecoration(
                                  labelText: 'تأكيد كلمة المرور *',
                                  prefixIcon: Icon(Icons.lock_reset_outlined),
                                  border: OutlineInputBorder(),
                                ),
                                validator: (value) {
                                  if (isRegister &&
                                      value != _passwordCtrl.text) {
                                    return 'كلمة المرور غير متطابقة';
                                  }
                                  return null;
                                },
                              ),
                              const SizedBox(height: 14),
                              Row(
                                children: [
                                  Expanded(
                                    child: TextFormField(
                                      controller: _phoneCtrl,
                                      keyboardType: TextInputType.phone,
                                      decoration: const InputDecoration(
                                        labelText: 'الجوال (اختياري)',
                                        border: OutlineInputBorder(),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: TextFormField(
                                      controller: _cityCtrl,
                                      decoration: const InputDecoration(
                                        labelText: 'المدينة (اختياري)',
                                        border: OutlineInputBorder(),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              if (isWorkshop) ...[
                                const SizedBox(height: 14),
                                TextFormField(
                                  controller: _addressCtrl,
                                  decoration: const InputDecoration(
                                    labelText: 'عنوان الورشة (اختياري)',
                                    prefixIcon: Icon(Icons.place_outlined),
                                    border: OutlineInputBorder(),
                                  ),
                                ),
                                const SizedBox(height: 14),
                                TextFormField(
                                  controller: _mapsUrlCtrl,
                                  textDirection: TextDirection.ltr,
                                  decoration: const InputDecoration(
                                    labelText: 'رابط موقع Google Maps (اختياري)',
                                    hintText: 'https://maps.google.com/?q=...',
                                    prefixIcon: Icon(Icons.map_outlined),
                                    border: OutlineInputBorder(),
                                  ),
                                ),
                              ],
                            ],
                            const SizedBox(height: 18),
                            FilledButton.icon(
                              onPressed: _submitting ? null : _submit,
                              icon: _submitting
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : Icon(
                                      isRegister
                                          ? Icons.person_add_alt_1
                                          : Icons.login,
                                    ),
                              label: Text(
                                isRegister
                                    ? (isWorkshop
                                        ? 'إنشاء حساب الورشة والدخول'
                                        : 'إنشاء الحساب والدخول')
                                    : 'تسجيل الدخول',
                              ),
                              style: FilledButton.styleFrom(
                                minimumSize: const Size.fromHeight(48),
                              ),
                            ),
                            if (!isRegister &&
                                FeatureFlags.enableDemoShortcuts) ...[
                              const SizedBox(height: 10),
                              OutlinedButton.icon(
                                onPressed: _submitting ? null : _loginWithDemo,
                                icon: const Icon(Icons.play_circle_outline),
                                label: Text(
                                  isWorkshop
                                      ? 'الدخول بحساب الورشة التجريبي'
                                      : 'الدخول بالحساب التجريبي',
                                ),
                                style: OutlinedButton.styleFrom(
                                  minimumSize: const Size.fromHeight(46),
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                isWorkshop
                                    ? 'حساب الورشة التجريبي: workshop_demo • كلمة المرور: demo\nللموظفين: استخدم بيانات حسابك الفرعي للدخول.'
                                    : 'الحساب التجريبي: demo • كلمة المرور: demo',
                                textAlign: TextAlign.center,
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(
                                      color: colorScheme.onSurfaceVariant,
                                    ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
