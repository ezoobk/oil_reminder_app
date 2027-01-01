import 'dart:math';

import 'package:flutter/material.dart';

import '../../../services/network_errors.dart';
import 'package:flutter/services.dart';

import '../../../theme/addad_theme.dart';

/// A password that is easy to read out on the phone: no 0/O, 1/l/I.
String generateTemporaryPassword({Random? random}) {
  const letters = 'abcdefghjkmnpqrstuvwxyz';
  const digits = '23456789';
  final r = random ?? Random.secure();
  String pick(String from, int n) =>
      List.generate(n, (_) => from[r.nextInt(from.length)]).join();
  return 'addad-${pick(digits, 4)}-${pick(letters, 4)}';
}

/// Shows a fresh temporary password for [username], sets it with [onSet],
/// then shows it again to read out to the person. Returns true when set.
Future<bool> showTemporaryPasswordDialog(
  BuildContext context, {
  required String username,
  required Future<void> Function(String password) onSet,
  String? password,
}) async {
  final set = await showDialog<bool>(
    context: context,
    builder: (_) => _TemporaryPasswordDialog(
      username: username,
      password: password ?? generateTemporaryPassword(),
      onSet: onSet,
    ),
  );
  return set == true;
}

class _TemporaryPasswordDialog extends StatefulWidget {
  const _TemporaryPasswordDialog({
    required this.username,
    required this.password,
    required this.onSet,
  });

  final String username;
  final String password;
  final Future<void> Function(String password) onSet;

  @override
  State<_TemporaryPasswordDialog> createState() =>
      _TemporaryPasswordDialogState();
}

class _TemporaryPasswordDialogState extends State<_TemporaryPasswordDialog> {
  bool _busy = false;
  bool _done = false;
  String? _error;

  Future<void> _set() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.onSet(widget.password);
      if (mounted) setState(() => _done = true);
    } catch (e) {
      if (mounted) {
        setState(() => _error = NetworkErrors.isNetwork(e)
            ? NetworkErrors.message
            : NetworkErrors.clean('$e'));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final password = SelectableText(
      widget.password,
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.center,
      style: const TextStyle(
        fontSize: 22,
        fontWeight: FontWeight.w700,
        color: AddadColors.petrol,
        letterSpacing: 1,
      ),
    );
    return AlertDialog(
      title: Text(_done ? 'تم تعيين كلمة المرور' : 'كلمة مرور مؤقتة'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            _done
                ? 'أبلغ @${widget.username} بها. يدخل بها ثم يغيّرها من «تغيير كلمة المرور». أُغلقت جلساته المفتوحة على الهواتف الأخرى.'
                : 'استعملها فقط بعد أن تتأكد أن المتصل هو صاحب الحساب @${widget.username}. كلمته الحالية تتوقف عن العمل.',
            style: const TextStyle(height: 1.6),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
            decoration: BoxDecoration(
              color: AddadColors.goldBg,
              borderRadius: BorderRadius.circular(12),
            ),
            child: password,
          ),
          TextButton.icon(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: widget.password));
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('نُسخت كلمة المرور'),
                  behavior: SnackBarBehavior.floating,
                ),
              );
            },
            icon: const Icon(Icons.copy, size: 18),
            label: const Text('نسخ'),
          ),
          if (_error != null)
            Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
        ],
      ),
      actions: _done
          ? [
              FilledButton(
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text('تم'),
              ),
            ]
          : [
              TextButton(
                onPressed:
                    _busy ? null : () => Navigator.of(context).pop(false),
                child: const Text('إلغاء'),
              ),
              FilledButton(
                onPressed: _busy ? null : _set,
                child: _busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('تعيين'),
              ),
            ],
    );
  }
}
