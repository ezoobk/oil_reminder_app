import 'package:flutter/material.dart';
import '../config/feature_flags.dart';
import '../models/oil_reminder_config.dart';
import '../models/user_settings.dart';
import '../services/notification_service.dart';
import '../services/storage_service.dart';
import 'car_form_screen.dart';
import 'custom_reminder_form_screen.dart';
import 'dashboard_screen.dart';
import 'history_screen.dart';
import 'my_cars_screen.dart';
import 'my_workshop_screen.dart';
import 'settings_screen.dart';
import 'shops_screen.dart';

class MainShell extends StatefulWidget {
  const MainShell({
    super.key,
    required this.account,
    required this.onAccountUpdated,
    required this.onLoggedOut,
    this.onThemePreferenceChanged,
  });

  final UserAccount account;
  final ValueChanged<UserAccount> onAccountUpdated;
  final VoidCallback onLoggedOut;
  final ValueChanged<AppThemePreference>? onThemePreferenceChanged;

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  final StorageService _storage = StorageService();

  late UserAccount _account;
  List<OilReminderConfig> _cars = [];
  late UserProfile _profile;
  List<CustomReminder> _customReminders = [];
  bool _loading = true;
  int _tabIndex = 0;
  int _selectedCarIndex = 0;

  @override
  void initState() {
    super.initState();
    _account = widget.account;
    _profile = widget.account.profile;
    _initApp();
  }

  Future<void> _initApp() async {
    try {
      final cars = await _storage.loadCars(accountId: _account.id);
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
      if (profile.notificationsEnabled) {
        await NotificationService.instance.requestPermissions();
      }
      await _rescheduleNotifications(
        cars: cars,
        customReminders: customReminders,
        notificationsEnabled: profile.notificationsEnabled,
      );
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

  Future<void> _saveAndReschedule(List<OilReminderConfig> updatedCars) async {
    setState(() {
      _cars = updatedCars;
      if (_cars.isEmpty) {
        _selectedCarIndex = 0;
      } else if (_selectedCarIndex >= _cars.length) {
        _selectedCarIndex = _cars.length - 1;
      }
    });
    await _storage.saveCars(updatedCars, accountId: _account.id);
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
    await _rescheduleNotifications(
      cars: const [],
      customReminders: const [],
      notificationsEnabled: false,
    );
    await _storage.logout();
    if (!mounted) return;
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
      MaterialPageRoute(builder: (_) => CarFormScreen(initialCar: car)),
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
    await _saveAndReschedule(updatedCars);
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
    await _saveAndReschedule(updatedCars);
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

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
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
          ),
          MyCarsScreen(
            cars: _cars,
            username: _account.username,
            onAddCar: _openAddCar,
            onEditCar: _openEditCar,
            onDeleteCar: _deleteCar,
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
              cars: _cars,
              account: _account,
              selectedIndex: _selectedCarIndex,
              onSelectedIndexChanged: (index) {
                setState(() => _selectedCarIndex = index);
              },
              onOpenHistory: _openHistory,
            ),
          SettingsScreen(
            profile: _profile,
            username: _account.username,
            onProfileChanged: _saveProfile,
            onLogout: _handleLogout,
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
