import 'dart:math';

import 'package:flutter/services.dart';

/// Usernames are English letters, digits, _ and . (the server's rule).
/// People often type them in Arabic by mistake: the field drops what is
/// not allowed and says so, and a username can be suggested for them.
class UsernameInput {
  const UsernameInput._();

  static final RegExp _allowed = RegExp(r'[a-z0-9_.]');

  /// Lowercases and keeps only allowed characters; [onRejected] is told
  /// whenever something was dropped (Arabic letters, spaces...).
  static TextInputFormatter formatter(
          void Function(bool rejected) onRejected) =>
      TextInputFormatter.withFunction((oldValue, newValue) {
        // Only the cursor moved: keep what the field says.
        if (newValue.text == oldValue.text) return newValue;
        final lower = newValue.text.toLowerCase();
        final kept = lower.split('').where(_allowed.hasMatch).join();
        final rejected = kept.length != lower.length;
        onRejected(rejected);
        if (!rejected && kept == newValue.text) return newValue;
        final offset = kept.length.clamp(0, kept.length);
        return TextEditingValue(
          text: kept,
          selection: TextSelection.collapsed(offset: offset),
        );
      });

  static const Map<String, String> _latin = {
    'ا': 'a',
    'أ': 'a',
    'إ': 'e',
    'آ': 'a',
    'ب': 'b',
    'ت': 't',
    'ث': 'th',
    'ج': 'j',
    'ح': 'h',
    'خ': 'kh',
    'د': 'd',
    'ذ': 'th',
    'ر': 'r',
    'ز': 'z',
    'س': 's',
    'ش': 'sh',
    'ص': 's',
    'ض': 'd',
    'ط': 't',
    'ظ': 'z',
    'ع': 'a',
    'غ': 'gh',
    'ف': 'f',
    'ق': 'g',
    'ك': 'k',
    'ل': 'l',
    'م': 'm',
    'ن': 'n',
    'ه': 'h',
    'ة': 'a',
    'و': 'w',
    'ي': 'y',
    'ى': 'a',
    'ئ': 'e',
    'ؤ': 'o',
    'ء': '',
  };

  /// «محمد علي» + 0912345678 → «mhmd5678»; English names are kept as typed.
  static String suggest(String displayName, String phone, {Random? random}) {
    final first = displayName.trim().split(RegExp(r'\s+')).first.toLowerCase();
    final base = first
        .split('')
        .map((c) => _latin[c] ?? (_allowed.hasMatch(c) ? c : ''))
        .join()
        .replaceAll(RegExp(r'[_.]+$'), '');
    final name = base.length >= 3
        ? (base.length > 20 ? base.substring(0, 20) : base)
        : 'addad';
    final digits = phone.replaceAll(RegExp(r'\D'), '');
    final tail = digits.length >= 4
        ? digits.substring(digits.length - 4)
        : (1000 + (random ?? Random()).nextInt(9000)).toString();
    return '$name$tail';
  }
}
