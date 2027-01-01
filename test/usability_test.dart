import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oil_reminder_app/models/oil_reminder_config.dart';
import 'package:oil_reminder_app/screens/auth_screen.dart';
import 'package:oil_reminder_app/screens/car_form_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:oil_reminder_app/services/username_input.dart';

Widget _app(Widget home) => MaterialApp(
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: home,
    );

void main() {
  group('username', () {
    test('Arabic letters and spaces are dropped, and the field says so', () {
      final said = <bool>[];
      final f = UsernameInput.formatter(said.add);
      TextEditingValue type(String t) =>
          f.formatEditUpdate(TextEditingValue.empty, TextEditingValue(text: t));
      expect(type('Ahmed_99').text, 'ahmed_99');
      expect(said.last, isFalse);
      expect(type('أحمد 99').text, '99');
      expect(said.last, isTrue);
    });

    test('a suggestion from the name and the phone', () {
      expect(UsernameInput.suggest('محمد علي', '0912345678'), 'mhmd5678');
      expect(UsernameInput.suggest('Salem', '0925551234'), 'salem1234');
      expect(UsernameInput.suggest('', '', random: Random(1)),
          matches(RegExp(r'^addad\d{4}$')));
      final s = UsernameInput.suggest('مركز النخبة', '0931112222');
      expect(RegExp(r'^[a-z0-9_.]{3,30}$').hasMatch(s), isTrue, reason: s);
    });
  });

  testWidgets('typing the username in Arabic says to use English',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(AuthScreen(onAuthenticated: (_) {})));
    await tester.pumpAndSettle();
    await tester.tap(find.text('إنشاء حساب جديد'));
    await tester.pumpAndSettle();
    final field = find.widgetWithText(TextFormField, 'اسم المستخدم *');
    await tester.enterText(field, 'محمد');
    await tester.pump();
    expect(find.text('بالحروف الإنجليزية والأرقام فقط، بدون مسافات'),
        findsOneWidget);
    expect(tester.widget<TextFormField>(field).controller!.text, isEmpty);
    await tester.enterText(
        find.widgetWithText(TextFormField, 'الاسم الكامل *'), 'محمد علي');
    await tester.enterText(
        find.widgetWithText(TextFormField, 'رقم الجوال *'), '0912345678');
    await tester.tap(find.text('اقتراح'));
    await tester.pump();
    expect(tester.widget<TextFormField>(field).controller!.text, 'mhmd5678');
  });

  test('every make has a model list', () {
    for (final make in CarOptions.brands) {
      expect(CarOptions.modelsFor(make), isNotEmpty, reason: make);
    }
    expect(CarOptions.modelsFor('تويوتا (Toyota)'), contains('كورولا'));
    expect(CarOptions.modelsFor('ماركة غير معروفة'), isEmpty);
  });

  testWidgets(
      'a new car: model from the make\'s list, empty readings, current required',
      (tester) async {
    tester.view.physicalSize = const Size(800, 3200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    OilReminderConfig? saved;
    await tester.pumpWidget(_app(Builder(
      builder: (context) => TextButton(
        onPressed: () async {
          saved = await Navigator.of(context).push<OilReminderConfig>(
            MaterialPageRoute(builder: (_) => const CarFormScreen()),
          );
        },
        child: const Text('open'),
      ),
    )));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    final current = find.widgetWithText(TextFormField, 'العداد الحالي (كم) *');
    final last = find.widgetWithText(TextFormField, 'عداد آخر تغيير (كم)');
    expect(tester.widget<TextFormField>(current).controller!.text, isEmpty);
    expect(tester.widget<TextFormField>(last).controller!.text, isEmpty);

    await tester.tap(find.byType(DropdownButtonFormField<String>).at(0));
    await tester.pumpAndSettle();
    await tester.tap(find.text('هيونداي (Hyundai)').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButtonFormField<String>).at(1));
    await tester.pumpAndSettle();
    expect(find.text('توسان'), findsWidgets);
    expect(find.text('كورولا'), findsNothing);
    await tester.tap(find.text('توسان').last);
    await tester.pumpAndSettle();
    await tester.enterText(
        find.widgetWithText(TextFormField, 'السنة *'), '2022');
    await tester.enterText(
        find.widgetWithText(TextFormField, 'رقم اللوحة'), '5-3344');

    final add = find.text('إضافة السيارة');
    await tester.ensureVisible(add);
    await tester.tap(add);
    await tester.pumpAndSettle();
    expect(find.text('أدخل العداد الحالي'), findsOneWidget);
    expect(saved, isNull);

    await tester.enterText(current, '50100');
    await tester.ensureVisible(add);
    await tester.tap(add);
    await tester.pumpAndSettle();
    expect(saved?.model, 'توسان');
    expect(saved?.currentKm, 50100);
    // The last change left empty counts as now, at the current reading.
    expect(saved?.lastChangeKm, 50100);
  });
}
