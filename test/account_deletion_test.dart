import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oil_reminder_app/services/storage_service.dart';
import 'package:oil_reminder_app/widgets/delete_account_dialog.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
  testWidgets('needs the password, shows a wrong one, then deletes',
      (tester) async {
    final calls = <String>[];
    bool? result;
    Future<String?> delete({
      required String username,
      required String password,
      String? workshopId,
    }) async {
      calls.add('$username:$password:${workshopId ?? ''}');
      return password == 'right-pass' ? null : 'كلمة المرور غير صحيحة';
    }

    await tester.pumpWidget(_app(Scaffold(
      body: Builder(
        builder: (context) => TextButton(
          onPressed: () async => result = await showDeleteAccountDialog(
            context,
            username: 'ahmed',
            delete: delete,
          ),
          child: const Text('open'),
        ),
      ),
    )));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.textContaining('يُحذف حسابك وكل سياراتك'), findsOneWidget);
    expect(find.text('لا يمكن التراجع عن هذا.'), findsOneWidget);

    await tester.tap(find.text('حذف نهائي'));
    await tester.pumpAndSettle();
    expect(find.text('أدخل كلمة المرور'), findsOneWidget);
    expect(calls, isEmpty);

    await tester.enterText(find.byType(TextField), 'wrong');
    await tester.tap(find.text('حذف نهائي'));
    await tester.pumpAndSettle();
    expect(find.text('كلمة المرور غير صحيحة'), findsOneWidget);
    expect(result, isNull);

    await tester.enterText(find.byType(TextField), 'right-pass');
    await tester.tap(find.text('حذف نهائي'));
    await tester.pumpAndSettle();
    expect(calls.last, 'ahmed:right-pass:');
    expect(result, isTrue);
  });

  testWidgets('a workshop is told what happens to its customers',
      (tester) async {
    await tester.pumpWidget(_app(Scaffold(
      body: Builder(
        builder: (context) => TextButton(
          onPressed: () => showDeleteAccountDialog(
            context,
            username: 'shop',
            workshopId: 'ws-1',
            delete: ({
              required String username,
              required String password,
              String? workshopId,
            }) async =>
                null,
          ),
          child: const Text('open'),
        ),
      ),
    )));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.textContaining('يُحذف حساب الورشة'), findsOneWidget);
    await tester.tap(find.text('إلغاء'));
    await tester.pumpAndSettle();
    expect(find.text('حذف الحساب نهائياً'), findsNothing);
  });

  test('the phone forgets the deleted account and only it', () async {
    const gone = '11111111-1111-1111-1111-111111111111';
    const kept = '22222222-2222-2222-2222-222222222222';
    const shop = '33333333-3333-3333-3333-333333333333';
    SharedPreferences.setMockInitialValues({
      'oil_reminder_cars_acc_$gone': '[]',
      'oil_reminder_reminders_acc_$gone': '[]',
      'oil_sync_outbox_acc_$gone': '[]',
      'oil_workshop_outbox_$shop': '[]',
      'oil_reminder_cars_acc_$kept': '[]',
      'oil_reminder_active_account_id_v1': gone,
    });
    await StorageService().purgeAccountData(gone, workshopId: shop);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getKeys().where((k) => k.contains(gone)), isEmpty);
    expect(prefs.getKeys().where((k) => k.contains(shop)), isEmpty);
    expect(prefs.containsKey('oil_reminder_cars_acc_$kept'), isTrue);
    expect(prefs.getString('oil_reminder_active_account_id_v1'), isNull);
  });
}
