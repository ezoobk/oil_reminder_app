import 'dart:async';

import 'package:flutter/material.dart';
import '../theme/addad_theme.dart';
import '../widgets/missing_phone_prompt.dart';
import '../services/remote_auth_service.dart';
import '../config/feature_flags.dart';
import '../models/oil_reminder_config.dart';
import '../models/user_settings.dart';
import '../features/workshop/services/customer_workshop.dart';
import '../features/workshop/services/customer_workshop_remote.dart';
import '../services/analytics_service.dart';
import '../services/car_outbox.dart';
import '../services/car_sync_service.dart';
import '../widgets/change_workshop_sheet.dart';
import '../services/notification_service.dart';
import '../services/storage_service.dart';
import 'car_form_screen.dart';
import 'custom_reminder_form_screen.dart';
import 'dashboard_screen.dart';
import 'history_screen.dart';
import 'my_cars_screen.dart';
import 'my_workshop_screen.dart';
import 'settings_screen.dart';
import '../features/fleet/screens/fleet_expenses_screen.dart';
import '../features/fleet/screens/fleet_summary_screen.dart';
import '../features/fleet/screens/fleet_vehicle_screen.dart';
import '../features/fleet/screens/fleet_vehicles_screen.dart';
import '../features/fleet/screens/shared_vehicles_screen.dart';
import '../features/fleet/models/fleet_pricing.dart';
import '../features/fleet/services/fleet_expense_service.dart';
import '../features/fleet/services/fleet_profile_store.dart';
import 'shops_screen.dart';

class MainShell extends StatefulWidget {
  const MainShell({
    super.key,
    required this.account,
    required this.onAccountUpdated,
    required this.onLoggedOut,
    this.onThemePreferenceChanged,
    this.carSync,
    this.workshopRemote,
  });

  final UserAccount account;
  final ValueChanged<UserAccount> onAccountUpdated;
  final VoidCallback onLoggedOut;
  final ValueChanged<AppThemePreference>? onThemePreferenceChanged;

  /// Overridden in tests.
  final CarSyncService? carSync;

  /// Overridden in tests.
  final CustomerWorkshopRemote? workshopRemote;

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> with WidgetsBindingObserver {
  static const Duration _retryDelay = Duration(seconds: 60);

  final StorageService _storage = StorageService();
  late final CarSyncService _carSync = widget.carSync ?? CarSyncService();
  late final CustomerWorkshopRemote _workshopRemote =
      widget.workshopRemote ?? const SupabaseCustomerWorkshopRemote();

  /// The cars' workshop links on the server; null in local mode or until
  /// they are first read.
  List<ServerWorkshopLink>? _serverLinks;
  Timer? _retryTimer;
  bool _hasUnsentChanges = false;

  /// Cars the server refused; they need correcting, not a connection.
  List<String> _refusedCarNames = const [];

  late UserAccount _account;
  List<OilReminderConfig> _cars = [];
  late UserProfile _profile;
  List<CustomReminder> _customReminders = [];
  bool _loading = true;
  int _tabIndex = 0;
  int _selectedCarIndex = 0;

  /// A fleet account sees the fleet screens over the same cars.
  bool get _isFleet => _account.isFleet;
  FleetExpenseService? _expenses;
  FleetProfile _fleetProfile = const FleetProfile();
  FleetPricing _fleetPricing = const FleetPricing();

  /// For pages pushed over the shell (the fleet's vehicle page).
  final ValueNotifier<List<OilReminderConfig>> _carsNotifier =
      ValueNotifier(const []);

  @override
  void initState() {
    super.initState();
    _account = widget.account;
    _profile = widget.account.profile;
    WidgetsBinding.instance.addObserver(this);
    _initApp();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _retryTimer?.cancel();
    _carsNotifier.dispose();
    _expenses?.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_loading) _syncCars();
  }

  bool get _linksOnServer =>
      _workshopRemote.isEnabled && CarOutbox.isServerId(_account.id);

