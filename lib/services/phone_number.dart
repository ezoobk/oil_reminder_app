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

  /// Arabic error for a required phone field, or null when it is valid.
  static String? validate(String? raw) {
    final v = normalize(raw ?? '');
    if (v.isEmpty) return 'رقم الجوال مطلوب';
    if (!RegExp(r'^[0-9]{11,15}$').hasMatch(v)) {
      return 'رقم جوال غير صحيح، مثل 0912345678';
    }
    return null;
  }
}
