import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oil_reminder_app/features/admin/widgets/temporary_password_dialog.dart';

void main() {
  test('temporary passwords are long enough and easy to read out', () {
    final seen = <String>{};
    for (var i = 0; i < 200; i++) {
      final p = generateTemporaryPassword(random: Random(i));
      expect(p, matches(RegExp(r'^addad-[2-9]{4}-[a-hj-km-np-z]{4}$')));
      expect(p.length, greaterThanOrEqualTo(8));
      seen.add(p);
    }
    expect(seen.length, greaterThan(190));
  });

  testWidgets('sets the shown password, then shows it to read out',
      (tester) async {
    String? sent;
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => showTemporaryPasswordDialog(
              context,
              username: 'ahmed',
              password: 'addad-2345-abcd',
              onSet: (pw) async => sent = pw,
            ),
            child: const Text('open'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('addad-2345-abcd'), findsOneWidget);
    expect(sent, isNull);
    await tester.tap(find.text('تعيين'));
    await tester.pumpAndSettle();
    expect(sent, 'addad-2345-abcd');
    expect(find.text('تم تعيين كلمة المرور'), findsOneWidget);
    await tester.tap(find.text('تم'));
    await tester.pumpAndSettle();
    expect(find.text('تم تعيين كلمة المرور'), findsNothing);
  });

  testWidgets('a refusal is shown and nothing closes', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => showTemporaryPasswordDialog(
              context,
              username: 'ahmed',
              onSet: (_) async => throw Exception('هذه العملية للمدير فقط.'),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('تعيين'));
    await tester.pumpAndSettle();
    expect(find.textContaining('هذه العملية للمدير فقط.'), findsOneWidget);
    expect(find.text('كلمة مرور مؤقتة'), findsOneWidget);
  });
}