  /// Reads which workshop each car is linked to, and pending requests.
  /// Keeps the last answer when the server cannot be reached.
  Future<void> _refreshWorkshopLinks() async {
    if (!_linksOnServer) return;
    try {
      final links = await _workshopRemote.fetchLinks();
      if (mounted) setState(() => _serverLinks = links);
      // The server is reachable: send reviews written offline.
      await const PendingReviews().flush(_workshopRemote);
    } catch (e) {
      debugPrint('MainShell: workshop links not refreshed: $e');
    }
  }

  CustomerWorkshopView _workshopViewFor(OilReminderConfig car) =>
      CustomerWorkshopView.resolve(car, _serverLinks);

  Future<void> _respondToChange(
    ServerWorkshopLink pending,
    ChangeWorkshopDecision decision,
  ) async {
    try {
      await _workshopRemote.respond(
        pending.linkId,
        approve: decision.approve,
        reason: decision.reason,
      );
    } catch (e) {
      _showMessage('لم يُرسل قرارك. تأكد من الاتصال وحاول مرة أخرى.');
      return;
    }
    await _refreshWorkshopLinks();
    await _syncCars();
    _showMessage(decision.approve
        ? 'أصبحت «${pending.workshop.shopName}» ورشة سيارتك.'
        : 'بقيت ورشتك كما هي.');
  }

  /// Sends local changes and shows cars changed on another device. Retries on
  /// its own while something is still waiting to be sent.
  Future<void> _syncCars() async {
    if (!_carSync.isEnabledFor(_account.id)) return;
    _retryTimer?.cancel();
    final result = await _carSync.sync(
      _account.id,
      // A form or dialog is open over this screen: merge on the next sync.
      canMerge: () => mounted && (ModalRoute.of(context)?.isCurrent ?? true),
    );
    if (!mounted) return;
    if (result.reachedServer) {
      unawaited(_expenses?.sync());
      unawaited(_refreshWorkshopLinks());
      unawaited(AnalyticsService.instance.logDueReminders(_cars));
    }
    final merged = result.mergedCars;
    final selectedId =
        _selectedCarIndex < _cars.length ? _cars[_selectedCarIndex].id : null;
    setState(() {
      _hasUnsentChanges = result.pendingCount > 0;
      _refusedCarNames = [
        for (final car in merged ?? _cars)
          if (result.refusedCarIds.contains(car.id)) car.carName,
      ];
      if (merged != null) {
        _cars = merged;
        final index = merged.indexWhere((car) => car.id == selectedId);
        _selectedCarIndex = index < 0 ? 0 : index;
      }
    });
    if (result.pendingCount > 0 || !result.reachedServer) {
      _retryTimer?.cancel();
      _retryTimer = Timer(_retryDelay, _syncCars);
    }
    if (merged != null) await _rescheduleNotifications(cars: merged);
  }

