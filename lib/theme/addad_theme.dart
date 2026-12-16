import 'package:flutter/material.dart';

/// Brand colours and theme for «عدّاد» (Addad).
///
/// Font: Readex Pro, bundled under `assets/fonts/` as static weights 300–700.
class AddadColors {
  const AddadColors._();

  static const Color petrol = Color(0xFF0E3B43); // الأساسي
  static const Color petrolDeep = Color(0xFF0B3239);
  static const Color gold = Color(0xFFE0A526); // التمييز: الإجراء الأساسي والولاء
  static const Color goldText = Color(0xFF8A5D0A); // الذهبي حين يكون نصاً
  static const Color surface = Color(0xFFF3F6F5);
  static const Color border = Color(0xFFD3DDDB);
  static const Color ink = Color(0xFF14171A);
  static const Color inkMuted = Color(0xFF55686A);

  // ألوان الحالة: لا تُستخدم للزينة، وتأتي دائماً مع كلمة.
  static const Color statusGood = Color(0xFF1D7A4B);
  static const Color statusGoodBg = Color(0xFFE2F0E8);
  static const Color statusSoon = Color(0xFFC2550C);
  static const Color statusSoonText = Color(0xFF9A410A);
  static const Color statusSoonBg = Color(0xFFFBEADF);
  static const Color statusLate = Color(0xFFB3261E);
  static const Color statusLateBg = Color(0xFFF6E1DF);
  static const Color goldBg = Color(0xFFF8EFD9);
}

class AddadTheme {
  const AddadTheme._();

  static const String fontFamily = 'ReadexPro';

  static ThemeData light() {
    final scheme = ColorScheme.fromSeed(
      seedColor: AddadColors.petrol,
      brightness: Brightness.light,
    ).copyWith(
      primary: AddadColors.petrol,
      onPrimary: Colors.white,
      secondary: AddadColors.gold,
      onSecondary: AddadColors.petrol,
      tertiary: AddadColors.goldText,
      surface: AddadColors.surface,
      onSurface: AddadColors.ink,
      onSurfaceVariant: AddadColors.inkMuted,
      outline: AddadColors.border,
      outlineVariant: AddadColors.border,
      error: AddadColors.statusLate,
    );
    return _base(scheme);
  }

  static ThemeData dark() {
    final scheme = ColorScheme.fromSeed(
      seedColor: AddadColors.petrol,
      brightness: Brightness.dark,
    ).copyWith(
      secondary: AddadColors.gold,
      onSecondary: AddadColors.petrol,
    );
    return _base(scheme);
  }

  static ThemeData _base(ColorScheme scheme) {
    final rounded14 = RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      fontFamily: fontFamily,
      scaffoldBackgroundColor: scheme.surface,
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surface,
        foregroundColor: scheme.primary,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontFamily: fontFamily,
          fontSize: 21,
          fontWeight: FontWeight.w700,
          color: scheme.primary,
        ),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: scheme.brightness == Brightness.light ? Colors.white : null,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: scheme.outlineVariant),
        ),
      ),
      // الإجراء الأساسي ذهبي في كل الشاشات (مثل «تم تغيير الزيت الآن»).
      // Full width by default: inside a Row, give the button its own
      // minimumSize (e.g. Size(0, 44)) or it cannot be laid out.
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AddadColors.gold,
          foregroundColor: AddadColors.petrol,
          minimumSize: const Size.fromHeight(52),
          shape: rounded14,
          textStyle: const TextStyle(
            fontFamily: fontFamily,
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: scheme.primary,
          side: BorderSide(color: scheme.primary, width: 1.5),
          minimumSize: const Size.fromHeight(48),
          shape: rounded14,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.brightness == Brightness.light ? Colors.white : null,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: scheme.primary, width: 2),
        ),
      ),
      chipTheme: ChipThemeData(
        shape: const StadiumBorder(),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      navigationBarTheme: NavigationBarThemeData(
        indicatorColor: scheme.primary.withValues(alpha: 0.12),
      ),
    );
  }
}
