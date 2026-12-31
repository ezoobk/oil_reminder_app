import 'package:flutter/material.dart';
import '../services/phone_number.dart';
import '../theme/addad_theme.dart';
import '../widgets/addad_brand.dart';
import '../config/feature_flags.dart';
import '../features/workshop/services/workshop_storage_service.dart';
import '../models/user_settings.dart';
import '../services/auth_repository.dart';
import '../services/remote_auth_service.dart';
import '../services/username_input.dart';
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

  /// The last keystroke in the username field had Arabic letters or spaces.
  bool _usernameRejected = false;
  late final _usernameFormatter = UsernameInput.formatter((rejected) {
    if (rejected != _usernameRejected && mounted) {
      setState(() => _usernameRejected = rejected);
    }
  });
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
      } else if (_portal == AccountRole.fleet) {
        result = await _auth.registerFleet(
          companyName: _shopNameCtrl.text,
          managerName: _displayNameCtrl.text,
          username: _usernameCtrl.text,
          password: _passwordCtrl.text,
          phoneNumber: _phoneCtrl.text,
          city: _cityCtrl.text,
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
        if (_mode == _AuthMode.register) {
          // The username is how they sign in next time: say it once.
          ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(
            content: Text(
                'اسم المستخدم للدخول: ${result.account!.username} · احفظه مع كلمة المرور'),
            duration: const Duration(seconds: 8),
            behavior: SnackBarBehavior.floating,
          ));
        }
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

  void _suggestUsername() {
    final name =
        _portal == AccountRole.workshop && _shopNameCtrl.text.trim().isNotEmpty
            ? _shopNameCtrl.text
            : _displayNameCtrl.text;
    setState(() {
      _usernameCtrl.text = UsernameInput.suggest(name, _phoneCtrl.text);
      _usernameRejected = false;
    });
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
    final isFleet = _portal == AccountRole.fleet;
    final portalSavedAccounts =
        _savedAccounts.where((acc) => acc.role == _portal).toList();

    final light = Theme.of(context).brightness == Brightness.light;
    final (title, subtitle) = switch ((isRegister, isWorkshop)) {
      _ when isFleet && !isRegister => (
          'عدّاد للأساطيل',
          'مركبات شركتك في قائمة واحدة: العداد والزيت والوثائق والمصاريف.',
        ),
      _ when isFleet => (
          'تسجيل أسطول أو مكتب تأجير',
          'أنت تُدخل بيانات كل مركبة بنفسك، دون تطبيق للسائقين.',
        ),
      (false, false) => ('عدّاد', 'كل كيلومتر محسوب، والصيانة في موعدها.'),
      (false, true) => (
          'بوابة الورش ومراكز الزيوت',
          'سجّل التغييرات، وتابع زبائنك وبطاقة الولاء.',
        ),
      (true, false) => ('حساب جديد', 'دقيقة واحدة وتبدأ'),
      (true, true) => (
          'تسجيل ورشة جديدة',
          'نراجع الطلب ونفعّل حسابك قبل بدء التجربة.',
        ),
    };

    final sheetColor = Theme.of(context).colorScheme.surface;
    return Scaffold(
      backgroundColor: sheetColor,
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ColoredBox(
              color: AddadColors.petrol,
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
                  child: isRegister
                      ? Row(
                          children: [
                            const AddadLogo(
                              size: 44,
                              arcColor: AddadColors.surface,
                              dropColor: AddadColors.gold,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    title,
                                    style: const TextStyle(
                                      color: AddadColors.surface,
                                      fontSize: 22,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  Text(
                                    subtitle,
                                    style: const TextStyle(
                                      color: Color(0xFFC9D8D6),
                                      fontSize: 13,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        )
                      : Column(
                          children: [
                            const AddadLogo(
                              size: 72,
                              arcColor: AddadColors.surface,
                              dropColor: AddadColors.gold,
                            ),
                            const SizedBox(height: 10),
                            Text(
                              title,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: AddadColors.surface,
                                fontSize: isWorkshop || isFleet ? 24 : 34,
                                fontWeight: FontWeight.w700,
                                height: 1.1,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              subtitle,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: Color(0xFFC9D8D6),
                                fontSize: 14,
                                height: 1.6,
                              ),
                            ),
                          ],
                        ),
                ),
              ),
            ),
            // Petrol behind the sheet's rounded top corners.
            ColoredBox(
              color: AddadColors.petrol,
              child: Container(
                padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
                decoration: BoxDecoration(
                  color: sheetColor,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(28),
                  ),
                ),
                child: Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 460),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (FeatureFlags.enableWorkshopPortal) ...[
                          _PortalTabs(
                            selected: _portal,
                            light: light,
                            onChanged: _switchPortal,
                          ),
                          const SizedBox(height: 16),
                        ],
                        Builder(
                          builder: (context) => Padding(
                            padding: EdgeInsets.zero,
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
                                                color: colorScheme
                                                    .onErrorContainer,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: 14),
                                  ],
                                  if (isRegister && isFleet) ...[
                                    TextFormField(
                                      controller: _shopNameCtrl,
                                      textInputAction: TextInputAction.next,
                                      decoration: const InputDecoration(
                                        labelText: 'اسم الشركة أو المكتب *',
                                        hintText: 'مثال: مكتب النجمة للتأجير',
                                        prefixIcon:
                                            Icon(Icons.business_outlined),
                                      ),
                                      validator: (value) => (value == null ||
                                              value.trim().isEmpty)
                                          ? 'أدخل اسم الشركة أو المكتب'
                                          : null,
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
                                      ),
                                      validator: (value) {
                                        if (isRegister &&
                                            isWorkshop &&
                                            (value == null ||
                                                value.trim().isEmpty)) {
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
                                    // Opens an English keyboard where the
                                    // phone allows it; Arabic is dropped.
                                    keyboardType: TextInputType.emailAddress,
                                    autocorrect: false,
                                    enableSuggestions: false,
                                    textDirection: TextDirection.ltr,
                                    inputFormatters: [_usernameFormatter],
                                    decoration: InputDecoration(
                                      labelText: 'اسم المستخدم *',
                                      hintText: isWorkshop
                                          ? 'مثال: elite_oil'
                                          : 'مثال: ahmed99',
                                      helperText: _usernameRejected
                                          ? 'بالحروف الإنجليزية والأرقام فقط، بدون مسافات'
                                          : isRegister
                                              ? 'بالإنجليزية، تستخدمه للدخول. أو اضغط «اقتراح»'
                                              : null,
                                      helperStyle: _usernameRejected
                                          ? const TextStyle(
                                              color: AddadColors.statusLate)
                                          : null,
                                      prefixIcon:
                                          const Icon(Icons.alternate_email),
                                      suffixIcon: isRegister
                                          ? TextButton(
                                              onPressed: _suggestUsername,
                                              child: const Text('اقتراح'),
                                            )
                                          : null,
                                    ),
                                    validator: (value) {
                                      final normalized =
                                          UserAccount.normalizeUsername(
                                              value ?? '');
                                      if (normalized.isEmpty) {
                                        return 'أدخل اسم المستخدم';
                                      }
                                      if (isRegister && _auth.isRemote) {
                                        return RemoteAuthService.instance
                                            .validateUsername(normalized);
                                      }
                                      if (isRegister &&
                                          (normalized.length < 3 ||
                                              normalized
                                                  .contains(RegExp(r'\s')))) {
                                        return '3 أحرف على الأقل وبدون مسافات';
                                      }
                                      return null;
                                    },
                                  ),
                                  if (!isRegister &&
                                      portalSavedAccounts.isNotEmpty) ...[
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
                                                  FeatureFlags
                                                      .enableDemoShortcuts) {
                                                _passwordCtrl.text = acc
                                                        .isWorkshop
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
                                        labelText: isFleet
                                            ? 'اسم مدير الأسطول *'
                                            : isWorkshop
                                                ? 'اسم المسؤول / المدير *'
                                                : 'الاسم الكامل *',
                                        hintText: 'مثال: أحمد محمد',
                                        prefixIcon:
                                            const Icon(Icons.person_outline),
                                      ),
                                      validator: (value) {
                                        if (isRegister &&
                                            (value == null ||
                                                value.trim().isEmpty)) {
                                          return isWorkshop || isFleet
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
                                      prefixIcon:
                                          const Icon(Icons.lock_outline),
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
                                          () => _obscurePassword =
                                              !_obscurePassword,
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
                                        prefixIcon:
                                            Icon(Icons.lock_reset_outlined),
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
                                            inputFormatters:
                                                PhoneNumber.inputFormatters,
                                            textDirection: TextDirection.ltr,
                                            decoration: const InputDecoration(
                                              labelText: 'رقم الجوال *',
                                              hintText: '0912345678',
                                            ),
                                            validator: PhoneNumber.validate,
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: TextFormField(
                                            controller: _cityCtrl,
                                            decoration: const InputDecoration(
                                              labelText: 'المدينة (اختياري)',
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
                                          prefixIcon:
                                              Icon(Icons.place_outlined),
                                        ),
                                      ),
                                      const SizedBox(height: 14),
                                      TextFormField(
                                        controller: _mapsUrlCtrl,
                                        textDirection: TextDirection.ltr,
                                        decoration: const InputDecoration(
                                          labelText:
                                              'رابط موقع Google Maps (اختياري)',
                                          hintText:
                                              'https://maps.google.com/?q=...',
                                          prefixIcon: Icon(Icons.map_outlined),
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
                                              : isFleet
                                                  ? 'إنشاء حساب الأسطول والدخول'
                                                  : 'إنشاء الحساب والدخول')
                                          : 'تسجيل الدخول',
                                    ),
                                    style: FilledButton.styleFrom(
                                      minimumSize: const Size.fromHeight(48),
                                    ),
                                  ),
                                  if (!isRegister &&
                                      !isFleet &&
                                      FeatureFlags.enableDemoShortcuts) ...[
                                    const SizedBox(height: 10),
                                    OutlinedButton.icon(
                                      onPressed:
                                          _submitting ? null : _loginWithDemo,
                                      icon:
                                          const Icon(Icons.play_circle_outline),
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
                        const SizedBox(height: 16),
                        if (!isRegister) ...[
                          Row(
                            children: [
                              const Expanded(child: Divider()),
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                ),
                                child: Text(
                                  'أو',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                              const Expanded(child: Divider()),
                            ],
                          ),
                          const SizedBox(height: 16),
                          OutlinedButton(
                            onPressed: _submitting
                                ? null
                                : () => _switchMode(_AuthMode.register),
                            child: Text(
                              isWorkshop
                                  ? 'تسجيل ورشة جديدة'
                                  : isFleet
                                      ? 'تسجيل أسطول جديد'
                                      : 'إنشاء حساب جديد',
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ] else
                          Center(
                            child: TextButton(
                              onPressed: _submitting
                                  ? null
                                  : () => _switchMode(_AuthMode.login),
                              style: TextButton.styleFrom(
                                minimumSize: const Size(0, 44),
                              ),
                              child: const Text(
                                'لديّ حساب · تسجيل الدخول',
                                style: TextStyle(fontSize: 14),
                              ),
                            ),
                          ),
                      ],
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

/// «صاحب سيارة / ورشة أو مركز زيوت» track, as in the login design.
class _PortalTabs extends StatelessWidget {
  const _PortalTabs({
    required this.selected,
    required this.light,
    required this.onChanged,
  });

  final AccountRole selected;
  final bool light;
  final ValueChanged<AccountRole> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget tab(AccountRole role, String label) {
      final active = role == selected;
      return Expanded(
        child: Semantics(
          selected: active,
          button: true,
          child: GestureDetector(
            onTap: () => onChanged(role),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: active
                    ? (light
                        ? Colors.white
                        : theme.colorScheme.surfaceContainerHigh)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(11),
                boxShadow: active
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
                label,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                  color: active
                      ? theme.colorScheme.primary
                      : theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Semantics(
      label: 'نوع الحساب',
      container: true,
      child: Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: light
              ? const Color(0xFFE3EAE8)
              : theme.colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            tab(AccountRole.customer, 'صاحب سيارة'),
            const SizedBox(width: 4),
            tab(AccountRole.workshop, 'ورشة زيوت'),
            const SizedBox(width: 4),
            tab(AccountRole.fleet, 'أسطول'),
          ],
        ),
      ),
    );
  }
}
