import 'package:flutter/services.dart';

/// Phone numbers as the server compares them (normalize_phone, 0015/0016):
/// 0912345678, +218 91 234 5678 and 00218912345678 are the same number.
class PhoneNumber {
  const PhoneNumber._();

  static String normalize(String raw) {
    var v = raw.replaceAll(RegExp(r'\D'), '');
    if (v.startsWith('00')) v = v.substring(2);
    if (v.startsWith('218')) return v;
    if (v.startsWith('0') && v.length == 10) return '218${v.substring(1)}';
    if (v.length == 9) return '218$v';
    return v;
  }

  /// Libyan mobiles: 10 digits starting 091 to 095.
  static final RegExp _mobile = RegExp(r'^09[1-5][0-9]{7}$');

  /// The 10-digit form people type (0912345678), also for numbers saved
  /// before as +218 91 234 5678 or 00218912345678.
  static String local(String raw) {
    final v = normalize(raw);
    if (v.startsWith('218') && v.length == 12) return '0${v.substring(3)}';
    return raw.replaceAll(RegExp(r'\s'), '');
  }

  /// Arabic error for a required phone field, or null when it is valid:
  /// exactly 10 digits, starting 091, 092, 093, 094 or 095.
  static String? validate(String? raw) {
    final v = (raw ?? '').replaceAll(RegExp(r'[\s-]'), '');
    if (v.isEmpty) return 'رقم الجوال مطلوب';
    if (!RegExp(r'^[0-9]+$').hasMatch(v)) return 'أرقام فقط، مثل 0912345678';
    if (v.length != 10) return 'رقم الجوال 10 أرقام، مثل 0912345678';
    if (!_mobile.hasMatch(v)) {
      return 'يبدأ الرقم بـ 091 أو 092 أو 093 أو 094 أو 095';
    }
    return null;
  }

  /// For phone fields: digits only, at most 10.
  static final List<TextInputFormatter> inputFormatters = [
    FilteringTextInputFormatter.digitsOnly,
    LengthLimitingTextInputFormatter(10),
  ];
}
