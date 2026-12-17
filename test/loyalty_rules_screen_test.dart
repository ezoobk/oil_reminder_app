import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oil_reminder_app/features/workshop/models/workshop_models.dart';
import 'package:oil_reminder_app/features/workshop/screens/loyalty_rules_screen.dart';
import 'package:oil_reminder_app/features/workshop/services/workshop_remote.dart';
import 'package:oil_reminder_app/theme/addad_theme.dart';

void main() {
  final workshop = WorkshopProfile(
    id: 'ws-1',
    shopName: 'مركز النخبة',
    createdAt: DateTime(2026, 1, 1),
  );
  final gift = LoyaltyRule(
    id: 'r1',
    workshopId: 'ws-1',
    title: 'فلتر',
    requiredVisits: 5,
    rewardType: LoyaltyRewardType.freeGift,
    giftTitle: 'فلتر زيت مجاني',
    createdAt: DateTime(2026, 1, 1),
  );

  final settingsSaves = <LoyaltyCardSettings>[];

  Future<List<List<LoyaltyRule>>> pump(WidgetTester tester,
      {bool owner = true, List<LoyaltyRule>? rules}) async {
    final saves = <List<LoyaltyRule>>[];
    settingsSaves.clear();
    tester.view.physicalSize = const Size(390, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: AddadTheme.light(),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: LoyaltyRulesScreen(
          workshop: workshop,
          isOwner: owner,
          rules: rules ?? [gift],
          records: const [],
          onRulesChanged: saves.add,
          onCardSettingsChanged: settingsSaves.add,
        ),
      ),
    ));
    return saves;
  }

  testWidgets('preview and reward card follow the saved rule', (tester) async {
    await pump(tester);
    expect(find.text('هكذا يراها زبونك'), findsOneWidget);
    expect(find.text('مركز النخبة · بطاقة الولاء'), findsOneWidget);
    expect(find.text('الزيارة 5: فلتر زيت مجاني · تتكرر'), findsOneWidget);
    expect(find.text('المكافأة: فلتر زيت مجاني'), findsOneWidget);
    expect(find.text('البطاقة محفوظة'), findsOneWidget);
  });

  testWidgets('edits stay a draft until «حفظ البطاقة»', (tester) async {
    final saves = await pump(tester);
    await tester.enterText(find.widgetWithText(TextField, '5'), '4');
    await tester.tap(find.text('خصم %'));
    await tester.pump();
    await tester.enterText(find.byType(TextField).at(1), '15');
    await tester.pump();
    expect(saves, isEmpty);
    expect(find.text('الزيارة 4: خصم 15% · تتكرر'), findsOneWidget);

    await tester.tap(find.text('+ مكافأة أخرى (مثال: كل 10 زيارات خصم 10%)'));
    await tester.pump();
    await tester.tap(find.text('حفظ البطاقة'));
    await tester.pump();
    expect(saves, hasLength(1));
    final saved = saves.single;
    expect(saved, hasLength(2));
    expect(saved[0].id, 'r1');
    expect(saved[0].requiredVisits, 4);
    expect(saved[0].rewardType, LoyaltyRewardType.percentageDiscount);
    expect(saved[0].discountValue, 15);
    expect(saved[0].title, 'خصم 15%');
    expect(saved[1].requiredVisits, 10);
    expect(saved[1].discountValue, 10);
  });

  testWidgets('invalid values block saving', (tester) async {
    final saves = await pump(tester);
    await tester.enterText(find.widgetWithText(TextField, '5'), '0');
    await tester.pump();
    await tester.tap(find.text('حفظ البطاقة'));
    await tester.pump();
    expect(saves, isEmpty);
    expect(find.text('المكافأة 1: رقم الزيارة: 1 فأكثر'), findsOneWidget);
  });

  testWidgets('deleting a reward and saving removes it', (tester) async {
    final saves = await pump(tester);
    await tester.tap(find.text('حذف المكافأة'));
    await tester.pump();
    await tester.tap(find.text('حفظ البطاقة'));
    await tester.pump();
    expect(saves.single, isEmpty);
  });

  testWidgets('staff see the card read-only', (tester) async {
    await pump(tester, owner: false);
    expect(find.text('حفظ البطاقة'), findsNothing);
    expect(find.text('حذف المكافأة'), findsNothing);
    expect(find.text('صاحب الورشة وحده يعدّل البطاقة.'), findsOneWidget);
  });

  testWidgets('card rules are saved with «حفظ البطاقة»', (tester) async {
    final saves = await pump(tester);
    expect(find.text('تغيير زيت فقط'), findsOneWidget);
    await tester.tap(find.text('أي خدمة'));
    await tester.tap(find.text('6 أشهر'));
    await tester.tap(find.text('لكل زبون'));
    await tester.pump();
    expect(settingsSaves, isEmpty);
    await tester.tap(find.text('حفظ البطاقة'));
    await tester.pump();
    expect(settingsSaves, hasLength(1));
    expect(settingsSaves.single.anyService, isTrue);
    expect(settingsSaves.single.expiryMonths, 6);
    expect(settingsSaves.single.scope, LoyaltyTrackingScope.perCustomer);
    // Rewards were not touched, so they are not re-sent.
    expect(saves, isEmpty);
  });
}