  Future<void> _initApp() async {
    if (_isFleet) {
      _expenses = FleetExpenseService(accountId: _account.id);
      try {
        await _expenses!.load();
        _fleetProfile = await FleetProfileStore.load(_account.id);
        unawaited(FleetProfileStore.refresh(_account.id).then((p) {
          if (p != null && mounted) setState(() => _fleetProfile = p);
          _noticeSuspension();
        }));
        unawaited(FleetPricingStore.load().then((p) {
          if (mounted) setState(() => _fleetPricing = p);
        }));
      } catch (e) {
        debugPrint('MainShell: fleet data not read: $e');
      }
    }
    try {
      await _carSync.prepare(_account.id);
      var cars = await _storage.loadCars(accountId: _account.id);
      if (cars.isEmpty && _carSync.isEnabledFor(_account.id)) {
        // New phone or reinstall: wait briefly for the cars on the server
        // instead of showing an empty garage.
        await _carSync
            .sync(_account.id)
            .timeout(const Duration(seconds: 8), onTimeout: CarSyncResult.new);
        cars = await _storage.loadCars(accountId: _account.id);
      }
      final profile = await _storage.loadUserProfile(accountId: _account.id);
      final customReminders = await _storage.loadCustomReminders(
        cars: cars,
        accountId: _account.id,
      );
      if (!mounted) return;
      setState(() {
        _cars = cars;
        _profile = profile;
        _account = _account.copyWith(profile: profile);
        _customReminders = customReminders;
        _selectedCarIndex = 0;
        _loading = false;
      });
      widget.onThemePreferenceChanged?.call(profile.themePreference);
      WidgetsBinding.instance.addPostFrameCallback((_) => _askPhoneIfMissing());
      if (profile.notificationsEnabled) {
        await NotificationService.instance.requestPermissions();
      }
      await _rescheduleNotifications(
        cars: cars,
        customReminders: customReminders,
        notificationsEnabled: profile.notificationsEnabled,
      );
      unawaited(_syncCars());
    } catch (_) {
      if (!mounted) return;
      setState(() {
        if (_cars.isEmpty && _account.isDemo) {
          _cars = OilReminderConfig.defaultSamples();
        }
        if (_customReminders.isEmpty && _account.isDemo) {
          _customReminders = CustomReminder.defaultSamples(cars: _cars);
        }
        _loading = false;
      });
    }
  }

  /// Accounts from before the phone was required (0016) add it now.
  Future<void> _askPhoneIfMissing() async {
    if (!mounted ||
        !RemoteAuthService.instance.hasSession ||
        _profile.phoneNumber.trim().isNotEmpty) {
      return;
    }
    final phone = await askForMissingPhone(
      context,
      displayName: _profile.displayName,
      city: _profile.city,
    );
    if (phone != null && mounted) {
      await _saveProfile(_profile.copyWith(phoneNumber: phone));
    }
  }

  Future<void> _rescheduleNotifications({
    List<OilReminderConfig>? cars,
    List<CustomReminder>? customReminders,
    bool? notificationsEnabled,
  }) {
    return NotificationService.instance.rescheduleAllCars(
      cars ?? _cars,
      customReminders: customReminders ?? _customReminders,
      notificationsEnabled:
          notificationsEnabled ?? _profile.notificationsEnabled,
    );
  }

  Future<void> _saveAndReschedule(
    List<OilReminderConfig> updatedCars, {
    Set<String> deletedCarIds = const {},
    Set<String> deletedEntryIds = const {},
  }) async {
    setState(() {
      _cars = updatedCars;
      if (_cars.isEmpty) {
        _selectedCarIndex = 0;
      } else if (_selectedCarIndex >= _cars.length) {
        _selectedCarIndex = _cars.length - 1;
      }
    });
    await _storage.saveCars(
      updatedCars,
      accountId: _account.id,
      deletedCarIds: deletedCarIds,
      deletedEntryIds: deletedEntryIds,
    );
    unawaited(_syncCars());
    await _rescheduleNotifications(cars: updatedCars);
  }

  Future<void> _saveProfile(UserProfile updatedProfile) async {
    final wasEnabled = _profile.notificationsEnabled;
    final updatedAccount = _account.copyWith(profile: updatedProfile);
    setState(() {
      _profile = updatedProfile;
      _account = updatedAccount;
    });
    widget.onThemePreferenceChanged?.call(updatedProfile.themePreference);
    await _storage.saveUserProfile(updatedProfile, accountId: _account.id);
    widget.onAccountUpdated(updatedAccount);
    if (!wasEnabled && updatedProfile.notificationsEnabled) {
      await NotificationService.instance.requestPermissions();
    }
    await _rescheduleNotifications(
      notificationsEnabled: updatedProfile.notificationsEnabled,
    );
    _showMessage('تم تحديث إعدادات الحساب');
  }

  Future<void> _saveCustomReminders(List<CustomReminder> updated) async {
    setState(() => _customReminders = updated);
    await _storage.saveCustomReminders(updated, accountId: _account.id);
    await _rescheduleNotifications(customReminders: updated);
  }

