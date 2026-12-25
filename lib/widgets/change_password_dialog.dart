import 'package:flutter/material.dart';

import '../services/remote_auth_service.dart';

/// Asks for the current and the new password and changes it on the server.
/// [change] is for tests; the app uses [RemoteAuthService.changePassword].
Future<void> showChangePasswordDialog(
  BuildContext context, {
  required String username,
  Future<String?> Function({
    required String username,
    required String current,
    required String next,
  })? change,
}) async {
  final service = RemoteAuthService.instance;
  if (change == null && !service.isEnabled) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('تغيير كلمة المرور يحتاج الاتصال بالخادم.'),
        behavior: SnackBarBehavior.floating,
      ),
    );
    return;
  }
  final changed = await showDialog<bool>(
    context: context,
    builder: (_) => _ChangePasswordDialog(
      username: username,
      change: change ?? service.changePassword,
    ),
  );
  if (changed == true && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('تم تغيير كلمة المرور'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}

class _ChangePasswordDialog extends StatefulWidget {
  const _ChangePasswordDialog({required this.username, required this.change});

  final String username;
  final Future<String?> Function({
    required String username,
    required String current,
    required String next,
  }) change;

  @override
  State<_ChangePasswordDialog> createState() => _ChangePasswordDialogState();
}

class _ChangePasswordDialogState extends State<_ChangePasswordDialog> {
  final _formKey = GlobalKey<FormState>();
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final error = await widget.change(
      username: widget.username,
      current: _current.text,
      next: _next.text,
    );
    if (!mounted) return;
    if (error == null) {
      Navigator.of(context).pop(true);
    } else {
      setState(() {
        _busy = false;
        _error = error;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    InputDecoration field(String label) => InputDecoration(labelText: label);
    return AlertDialog(
      title: const Text('تغيير كلمة المرور'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _current,
              obscureText: true,
              decoration: field('كلمة المرور الحالية'),
              validator: (v) =>
                  (v == null || v.isEmpty) ? 'أدخل كلمة المرور الحالية' : null,
            ),
            const SizedBox(height: 10),
            TextFormField(
              controller: _next,
              obscureText: true,
              decoration: field('كلمة المرور الجديدة'),
              validator: (v) =>
                  (v == null || v.length < 6) ? '6 أحرف على الأقل' : null,
            ),
            const SizedBox(height: 10),
            TextFormField(
              controller: _confirm,
              obscureText: true,
              decoration: field('تأكيد كلمة المرور الجديدة'),
              validator: (v) =>
                  v != _next.text ? 'كلمتا المرور غير متطابقتين' : null,
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
          child: const Text('إلغاء'),
        ),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: _busy
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('تغيير'),
        ),
      ],
    );
  }
}
