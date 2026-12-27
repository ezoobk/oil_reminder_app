import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oil_reminder_app/services/phone_number.dart';
import 'package:oil_reminder_app/services/remote_auth_service.dart';
import 'package:oil_reminder_app/widgets/missing_phone_prompt.dart';

void main() {
  test('one number in any format, as the server compares it', () {
    for (final f in [
      '0912345678',
      '+218 91 234 5678',
      '00218912345678',
      '912345678',
      '218-91-234-5678'
    ]) {
      expect(PhoneNumber.normalize(f), '218912345678', reason: f);
    }
    expect(PhoneNumber.validate('0912345678'), isNull);
    expect(PhoneNumber.validate(''), 'رقم الجوال مطلوب');
    expect(PhoneNumber.validate('12345'), contains('غير صحيح'));
  });

  test('server refusals become clear Arabic messages', () {
    expect(
      RemoteAuthService.profileErrorMessage('23505',
          'duplicate key value violates unique constraint "profiles_phone_unique"'),
      'هذا الرقم مسجّل لحساب آخر',
    );
    expect(RemoteAuthService.profileErrorMessage('23514', 'phone_required'),
        'رقم الجوال مطلوب');
  });

  testWidgets('an old account adds its phone; a taken number is refused',
      (tester) async {
    final tried = <String>[];
    String? result = 'not closed';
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
            onPressed: () async => result = await askForMissingPhone(
              context,
              displayName: 'أحمد',
              city: '',
              save: (p) async {
                tried.add(p);
                return p == '0911111111' ? 'هذا الرقم مسجّل لحساب آخر' : null;
              },
            ),
            child: const Text('open'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('أضف رقم جوالك'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '123');
    await tester.tap(find.text('حفظ'));
    await tester.pumpAndSettle();
    expect(find.textContaining('غير صحيح'), findsOneWidget);
    expect(tried, isEmpty);

    await tester.enterText(find.byType(TextField), '0911111111');
    await tester.tap(find.text('حفظ'));
    await tester.pumpAndSettle();
    expect(find.text('هذا الرقم مسجّل لحساب آخر'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '0922222222');
    await tester.tap(find.text('حفظ'));
    await tester.pumpAndSettle();
    expect(result, '0922222222');
    expect(find.text('أضف رقم جوالك'), findsNothing);
  });
}