  Future<void> _handleLogout() async {
    _retryTimer?.cancel();
    // Unsent changes stay queued on this phone if this does not finish.
    await _carSync
        .sync(_account.id, canMerge: () => false)
        .timeout(const Duration(seconds: 5), onTimeout: CarSyncResult.new);
    await _rescheduleNotifications(
      cars: const [],
      customReminders: const [],
      notificationsEnabled: false,
    );
    await _storage.logout();
    if (!mounted) return;
    widget.onLoggedOut();
  }

  /// The account is gone on the server: nothing queued is sent, and this
  /// phone forgets it too.
  Future<void> _handleAccountDeleted() async {
    _retryTimer?.cancel();
    await _rescheduleNotifications(
      cars: const [],
      customReminders: const [],
      notificationsEnabled: false,
    );
    await _storage.purgeAccountData(_account.id);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('حُذف حسابك وكل بياناته.'),
        behavior: SnackBarBehavior.floating,
      ),
    );
    widget.onLoggedOut();
  }

  Future<void> _addCustomReminder(CustomReminder reminder) async {
    await _saveCustomReminders([reminder, ..._customReminders]);
    _showMessage('تمت إضافة المنبه "${reminder.title}"');
  }

  Future<void> _updateCustomReminder(CustomReminder reminder) async {
    final updated = [
      for (final item in _customReminders)
        item.id == reminder.id ? reminder : item,
    ];
    await _saveCustomReminders(updated);
  }

  Future<void> _deleteCustomReminder(CustomReminder reminder) async {
    final updated = _customReminders
        .where((item) => item.id != reminder.id)
        .toList(growable: false);
    await _saveCustomReminders(updated);
    _showMessage('تم حذف المنبه "${reminder.title}"');
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
  }

  Future<void> _openAddCar() async {
    final created = await Navigator.of(context).push<OilReminderConfig>(
      MaterialPageRoute(
        builder: (_) => CarFormScreen(
          defaultReminderHour: _profile.defaultReminderHour,
          defaultReminderMinute: _profile.defaultReminderMinute,
          fleetMode: _isFleet,
        ),
      ),
    );
    if (created == null) return;

    final updatedCars = [..._cars, created];
    setState(() {
      _selectedCarIndex = updatedCars.length - 1;
    });
    await _saveAndReschedule(updatedCars);
    _showMessage('تمت إضافة "${created.carName}" بنجاح');
  }

  Future<void> _openEditCar(OilReminderConfig car) async {
    final edited = await Navigator.of(context).push<OilReminderConfig>(
      MaterialPageRoute(
        builder: (_) => CarFormScreen(
          initialCar: car,
          onDelete: () => _deleteCar(car),
          fleetMode: _isFleet,
        ),
      ),
    );
    if (edited == null) return;

    final updatedCars = [
      for (final item in _cars) item.id == car.id ? edited : item,
    ];
    await _saveAndReschedule(updatedCars);
    _showMessage('تم تحديث بيانات "${edited.carName}"');
  }

  Future<void> _updateCar(OilReminderConfig updatedCar) async {
    final updatedCars = [
      for (final item in _cars) item.id == updatedCar.id ? updatedCar : item,
    ];
    await _saveAndReschedule(updatedCars);
  }

  Future<void> _deleteCar(OilReminderConfig car) async {
    final updatedCars =
        _cars.where((item) => item.id != car.id).toList(growable: false);
    final hadLinkedReminders =
        _customReminders.any((reminder) => reminder.carId == car.id);
    final updatedReminders = [
      for (final reminder in _customReminders)
        if (reminder.carId != car.id)
          reminder
        else if (!reminder.usesMileage)
          reminder.copyWith(clearCarId: true),
    ];
    await _saveAndReschedule(updatedCars, deletedCarIds: {car.id});
    if (hadLinkedReminders) {
      await _saveCustomReminders(updatedReminders);
    }
    _showMessage('تم حذف "${car.carName}"');
  }

  Future<void> _deleteHistoryEntry(String carId, String entryId) async {
    final updatedCars = [
      for (final car in _cars)
        if (car.id == carId)
          car.copyWith(
            history: car.history
                .where((entry) => entry.id != entryId)
                .toList(growable: false),
          )
        else
          car,
    ];
    await _saveAndReschedule(updatedCars, deletedEntryIds: {entryId});
  }

  Future<void> _openHistory() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => HistoryScreen(
          cars: _cars,
          onDeleteEntry: _deleteHistoryEntry,
        ),
      ),
    );
  }

  Future<void> _openAddCustomReminder(OilReminderConfig car) async {
    final created = await Navigator.of(context).push<CustomReminder>(
      MaterialPageRoute(
        builder: (_) => CustomReminderFormScreen(
          cars: _cars,
          initialCarId: car.id,
          defaultHour: _profile.defaultReminderHour,
          defaultMinute: _profile.defaultReminderMinute,
        ),
      ),
    );
    if (created != null) {
      await _addCustomReminder(created);
    }
  }

  /// Says once that the admin suspended the fleet (again after a reactivation).
  Future<void> _noticeSuspension() async {
    if (!mounted || !_isFleet) return;
    final shown = await FleetProfileStore.suspensionNoticeShown(_account.id);
    if (_fleetProfile.isActive) {
      if (shown)
        await FleetProfileStore.setSuspensionNoticeShown(_account.id, false);
      return;
    }
    if (shown || !mounted) return;
    await FleetProfileStore.setSuspensionNoticeShown(_account.id, true);
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.pause_circle_outline,
            color: AddadColors.statusLate, size: 36),
        title: const Text('أوقفت الإدارة حساب الأسطول'),
        content: const Text(
          'تبقى مركباتك ومصاريفك ظاهرة، وتستطيع تحديث العدادات وتسجيل تغيير الزيت. '
          'لكن لا تُضاف مركبات ولا مصاريف جديدة حتى يُعاد تفعيل الحساب. '
          'تواصل مع إدارة عدّاد لمعرفة السبب.',
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('حسناً'),
          ),
        ],
      ),
    );
  }

  void _openSharedVehicles() => Navigator.of(context).push<void>(
        MaterialPageRoute(builder: (_) => const SharedVehiclesScreen()),
      );

  Future<void> _openVehicle(OilReminderConfig car) async {
    _carsNotifier.value = _cars;
    await Navigator.of(context).push<void>(MaterialPageRoute(
      builder: (_) => FleetVehicleScreen(
        carId: car.id,
        cars: _carsNotifier,
        expenses: _expenses!,
        onCarUpdated: _updateCar,
        onEditCar: _openEditCar,
        canAddExpense: _fleetProfile.isActive,
      ),
    ));
    // A server copy waits while a page is open over the shell.
    unawaited(_syncCars());
  }

  Widget _buildFleet(List<Widget>? footer) {
    final cars = _cars;
    final company = _fleetProfile.displayName;
    final active = _fleetProfile.isActive;
    if (!active) {
      footer = [
        const Row(
          children: [
            Icon(Icons.pause_circle_outline,
                size: 18, color: AddadColors.statusLate),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'حساب الأسطول موقوف من الإدارة: تبقى بياناتك ظاهرة وتحدّث عداداتها، '
                'لكن لا تُضاف مركبات ولا مصاريف جديدة. تواصل مع إدارة عدّاد.',
                style: TextStyle(fontSize: 13, color: AddadColors.statusLate),
              ),
            ),
          ],
        ),
        ...?footer,
      ];
    }
    final pages = [
      FleetVehiclesScreen(
        cars: cars,
        companyName: company,
        onOpenVehicle: _openVehicle,
        onAddVehicle: active ? _openAddCar : null,
      ),
      FleetExpensesScreen(
        cars: cars,
        expenses: _expenses!,
        canAdd: active,
        companyName: company,
      ),
      FleetSummaryScreen(
        cars: cars,
        expenses: _expenses!,
        companyName: company,
        onOpenVehicle: _openVehicle,
        onShowAllVehicles: () => setState(() => _tabIndex = 0),
        pricing: _fleetPricing,
      ),
      SettingsScreen(
        profile: _profile,
        username: _account.username,
        onProfileChanged: _saveProfile,
        onLogout: _handleLogout,
        onAccountDeleted: _handleAccountDeleted,
        onOpenSharedVehicles: _openSharedVehicles,
      ),
    ];
    const destinations = [
      (Icons.local_shipping_outlined, Icons.local_shipping, 'المركبات'),
      (Icons.receipt_long_outlined, Icons.receipt_long, 'المصاريف'),
      (Icons.insights_outlined, Icons.insights, 'الملخص'),
      (Icons.settings_outlined, Icons.settings, 'الإعدادات'),
    ];
    final index = _tabIndex.clamp(0, pages.length - 1);
    final body = IndexedStack(index: index, children: pages);
    if (MediaQuery.sizeOf(context).width >= 900) {
      // On a computer: the side menu of the web design.
      return Scaffold(
        persistentFooterButtons: footer,
        body: Row(
          children: [
            _FleetSideMenu(
              company: company,
              selected: index,
              destinations: [for (final d in destinations) (d.$1, d.$3)],
              onSelected: (i) => setState(() => _tabIndex = i),
            ),
            Expanded(
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1100),
                  child: body,
                ),
              ),
            ),
          ],
        ),
      );
    }
    return Scaffold(
      persistentFooterButtons: footer,
      body: body,
      bottomNavigationBar: NavigationBar(
        selectedIndex: index,
        onDestinationSelected: (i) => setState(() => _tabIndex = i),
        destinations: [
          for (final d in destinations)
            NavigationDestination(
              icon: Icon(d.$1),
              selectedIcon: Icon(d.$2),
              label: d.$3,
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    if (!identical(_carsNotifier.value, _cars)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _carsNotifier.value = _cars;
      });
    }
    final List<Widget>? footer = _refusedCarNames.isNotEmpty
        ? [
            Row(
              children: [
                const Icon(
                  Icons.error_outline,
                  size: 18,
                  color: AddadColors.statusLate,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'لم يقبل الخادم بيانات «${_refusedCarNames.join('، ')}»، فلم تُحفظ إلا على هذا الهاتف. '
                    'افتح السيارة من «تعديل» وصحّح قراءات العداد ثم احفظ.',
                    style: const TextStyle(
                      fontSize: 13,
                      color: AddadColors.statusLate,
                    ),
                  ),
                ),
              ],
            ),
          ]
        : _hasUnsentChanges
            ? const [
                Row(
                  children: [
                    Icon(Icons.cloud_upload_outlined, size: 18),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'تغييراتك محفوظة على الهاتف، وسنرفعها تلقائياً عند توفر الاتصال',
                        style: TextStyle(fontSize: 13),
                      ),
                    ),
                  ],
                ),
              ]
            : null;
    if (_isFleet) return _buildFleet(footer);

    return Scaffold(
      persistentFooterButtons: footer,
      body: IndexedStack(
        index: _tabIndex,
        children: [
          DashboardScreen(
            cars: _cars,
            username: _account.username,
            selectedIndex: _selectedCarIndex,
            onSelectedIndexChanged: (index) {
              setState(() => _selectedCarIndex = index);
            },
            onCarUpdated: _updateCar,
            onEditCar: _openEditCar,
            onAddCar: _openAddCar,
            customReminders: _customReminders,
            notificationsEnabled: _profile.notificationsEnabled,
            onUpdateReminder: _updateCustomReminder,
            onDeleteReminder: _deleteCustomReminder,
            greetingName:
                _profile.displayName == const UserProfile().displayName
                    ? null
                    : _profile.displayName,
            onOpenMyWorkshop: FeatureFlags.enableShopsTab
                ? null
                : () => setState(() => _tabIndex = 2),
            workshopViewFor: _workshopViewFor,
          ),
          MyCarsScreen(
            onCarUpdated: _updateCar,
            cars: _cars,
            username: _account.username,
            onAddCar: _openAddCar,
            onEditCar: _openEditCar,
            onOpenHistory: _openHistory,
            onAddCustomReminder: _openAddCustomReminder,
            onSelectCar: (index) {
              setState(() {
                _selectedCarIndex = index;
                _tabIndex = 0;
              });
            },
          ),
          if (FeatureFlags.enableShopsTab)
            ShopsScreen(
              currentAccount: _account,
            )
          else
            MyWorkshopScreen(
              onCarUpdated: _updateCar,
              cars: _cars,
              account: _account,
              selectedIndex: _selectedCarIndex,
              onSelectedIndexChanged: (index) {
                setState(() => _selectedCarIndex = index);
              },
              onOpenHistory: _openHistory,
              viewFor: _workshopViewFor,
              onRespondToChange: _respondToChange,
              reviewRemote: _linksOnServer ? _workshopRemote : null,
            ),
          SettingsScreen(
            profile: _profile,
            username: _account.username,
            onProfileChanged: _saveProfile,
            onLogout: _handleLogout,
            onAccountDeleted: _handleAccountDeleted,
            onOpenSharedVehicles: _openSharedVehicles,
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tabIndex,
        onDestinationSelected: (index) {
          setState(() => _tabIndex = index);
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home),
            label: 'الرئيسية',
          ),
          NavigationDestination(
            icon: Icon(Icons.directions_car_outlined),
            selectedIcon: Icon(Icons.directions_car),
            label: 'سياراتي',
          ),
          if (FeatureFlags.enableShopsTab)
            NavigationDestination(
              icon: Icon(Icons.storefront_outlined),
              selectedIcon: Icon(Icons.storefront),
              label: 'المحلات',
            )
          else
            NavigationDestination(
              icon: Icon(Icons.handshake_outlined),
              selectedIcon: Icon(Icons.handshake),
              label: 'ورشتي',
            ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings),
            label: 'الإعدادات',
          ),
        ],
      ),
    );
  }
}

