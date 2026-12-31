import 'package:flutter/material.dart';

import '../services/phone_number.dart';
import '../services/remote_auth_service.dart';

typedef SavePhone = Future<String?> Function(String phone);

/// Accounts made before the phone became required (0016) are asked for it
/// once they sign in. It is saved on the server, which refuses a number
/// another account uses. «لاحقاً» lets them in now; they are asked again on
/// the next start. Returns the saved phone, or null.
Future<String?> askForMissingPhone(
  BuildContext context, {
  required String displayName,
  required String city,
  SavePhone? save,
}) {
  final remote = RemoteAuthService.instance;
  return showDialog<String>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _MissingPhoneDialog(
      save: save ??
          (phone) => remote.updateProfile(
                displayName: displayName,
                phone: phone,
                city: city,
              ),
    ),
  );
}

class _MissingPhoneDialog extends StatefulWidget {
  const _MissingPhoneDialog({required this.save});

  final SavePhone save;

  @override
  State<_MissingPhoneDialog> createState() => _MissingPhoneDialogState();
}

class _MissingPhoneDialogState extends State<_MissingPhoneDialog> {
  final _ctrl = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final invalid = PhoneNumber.validate(_ctrl.text);
    if (invalid != null) {
      setState(() => _error = invalid);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final error = await widget.save(_ctrl.text.trim());
    if (!mounted) return;
    if (error == null) {
      Navigator.of(context).pop(_ctrl.text.trim());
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
      title: const Text('أضف رقم جوالك'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'صار رقم الجوال مطلوباً لكل حساب: به تجدك ورشتك وتستعيد حسابك إن نسيت كلمة المرور. لا يُعرض لأحد.',
            style: TextStyle(height: 1.6),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _ctrl,
            enabled: !_busy,
            keyboardType: TextInputType.phone,
            inputFormatters: PhoneNumber.inputFormatters,
            textDirection: TextDirection.ltr,
            decoration: const InputDecoration(
              labelText: 'رقم الجوال',
              hintText: '0912345678',
            ),
            onSubmitted: (_) => _submit(),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: const Text('لاحقاً'),
        ),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: _busy
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('حفظ'),
        ),
      ],
    );
  }
}
