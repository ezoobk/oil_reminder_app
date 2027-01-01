import 'package:flutter/material.dart';
import '../../../config/feature_flags.dart';
import '../repositories/supabase_admin_repository.dart';
import '../../../widgets/addad_brand.dart';
import '../../../theme/addad_theme.dart';
import '../models/admin_models.dart';
import '../repositories/admin_repository.dart';

class AdminAuthScreen extends StatefulWidget {
  const AdminAuthScreen({
    super.key,
    required this.repository,
    required this.onAuthenticated,
  });

  final AdminRepository repository;
  final ValueChanged<AdminAccount> onAuthenticated;

  @override
  State<AdminAuthScreen> createState() => _AdminAuthScreenState();
}

class _AdminAuthScreenState extends State<AdminAuthScreen> {
  final _formKey = GlobalKey<FormState>();
  final _usernameCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  bool _obscurePassword = true;
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _usernameCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit([String? presetUser, String? presetPass]) async {
    if (presetUser != null && presetPass != null) {
      _usernameCtrl.text = presetUser;
      _passwordCtrl.text = presetPass;
    } else if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
    });

    final result = await widget.repository.login(
      username: _usernameCtrl.text,
      password: _passwordCtrl.text,
    );

    if (!mounted) return;
    if (result.isSuccess && result.account != null) {
      widget.onAuthenticated(result.account!);
    } else {
      setState(() {
        _submitting = false;
        _error = result.error ?? 'تعذر تسجيل الدخول';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final onServer = widget.repository is SupabaseAdminRepository;
    return Scaffold(
      backgroundColor: AddadColors.petrol,
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Card(
              elevation: 0,
              color: AddadColors.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(28),
              ),
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Form(
                  key: _formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          AddadLogo(
                            size: 52,
                            arcColor: colorScheme.primary,
                            dropColor: AddadColors.gold,
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'عدّاد · لوحة الإدارة',
                                  style: Theme.of(context)
                                      .textTheme
                                      .headlineSmall
                                      ?.copyWith(fontWeight: FontWeight.bold),
                                ),
                                Text(
                                  onServer
                                      ? 'ادخل بحساب دوره «مسؤول».'
                                      : 'الوضع المحلي ببيانات تجريبية',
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
                      const SizedBox(height: 24),
                      if (_error != null) ...[
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: colorScheme.errorContainer,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            _error!,
                            style:
                                TextStyle(color: colorScheme.onErrorContainer),
                          ),
                        ),
                        const SizedBox(height: 16),
                      ],
                      TextFormField(
                        controller: _usernameCtrl,
                        decoration: const InputDecoration(
                          labelText: 'اسم المستخدم الإداري',
                          prefixIcon: Icon(Icons.person_outline),
                        ),
                        validator: (v) => (v == null || v.trim().isEmpty)
                            ? 'أدخل اسم المستخدم'
                            : null,
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _passwordCtrl,
                        obscureText: _obscurePassword,
                        onFieldSubmitted: (_) => _submit(),
                        decoration: InputDecoration(
                          labelText: 'كلمة المرور',
                          prefixIcon: const Icon(Icons.lock_outline),
                          border: const OutlineInputBorder(),
                          suffixIcon: IconButton(
                            onPressed: () => setState(
                              () => _obscurePassword = !_obscurePassword,
                            ),
                            icon: Icon(
                              _obscurePassword
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                            ),
                          ),
                        ),
                        validator: (v) => (v == null || v.isEmpty)
                            ? 'أدخل كلمة المرور'
                            : null,
                      ),
                      const SizedBox(height: 18),
                      FilledButton.icon(
                        onPressed: _submitting ? null : () => _submit(),
                        icon: _submitting
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.login),
                        label: const Text('دخول إلى لوحة التحكم'),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(48),
                        ),
                      ),
                      // Demo roles exist only in local demo builds.
                      if (FeatureFlags.enableDemoShortcuts) ...[
                        const SizedBox(height: 20),
                        const Divider(),
                        const SizedBox(height: 12),
                        Text(
                          'تجربة الأدوار الثلاثة (الوضع المحلي):',
                          style:
                              Theme.of(context).textTheme.labelLarge?.copyWith(
                                    color: colorScheme.onSurfaceVariant,
                                  ),
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            ActionChip(
                              avatar:
                                  const Icon(Icons.shield_outlined, size: 18),
                              label: const Text('المسؤول الأعلى'),
                              onPressed: _submitting
                                  ? null
                                  : () => _submit('super_admin', 'admin123'),
                            ),
                            ActionChip(
                              avatar: const Icon(Icons.fact_check_outlined,
                                  size: 18),
                              label: const Text('مشرف عمليات'),
                              onPressed: _submitting
                                  ? null
                                  : () => _submit('moderator', 'mod123'),
                            ),
                            ActionChip(
                              avatar: const Icon(Icons.support_agent, size: 18),
                              label: const Text('دعم فني'),
                              onPressed: _submitting
                                  ? null
                                  : () => _submit('support', 'sup123'),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
