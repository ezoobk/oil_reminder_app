import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oil_reminder_app/main.dart';
import 'package:oil_reminder_app/models/oil_reminder_config.dart';
import 'package:oil_reminder_app/screens/car_form_screen.dart';
import 'package:oil_reminder_app/screens/dashboard_screen.dart';
import 'package:oil_reminder_app/screens/history_screen.dart';
import 'package:oil_reminder_app/screens/settings_screen.dart';
import 'package:oil_reminder_app/widgets/addad_brand.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The model is picked from the make's list; the current reading is required.
Future<void> _pickModel(WidgetTester tester, String model,
    {String currentKm = '50000'}) async {
  final dropdown = find.byType(DropdownButtonFormField<String>).at(1);
  await tester.ensureVisible(dropdown);
  await tester.tap(dropdown);
  await tester.pumpAndSettle();
  await tester.tap(find.text(model).last);
  await tester.pumpAndSettle();
  await tester.enterText(
    find.widgetWithText(TextFormField, 'العداد الحالي (كم) *'),
    currentKm,
  );
}

Future<void> _loginWithDemo(WidgetTester tester) async {
  await tester.ensureVisible(find.text('الدخول بالحساب التجريبي'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('الدخول بالحساب التجريبي'));
  await tester.pumpAndSettle();
}

/// The home pager's "car X of Y" indicator.
Finder _pagerAt(int index, int total) => find.byWidgetPredicate(
      (w) => w is Semantics && w.properties.label == 'السيارة $index من $total',
    );

Widget _wrapWithMaterialApp(Widget child) {
  return MaterialApp(
    locale: const Locale('ar'),
    supportedLocales: const [Locale('ar'), Locale('en')],
    localizationsDelegates: const [
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    home: child,
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('MainShell renders bottom navigation and switches tabs',
      (WidgetTester tester) async {
    await tester.pumpWidget(const OilReminderApp());
    await tester.pumpAndSettle();
    await _loginWithDemo(tester);

    expect(find.byType(NavigationBar), findsOneWidget);
    final myCarsTab = find.descendant(
      of: find.byType(NavigationBar),
      matching: find.text('سياراتي'),
    );
    final historyTab = find.descendant(
      of: find.byType(NavigationBar),
      matching: find.text('السجل'),
    );
    final settingsTab = find.descendant(
      of: find.byType(NavigationBar),
      matching: find.text('الإعدادات'),
    );
    expect(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('الرئيسية'),
      ),
      findsOneWidget,
    );
    expect(myCarsTab, findsOneWidget);
    expect(historyTab, findsNothing);
    expect(settingsTab, findsOneWidget);
    expect(find.text('عدّاد'), findsOneWidget);

    await tester.tap(myCarsTab);
    await tester.pumpAndSettle();
    expect(find.text('إضافة سيارة'), findsOneWidget);

    // History button is located in MyCarsScreen top-left AppBar actions (in RTL).
    final historyButton = find.descendant(
      of: find.byType(AppBar),
      matching: find.text('السجل'),
    );
    expect(historyButton, findsOneWidget);
    final titleCenter = tester.getCenter(
      find.descendant(of: find.byType(AppBar), matching: find.text('سياراتي')),
    );
    final buttonCenter = tester.getCenter(historyButton);
    expect(buttonCenter.dx, lessThan(titleCenter.dx));
    expect(buttonCenter.dy, lessThan(80));

    await tester.tap(historyButton);
    await tester.pumpAndSettle();
    expect(find.text('سجل الصيانة'), findsOneWidget);

    await tester.tap(
      find.descendant(
        of: find.byType(HistoryScreen),
        matching: find.byType(BackButton),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(settingsTab);
    await tester.pumpAndSettle();
    expect(find.text('تعديل بيانات الحساب'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(SettingsScreen),
        matching: find.text('المنبهات المخصصة'),
      ),
      findsNothing,
    );
  });

  testWidgets('Can add a car in My Cars and swipe between car cards on Home',
      (WidgetTester tester) async {
    await tester.pumpWidget(const OilReminderApp());
    await tester.pumpAndSettle();
    await _loginWithDemo(tester);

    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('سياراتي'),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('إضافة سيارة'));
    await tester.pumpAndSettle();

    expect(find.text('إضافة سيارة جديدة'), findsOneWidget);

    // Select mandatory Make (الماركة), Model (الموديل), and Year (سنة الصنع).
    await tester.tap(find.byType(DropdownButtonFormField<String>).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('تويوتا (Toyota)').last);
    await tester.pumpAndSettle();

    await _pickModel(tester, 'كامري');
    await tester.enterText(
      find.widgetWithText(TextFormField, 'السنة *'),
      '2024',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'اسم مخصص للسيارة (اختياري)'),
      'كامري 2024',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'رقم اللوحة'),
      'أ ب ج 2024',
    );

    await tester.pumpAndSettle();
    await tester.drag(
      find.byType(SingleChildScrollView).last,
      const Offset(0, -1200),
    );
    await tester.pumpAndSettle();
    await tester.drag(
      find.byType(SingleChildScrollView).last,
      const Offset(0, -1200),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('إضافة السيارة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('إضافة السيارة'));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('كامري 2024'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('كامري 2024'), findsWidgets);

    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('الرئيسية'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(PageView), findsOneWidget);
    expect(_pagerAt(3, 3), findsOneWidget);

    await tester.drag(find.byType(PageView), const Offset(-600, 0));
    await tester.pumpAndSettle();

    expect(_pagerAt(2, 3), findsOneWidget);
  });

  testWidgets('CarFormScreen supports editing an existing car',
      (WidgetTester tester) async {
    final car = OilReminderConfig.initial().copyWith(carName: 'كورولا');
    await tester.pumpWidget(
      _wrapWithMaterialApp(CarFormScreen(initialCar: car)),
    );
    await tester.pumpAndSettle();

    expect(find.text('تعديل بيانات السيارة'), findsOneWidget);
    expect(find.text('كورولا'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('5,000 كم'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('5,000 كم'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('حفظ التعديلات'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('حفظ التعديلات'), findsOneWidget);
  });

  testWidgets('HistoryScreen renders empty state when there are no entries',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      _wrapWithMaterialApp(
        HistoryScreen(
          cars: [OilReminderConfig.initial()],
          onDeleteEntry: (_, __) {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('سجل الصيانة'), findsOneWidget);
    expect(find.textContaining('لا توجد تغييرات مسجلة بعد'), findsOneWidget);
  });

  testWidgets(
      'Dashboard card hides date progress bar and places odometer button inside mileage box',
      (WidgetTester tester) async {
    final car = OilReminderConfig.initial();
    await tester.pumpWidget(
      _wrapWithMaterialApp(
        DashboardScreen(
          cars: [car],
          selectedIndex: 0,
          onSelectedIndexChanged: (_) {},
          onCarUpdated: (_) {},
          onEditCar: (_) {},
          onAddCar: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    // The next-change panel: odometer arc, distance and date lines, status
    // word, and the odometer button inside the panel.
    expect(find.byType(OdometerGauge), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(find.text('تغيير الزيت القادم'), findsOneWidget);
    expect(find.byType(StatusBadge), findsOneWidget);
    expect(find.textContaining('حسب المسافة'), findsOneWidget);
    expect(find.textContaining('حسب التاريخ'), findsOneWidget);
    expect(find.text('تحديث قراءة العداد'), findsOneWidget);
  });

  testWidgets(
      'Oil change dialog uses ComboBoxes, requires viscosity, auto-fills last values, and saves filter checkboxes',
      (WidgetTester tester) async {
    OilReminderConfig currentCar = OilReminderConfig.initial().copyWith(
      oilBrand: '',
      oilType: '',
    );

    await tester.pumpWidget(
      _wrapWithMaterialApp(
        StatefulBuilder(
          builder: (context, setState) {
            return DashboardScreen(
              cars: [currentCar],
              selectedIndex: 0,
              onSelectedIndexChanged: (_) {},
              onCarUpdated: (updated) {
                setState(() => currentCar = updated);
              },
              onEditCar: (_) {},
              onAddCar: () {},
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('تم تغيير الزيت الآن'));
    await tester.tap(find.text('تم تغيير الزيت الآن'));
    await tester.pumpAndSettle();

    // Confirming without choosing viscosity triggers required validation.
    await tester.tap(find.text('حفظ وإعادة ضبط المنبه'));
    await tester.pumpAndSettle();
    expect(find.text('يرجى اختيار نوع / لزوجة الزيت'), findsOneWidget);

    // Select oil brand from ComboBox.
    final comboBoxes = find.byType(DropdownButtonFormField<String>);
    expect(comboBoxes, findsNWidgets(2));

    await tester.tap(comboBoxes.at(0));
    await tester.pumpAndSettle();
    await tester.tap(find.text('موبيل 1 (Mobil 1)').last);
    await tester.pumpAndSettle();

    // Select oil viscosity from ComboBox.
    await tester.tap(comboBoxes.at(1));
    await tester.pumpAndSettle();
    await tester.tap(find.text('0W-20').last);
    await tester.pumpAndSettle();

    // Check both oil filter and air filter checkboxes.
    await tester.ensureVisible(find.text('فلتر الزيت'));
    await tester.tap(find.text('فلتر الزيت'));
    await tester.ensureVisible(find.text('فلتر الهواء'));
    await tester.tap(find.text('فلتر الهواء'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('حفظ وإعادة ضبط المنبه'));
    await tester.pumpAndSettle();

    expect(currentCar.oilBrand, 'موبيل 1 (Mobil 1)');
    expect(currentCar.oilType, '0W-20');
    expect(currentCar.history, hasLength(1));
    expect(currentCar.history.first.oilBrand, 'موبيل 1 (Mobil 1)');
    expect(currentCar.history.first.oilType, '0W-20');
    expect(currentCar.history.first.oilFilterChanged, isTrue);
    expect(currentCar.history.first.airFilterChanged, isTrue);

    // Re-open dialog and confirm brand & viscosity auto-fill from last change.
    await tester.tap(find.text('تم تغيير الزيت الآن'));
    await tester.pumpAndSettle();

    expect(find.text('موبيل 1 (Mobil 1)'), findsWidgets);
    expect(find.text('0W-20'), findsWidgets);

    final checkboxes = tester
        .widgetList<CheckboxListTile>(find.byType(CheckboxListTile))
        .toList();
    expect(checkboxes, hasLength(2));
    expect(checkboxes[0].value, isFalse);
    expect(checkboxes[1].value, isFalse);
  });

  testWidgets(
      'CarFormScreen enforces mandatory make, model, year and allows optional plate, VIN, and expiry dates',
      (WidgetTester tester) async {
    OilReminderConfig? savedCar;

    await tester.pumpWidget(
      _wrapWithMaterialApp(
        Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () async {
                  savedCar =
                      await Navigator.of(context).push<OilReminderConfig>(
                    MaterialPageRoute(builder: (_) => const CarFormScreen()),
                  );
                },
                child: const Text('فتح النموذج'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('فتح النموذج'));
    await tester.pumpAndSettle();

    // Try saving without mandatory fields.
    await tester.drag(
      find.byType(SingleChildScrollView).last,
      const Offset(0, -1200),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('إضافة السيارة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('إضافة السيارة'));
    await tester.pumpAndSettle();

    expect(savedCar, isNull);
    await tester.ensureVisible(
      find.text('يرجى اختيار نوع السيارة (الماركة)'),
    );
    await tester.pumpAndSettle();
    expect(find.text('يرجى اختيار نوع السيارة (الماركة)'), findsOneWidget);
    expect(find.text('أدخل موديل السيارة'), findsOneWidget);
    expect(
      find.text('أدخل رقم اللوحة أو رقم الشاصي لإنشاء رمز QR للسيارة'),
      findsNWidgets(2),
    );

    // Fill mandatory make, model, and year.
    await tester
        .ensureVisible(find.byType(DropdownButtonFormField<String>).first);
    await tester.tap(find.byType(DropdownButtonFormField<String>).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('هيونداي (Hyundai)').last);
    await tester.pumpAndSettle();

    await _pickModel(tester, 'إلنترا');
    await tester.enterText(
      find.widgetWithText(TextFormField, 'السنة *'),
      '2023',
    );

    // Fill plate and VIN (either one satisfies the mandatory rule).
    await tester.ensureVisible(
      find.widgetWithText(TextFormField, 'رقم اللوحة'),
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'رقم اللوحة'),
      'د هـ و 5678',
    );
    await tester.ensureVisible(
      find.widgetWithText(TextFormField, 'رقم الشاصي'),
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'رقم الشاصي'),
      'kmhd84lf8pu123456',
    );

    // Close the keyboard, or the focused field keeps scrolling back into view.
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();

    // Pick validity dates for التأمين, الفحص الفني, and دمغة الجول.
    for (final label in [
      'صلاحية التأمين',
      'صلاحية الفحص الفني',
      'صلاحية دمغة الجول'
    ]) {
      await tester.ensureVisible(find.text(label));
      await tester.pumpAndSettle();
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      await tester.tap(
        find
            .descendant(
              of: find.byType(DatePickerDialog),
              matching: find.byType(TextButton),
            )
            .last,
      );
      await tester.pumpAndSettle();
    }

    await tester.drag(
      find.byType(SingleChildScrollView).last,
      const Offset(0, -1200),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('إضافة السيارة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('إضافة السيارة'));
    await tester.pumpAndSettle();

    expect(savedCar, isNotNull);
    expect(savedCar!.make, 'هيونداي (Hyundai)');
    expect(savedCar!.model, 'إلنترا');
    expect(savedCar!.manufactureYear, 2023);
    expect(savedCar!.carName, 'هيونداي إلنترا 2023');
    expect(savedCar!.plateNumber, 'د هـ و 5678');
    expect(savedCar!.vin, 'KMHD84LF8PU123456');
    expect(savedCar!.insuranceExpiryDate, isNotNull);
    expect(savedCar!.inspectionExpiryDate, isNotNull);
    expect(savedCar!.roadStampExpiryDate, isNotNull);
  });

  testWidgets(
      'Dashboard card hides hero banner, has no inner scroll, and shows horizontal icon-only document validity pills',
      (WidgetTester tester) async {
    final car = OilReminderConfig.initial().copyWith(
      carName: 'تويوتا (Toyota) كورولا 2021',
      make: 'تويوتا (Toyota)',
      model: 'كورولا',
      manufactureYear: 2021,
      plateNumber: '1234 أ ب',
      vin: 'JTDBU4EE9A9123456',
      insuranceExpiryDate: DateTime.now().add(const Duration(days: 60)),
      inspectionExpiryDate: DateTime.now().add(const Duration(days: 10)),
      roadStampExpiryDate: DateTime.now().subtract(const Duration(days: 5)),
    );

    await tester.pumpWidget(
      _wrapWithMaterialApp(
        DashboardScreen(
          cars: [car],
          selectedIndex: 0,
          onSelectedIndexChanged: (_) {},
          onCarUpdated: (_) {},
          onEditCar: (_) {},
          onAddCar: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    // The plate is shown; the VIN only when there is no plate.
    expect(find.text('اللوحة \u20661234 أ ب\u2069'), findsOneWidget);
    expect(find.textContaining('JTDBU4EE9A9123456'), findsNothing);

    // Hero status banner and trigger label are removed; only oil type remains.
    expect(find.text('زيت السيارة بحالة جيدة'), findsNothing);
    expect(find.textContaining('المؤشر الأقرب'), findsNothing);
    expect(find.text('5W-30'), findsOneWidget);

    // Card itself has no inner SingleChildScrollView inside PageView.
    expect(
      find.descendant(
        of: find.byType(PageView),
        matching: find.byType(SingleChildScrollView),
      ),
      findsNothing,
    );

    // Document validity grouping box is removed; each pill displays its title
    // on top and icon + remaining/expired days below, aligned horizontally.
    expect(find.text('تواريخ الصلاحيات'), findsNothing);
    expect(find.text('التأمين'), findsOneWidget);
    expect(find.text('الفحص الفني'), findsOneWidget);
    expect(find.text('دمغة الجول'), findsOneWidget);

    expect(find.text('باقٍ 60 يوماً'), findsOneWidget);
    expect(find.text('باقٍ 10 أيام'), findsOneWidget);
    expect(find.text('منتهية منذ 5 أيام'), findsOneWidget);

    // Title above the days, and the three tiles on one row.
    expect(
      tester.getCenter(find.text('التأمين')).dy,
      lessThan(tester.getCenter(find.text('باقٍ 60 يوماً')).dy),
    );
    final y1 = tester.getCenter(find.text('التأمين')).dy;
    final y2 = tester.getCenter(find.text('الفحص الفني')).dy;
    final y3 = tester.getCenter(find.text('دمغة الجول')).dy;
    expect((y1 - y2).abs(), lessThan(2.0));
    expect((y2 - y3).abs(), lessThan(2.0));

    // QR code is NOT displayed inline on the card; a small icon button opens
    // it in «رمز سيارتك», which shows no username, car id or VIN.
    expect(find.byType(QrImageView), findsNothing);
    expect(find.byTooltip('عرض رمز QR للسيارة'), findsOneWidget);

    await tester.tap(find.byTooltip('عرض رمز QR للسيارة'));
    await tester.pumpAndSettle();

    expect(find.text('رمز سيارتك'), findsOneWidget);
    expect(find.byType(QrImageView), findsOneWidget);
    expect(find.textContaining('@demo'), findsNothing);
    expect(find.textContaining(car.id), findsNothing);

    await tester.tap(find.byTooltip('إغلاق'));
    await tester.pumpAndSettle();
    expect(find.text('رمز سيارتك'), findsNothing);
  });

  testWidgets(
      'SettingsScreen customizes account while MyCarsScreen outer card creates custom reminders by mileage, date, or both',
      (WidgetTester tester) async {
    await tester.pumpWidget(const OilReminderApp());
    await tester.pumpAndSettle();
    await _loginWithDemo(tester);

    // Navigate to Settings tab.
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('الإعدادات'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('حساب تجريبي'), findsOneWidget);
    expect(find.text('@demo'), findsOneWidget);
    // Custom reminders are created from My Cars, not from Settings.
    expect(
      find.descendant(
        of: find.byType(SettingsScreen),
        matching: find.textContaining('إضافة منبه'),
      ),
      findsNothing,
    );

    // Customize user account.
    await tester.tap(find.text('تعديل بيانات الحساب'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextFormField, 'الاسم *'),
      'خالد العتيبي',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'رقم الجوال *'),
      '0921112233',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'المدينة (اختياري)'),
      'جدة',
    );
    await tester.tap(find.text('حفظ'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    expect(find.text('خالد العتيبي'), findsOneWidget);
    expect(find.textContaining('0921112233'), findsOneWidget);
    expect(find.textContaining('جدة'), findsOneWidget);

    // Navigate to My Cars tab to create custom reminders from the outer car card.
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('سياراتي'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byTooltip('إضافة منبه مخصص'), findsWidgets);

    // Add a mileage-only custom reminder from the first car card.
    await tester.ensureVisible(find.byTooltip('إضافة منبه مخصص').first);
    await tester.tap(find.byTooltip('إضافة منبه مخصص').first);
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextFormField, 'عنوان المنبه *'),
      'تغيير الفحمات',
    );
    await tester.tap(find.text('قراءة العداد'));
    await tester.pumpAndSettle();
    expect(find.text('التاريخ المستهدف'), findsNothing);

    await tester.drag(
      find.byType(SingleChildScrollView).last,
      const Offset(0, -500),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('+10,000 كم'));
    await tester.tap(find.text('+10,000 كم'));
    await tester.pumpAndSettle();

    await tester.drag(
      find.byType(SingleChildScrollView).last,
      const Offset(0, -500),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('حفظ المنبه'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    // Add a date-only custom reminder from the first car card.
    await tester.ensureVisible(find.byTooltip('إضافة منبه مخصص').first);
    await tester.tap(find.byTooltip('إضافة منبه مخصص').first);
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextFormField, 'عنوان المنبه *'),
      'تجديد رخصة القيادة',
    );
    await tester.tap(find.text('التاريخ'));
    await tester.pumpAndSettle();
    expect(find.text('قراءة العداد المستهدفة (كم) *'), findsNothing);

    await tester.drag(
      find.byType(SingleChildScrollView).last,
      const Offset(0, -600),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('حفظ المنبه'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    // Add a combined (both) custom reminder from the first car card.
    await tester.ensureVisible(find.byTooltip('إضافة منبه مخصص').first);
    await tester.tap(find.byTooltip('إضافة منبه مخصص').first);
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextFormField, 'عنوان المنبه *'),
      'تغيير زيت القير',
    );
    await tester.tap(find.text('كلاهما'));
    await tester.pumpAndSettle();
    expect(find.text('قراءة العداد المستهدفة (كم) *'), findsOneWidget);
    expect(find.text('التاريخ المستهدف'), findsOneWidget);

    await tester.drag(
      find.byType(SingleChildScrollView).last,
      const Offset(0, -800),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('حفظ المنبه'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    // Verify SettingsScreen no longer displays custom reminders management/creation.
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('الإعدادات'),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(SettingsScreen),
        matching: find.text('المنبهات المخصصة'),
      ),
      findsNothing,
    );

    // Verify Dashboard shows active custom reminders banner for the car
    // (1 default reminder + 3 newly added reminders = 4).
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('الرئيسية'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('منبهات مخصصة نشطة: 4'), findsOneWidget);

    // Tapping the custom reminders banner on Home opens a popup with reminder details.
    await tester.ensureVisible(find.text('منبهات مخصصة نشطة: 4'));
    await tester.tap(find.text('منبهات مخصصة نشطة: 4'));
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.textContaining('المنبهات المخصصة -'), findsOneWidget);
    expect(find.text('تغيير الفحمات'), findsOneWidget);
    expect(find.text('تجديد رخصة القيادة'), findsOneWidget);
    expect(find.text('تغيير زيت القير'), findsOneWidget);
    expect(find.text('تغيير البواجي'), findsOneWidget);
    expect(find.textContaining('110,000 كم'), findsOneWidget);
    expect(find.text('إدارة في الإعدادات'), findsNothing);

    await tester.tap(find.text('إغلاق'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets(
      'Fresh app launch seeds at least two populated cars and one custom reminder',
      (WidgetTester tester) async {
    await tester.pumpWidget(const OilReminderApp());
    await tester.pumpAndSettle();
    await _loginWithDemo(tester);

    // Dashboard starts with 2 default cars and an active custom reminder banner.
    expect(_pagerAt(1, 2), findsOneWidget);
    expect(find.text('تويوتا كامري 2023'), findsWidgets);
    expect(find.text('منبهات مخصصة نشطة: 1'), findsOneWidget);

    // Tapping the banner on Card 1 opens popup with seeded reminder.
    await tester.ensureVisible(find.text('منبهات مخصصة نشطة: 1'));
    await tester.tap(find.text('منبهات مخصصة نشطة: 1'));
    await tester.pumpAndSettle();
    expect(find.text('تغيير البواجي'), findsOneWidget);
    await tester.tap(find.text('إغلاق'));
    await tester.pumpAndSettle();

    // Switch to the second default car.
    await tester.ensureVisible(find.byType(PageView));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(PageView), const Offset(600, 0));
    await tester.pumpAndSettle();
    expect(_pagerAt(2, 2), findsOneWidget);
    expect(find.text('هيونداي إلنترا 2021'), findsWidgets);
    expect(find.text('منبهات مخصصة: 1 يقترب موعده'), findsOneWidget);

    // Tapping the banner on Card 2 opens popup with seeded reminder.
    await tester.ensureVisible(find.text('منبهات مخصصة: 1 يقترب موعده'));
    await tester.tap(find.text('منبهات مخصصة: 1 يقترب موعده'));
    await tester.pumpAndSettle();
    expect(find.text('تدوير الإطارات'), findsOneWidget);
    await tester.tap(find.text('إغلاق'));
    await tester.pumpAndSettle();

    // Open History from the top-left button in My Cars screen.
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('سياراتي'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(AppBar),
        matching: find.text('السجل'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('97,000 كم'), findsOneWidget);
    expect(find.text('60,000 كم'), findsOneWidget);

    await tester.tap(
      find.descendant(
        of: find.byType(HistoryScreen),
        matching: find.byType(BackButton),
      ),
    );
    await tester.pumpAndSettle();
  });

  testWidgets(
      'CarFormScreen succeeds with only VIN (plate empty) and MyCars renders unique barcodes',
      (WidgetTester tester) async {
    OilReminderConfig? savedCar;

    await tester.pumpWidget(
      _wrapWithMaterialApp(
        Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () async {
                  savedCar =
                      await Navigator.of(context).push<OilReminderConfig>(
                    MaterialPageRoute(builder: (_) => const CarFormScreen()),
                  );
                },
                child: const Text('فتح'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('فتح'));
    await tester.pumpAndSettle();

    await tester.tap(find.byType(DropdownButtonFormField<String>).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('نيسان (Nissan)').last);
    await tester.pumpAndSettle();

    await _pickModel(tester, 'صني');
    await tester.enterText(
      find.widgetWithText(TextFormField, 'السنة *'),
      '2022',
    );

    // Enter only VIN (leave license plate empty).
    await tester
        .ensureVisible(find.widgetWithText(TextFormField, 'رقم الشاصي'));
    await tester.enterText(
      find.widgetWithText(TextFormField, 'رقم الشاصي'),
      '3N1CN7AP9FL123456',
    );

    await tester.drag(
      find.byType(SingleChildScrollView).last,
      const Offset(0, -1200),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('إضافة السيارة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('إضافة السيارة'));
    await tester.pumpAndSettle();

    expect(savedCar, isNotNull);
    expect(savedCar!.plateNumber, isEmpty);
    expect(savedCar!.vin, '3N1CN7AP9FL123456');

    // Verify full app MyCars tab displays QR icon buttons (without inline QR).
    await tester.pumpWidget(const OilReminderApp());
    await tester.pumpAndSettle();
    await _loginWithDemo(tester);

    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('سياراتي'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(QrImageView), findsNothing);
    expect(find.byTooltip('عرض رمز QR للسيارة'), findsWidgets);
  });

  testWidgets(
      'AuthScreen supports creating a new account, isolating its cars, logging out, and switching to demo account',
      (WidgetTester tester) async {
    await tester.pumpWidget(const OilReminderApp());
    await tester.pumpAndSettle();

    // Starts on Login screen.
    expect(find.text('تسجيل الدخول'), findsWidgets);
    expect(find.text('الدخول بالحساب التجريبي'), findsOneWidget);

    // Switch to Create Account.
    await tester.ensureVisible(find.text('إنشاء حساب جديد'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('إنشاء حساب جديد'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextFormField, 'اسم المستخدم *'),
      'omar99',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'الاسم الكامل *'),
      'عمر السالم',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'كلمة المرور *'),
      'pass1234',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'تأكيد كلمة المرور *'),
      'pass1234',
    );

    await tester.enterText(
      find.widgetWithText(TextFormField, 'رقم الجوال *'),
      '0913334455',
    );
    await tester.ensureVisible(find.text('إنشاء الحساب والدخول'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('إنشاء الحساب والدخول'));
    await tester.pumpAndSettle();

    // New user starts with an isolated empty dashboard.
    expect(find.text('أضف سيارتك الأولى'), findsOneWidget);

    // Settings displays @omar99 and allows logging out.
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('الإعدادات'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('عمر السالم'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(SettingsScreen),
        matching: find.text('@omar99'),
      ),
      findsWidgets,
    );

    // The sign-up message with the username covers the bottom for 8 s.
    ScaffoldMessenger.of(tester.element(find.byType(SettingsScreen)))
        .clearSnackBars();
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('تسجيل الخروج / تبديل الحساب'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('تسجيل الخروج / تبديل الحساب'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.widgetWithText(FilledButton, 'تسجيل الخروج'),
      ),
    );
    await tester.pumpAndSettle();

    // Back on AuthScreen, log in with Demo account and see seeded cars.
    expect(find.text('الدخول بالحساب التجريبي'), findsOneWidget);
    await _loginWithDemo(tester);
    expect(_pagerAt(1, 2), findsOneWidget);
  });
}
