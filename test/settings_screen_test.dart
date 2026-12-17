import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oil_reminder_app/config/app_info.dart';
import 'package:oil_reminder_app/models/user_settings.dart';
import 'package:oil_reminder_app/screens/settings_screen.dart';

Widget _app(Widget child) => MaterialApp(
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: child,
    );

void main() {
  test('the version shown in Settings matches pubspec.yaml', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final version = RegExp(r'^version:\s*([0-9.]+)', multiLine: true)
        .firstMatch(pubspec)!
        .group(1);
    expect(kAppVersion, version);
  });

  testWidgets('toggles notifications and the theme, shows the version',
      (tester) async {
    var profile = const UserProfile(displayName: 'أحمد محمد', city: 'الزاوية');
    await tester.pumpWidget(_app(StatefulBuilder(
      builder: (context, setState) => SettingsScreen(
        profile: profile,
        username: 'ahmed',
        onProfileChanged: (p) => setState(() => profile = p),
        onLogout: () {},
      ),
    )));
    await tester.pumpAndSettle();

    expect(find.text('أحمد محمد'), findsOneWidget);
    expect(find.text('@ahmed'), findsOneWidget);
    expect(find.text('عدّاد · الإصدار $kAppVersion'), findsOneWidget);

    expect(profile.notificationsEnabled, isTrue);
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(profile.notificationsEnabled, isFalse);

    await tester.tap(find.text('داكن'));
    await tester.pumpAndSettle();
    expect(profile.themePreference, AppThemePreference.dark);
  });
}