class _FleetSideMenu extends StatelessWidget {
  const _FleetSideMenu({
    required this.company,
    required this.selected,
    required this.destinations,
    required this.onSelected,
  });

  final String company;
  final int selected;
  final List<(IconData, String)> destinations;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 240,
      color: AddadColors.petrol,
      padding: const EdgeInsets.fromLTRB(16, 28, 16, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('عدّاد',
              style: TextStyle(
                  color: AddadColors.surface,
                  fontSize: 22,
                  fontWeight: FontWeight.w700)),
          const Text('للأساطيل',
              style: TextStyle(color: Color(0xFF9FB8B6), fontSize: 12)),
          const SizedBox(height: 6),
          Text(company,
              maxLines: 2,
              style: const TextStyle(color: Color(0xFFC9D8D6), fontSize: 13)),
          const SizedBox(height: 28),
          for (var i = 0; i < destinations.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Material(
                color: i == selected ? AddadColors.gold : Colors.transparent,
                borderRadius: BorderRadius.circular(10),
                child: InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => onSelected(i),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 12),
                    child: Row(
                      children: [
                        Icon(destinations[i].$1,
                            size: 20,
                            color: i == selected
                                ? AddadColors.petrol
                                : AddadColors.surface),
                        const SizedBox(width: 10),
                        Text(
                          destinations[i].$2,
                          style: TextStyle(
                            color: i == selected
                                ? AddadColors.petrol
                                : AddadColors.surface,
                            fontWeight: i == selected
                                ? FontWeight.w600
                                : FontWeight.w400,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
