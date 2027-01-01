import 'package:flutter/material.dart';

import '../services/remote_auth_service.dart';
import '../theme/addad_theme.dart';

typedef DeleteAccountCall = Future<String?> Function({
  required String username,
  required String password,
  String? workshopId,
});

/// Explains what is deleted, asks for the password, then deletes the account
/// on the server. Returns true once it is gone; the caller then clears this
/// phone and returns to the login screen. [delete] is for tests.
Future<bool> showDeleteAccountDialog(
  BuildContext context, {
  required String username,
  String? workshopId,
  DeleteAccountCall? delete,
}) async {
  final service = RemoteAuthService.instance;
  if (delete == null && !service.isEnabled) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('حذف الحساب يحتاج الاتصال بالخادم.'),
        behavior: SnackBarBehavior.floating,
      ),
    );
    return false;
  }
  final deleted = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _DeleteAccountDialog(
      username: username,
      workshopId: workshopId,
      delete: delete ?? service.deleteMyAccount,
    ),
  );
  return deleted == true;
}

class _DeleteAccountDialog extends StatefulWidget {
  const _DeleteAccountDialog({
    required this.username,
    required this.workshopId,
    required this.delete,
  });

  final String username;
  final String? workshopId;
  final DeleteAccountCall delete;

  @override
  State<_DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends State<_DeleteAccountDialog> {
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;

  bool get _isWorkshop => (widget.workshopId ?? '').isNotEmpty;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_password.text.isEmpty) {
      setState(() => _error = 'أدخل كلمة المرور');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final error = await widget.delete(
      username: widget.username,
      password: _password.text,
      workshopId: widget.workshopId,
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
    return AlertDialog(
      title: const Text('حذف الحساب نهائياً'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _isWorkshop
                  ? 'يُحذف حساب الورشة وبياناتها: الملف والشعار وبطاقة الولاء والزيارات والاشتراك، ولا تبقى مرتبطة بسيارات زبائنها. تغييرات الزيت التي سجّلتها تبقى في سجل الزبائن باسم الورشة فقط.'
                  : 'يُحذف حسابك وكل سياراتك وقراءات العداد وسجل الزيت والصور وتقييماتك، من هذا الهاتف ومن الخادم.',
              style: const TextStyle(height: 1.6),
            ),
            const SizedBox(height: 8),
            const Text(
              'لا يمكن التراجع عن هذا.',
              style: TextStyle(
                color: AddadColors.statusLate,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _password,
              obscureText: true,
              enabled: !_busy,
              decoration: const InputDecoration(
                labelText: 'كلمة المرور للتأكيد',
              ),
              onSubmitted: (_) => _submit(),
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
          style: FilledButton.styleFrom(
            backgroundColor: AddadColors.statusLate,
            foregroundColor: Colors.white,
          ),
          onPressed: _busy ? null : _submit,
          child: _busy
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Text('حذف نهائي'),
        ),
      ],
    );
  }
}
