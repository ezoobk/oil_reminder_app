import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import '../../../widgets/missing_phone_prompt.dart';
import '../../../services/remote_auth_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../models/user_settings.dart';
import '../../../services/reminder_calculator.dart';
import '../../../services/storage_service.dart';
import '../models/workshop_models.dart';
import '../services/workshop_outbox.dart';
import '../services/workshop_remote.dart';
import '../services/workshop_storage_service.dart';
import 'loyalty_rules_screen.dart';
import 'pending_link_screen.dart';
import 'qr_scan_service_screen.dart';
import 'workshop_customers_screen.dart';
import 'workshop_dashboard_screen.dart';
import 'workshop_profile_screen.dart';

class WorkshopShell extends StatefulWidget {
  const WorkshopShell({
    super.key,
    required this.account,
    required this.onAccountUpdated,
    required this.onLoggedOut,
    this.onThemePreferenceChanged,
    this.remote = const SupabaseWorkshopRemote(),
  });

  final UserAccount account;
  final ValueChanged<UserAccount> onAccountUpdated;
  final VoidCallback onLoggedOut;
  final ValueChanged<AppThemePreference>? onThemePreferenceChanged;

  /// Server side; records, customers and rules come from here when enabled.
  final WorkshopRemote remote;

  @override
  State<WorkshopShell> createState() => _WorkshopShellState();
}

class _WorkshopShellState extends State<WorkshopShell>
    with WidgetsBindingObserver {
  final WorkshopOutbox _outbox = const WorkshopOutbox();
  Timer? _retryTimer;
  int _queuedCount = 0;

  final StorageService _accountStorage = StorageService();
  late final WorkshopStorageService _workshopStorage =
      WorkshopStorageService(storage: _accountStorage);

  late UserAccount _account;
  WorkshopProfile? _workshop;
  List<LoyaltyRule> _rules = [];
  List<WorkshopServiceRecord> _records = [];
  List<UserAccount> _staffAccounts = [];
  ShopSubscription? _subscription;
  Map<String, CustomerContact> _contacts = const {};
  CustomersTab _customersTab = CustomersTab.due;
  bool _loading = true;
  int _tabIndex = 0;

  String get _workshopId =>
      widget.account.workshopId ?? UserAccount.demoWorkshopId;

  @override
  void initState() {
    super.initState();
    _account = widget.account;
    WidgetsBinding.instance.addObserver(this);
    _loadWorkshopData();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _retryTimer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_loading) _flushOutbox();
  }

  /// Sends changes recorded offline. Retries every minute while any wait.
  Future<void> _flushOutbox() async {
    if (!_onServer) return;
    _retryTimer?.cancel();
    final result = await _outbox.flush(_workshopId, widget.remote);
    if (!mounted) return;
    setState(() => _queuedCount = result.remaining);
    if (result.remaining > 0) {
      _retryTimer = Timer(const Duration(seconds: 60), _flushOutbox);
    }
    for (final (change, error) in result.refused) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(
            'لم تُقبل تغييرة ${change.carSummary}: ${error.arabicMessage}'),
        behavior: SnackBarBehavior.floating,
      ));
    }
    if (result.sent > 0 || result.refused.isNotEmpty) {
      final data = await _fetchFromServer(localRules: _rules);
      if (data != null && mounted) {
        setState(() {
          _records = data.records;
          _contacts = {..._contacts, ...data.contacts};
        });
      }
      if (mounted && result.sent > 0) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(result.sent == 1
              ? 'أُرسلت تغييرة كانت بانتظار الاتصال.'
              : 'أُرسلت ${result.sent} تغييرات كانت بانتظار الاتصال.'),
          behavior: SnackBarBehavior.floating,
        ));
      }
    }
  }

  bool get _onServer => widget.remote.isEnabledFor(_workshopId);

  Future<void> _loadWorkshopData() async {
    var workshop = await _workshopStorage.loadWorkshopProfile(_workshopId);
    var rules = await _workshopStorage.loadLoyaltyRules(_workshopId);
    var records = await _workshopStorage.loadServiceRecords(_workshopId);
    final staff = await _workshopStorage.loadStaffAccounts(_workshopId);
    var contacts = await _loadCustomerContacts();
    // The server part may fail or hang on a bad network: the dashboard still
    // opens with what is on the device.
    if (_onServer) {
      try {
        final fromServer = await _readServer(
          workshop: workshop,
          rules: rules,
          records: records,
          contacts: contacts,
        ).timeout(const Duration(seconds: 15));
        workshop = fromServer.$1;
        rules = fromServer.$2;
        records = fromServer.$3;
        contacts = fromServer.$4;
      } catch (e) {
        debugPrint('WorkshopShell: server not read: $e');
      }
    }
    if (!mounted) return;
    setState(() {
      _contacts = contacts;
      _workshop = workshop;
      _rules = rules;
      _records = records;
      _staffAccounts = staff;
      _loading = false;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _askPhoneIfMissing());
  }

  Future<
      (
        WorkshopProfile,
        List<LoyaltyRule>,
        List<WorkshopServiceRecord>,
        Map<String, CustomerContact>,
      )> _readServer({
    required WorkshopProfile workshop,
    required List<LoyaltyRule> rules,
    required List<WorkshopServiceRecord> records,
    required Map<String, CustomerContact> contacts,
  }) async {
    // Changes recorded offline go first, so the records include them.
    await _outbox.flush(_workshopId, widget.remote);
    // A profile edit that did not reach the server goes before the read,
    // so the server's copy does not overwrite it.
    if (await _profilePending()) {
      if (await _pushProfile(workshop)) await _setProfilePending(false);
    }
    _queuedCount = (await _outbox.read(_workshopId)).length;
    try {
      _subscription = await widget.remote.fetchSubscription(_workshopId);
    } catch (e) {
      debugPrint('WorkshopShell: subscription not read: $e');
    }
    final data = await _fetchFromServer(localRules: rules);
    if (data != null) {
      records = data.records;
      rules = data.rules;
      contacts = {...contacts, ...data.contacts};
      final settings = data.settings;
      if (settings != null || data.workshopRow != null) {
        if (settings != null) {
          workshop = _withCardSettings(workshop, settings);
        }
        workshop =
            WorkshopRemoteData.applyProfileRow(workshop, data.workshopRow);
        await _workshopStorage.saveWorkshopProfile(workshop);
      }
    }
    return (workshop, rules, records, contacts);
  }

  /// Accounts from before the phone was required (0016) add it now.
  Future<void> _askPhoneIfMissing() async {
    final profile = _account.profile;
    if (!mounted ||
        !_onServer ||
        !RemoteAuthService.instance.hasSession ||
        profile.phoneNumber.trim().isNotEmpty) {
      return;
    }
    final phone = await askForMissingPhone(
      context,
      displayName: profile.displayName,
      city: profile.city,
    );
    if (phone == null || !mounted) return;
    final updated =
        _account.copyWith(profile: profile.copyWith(phoneNumber: phone));
    setState(() => _account = updated);
    await _accountStorage.updateAccount(updated);
    widget.onAccountUpdated(updated);
  }

  /// Reads records, customers and rules from the server and keeps a copy on
  /// the device for offline viewing. Rules made before the server existed are
  /// uploaded once. Returns null when the server cannot be reached.
  Future<WorkshopRemoteData?> _fetchFromServer({
    required List<LoyaltyRule> localRules,
  }) async {
    try {
      var data = await widget.remote.fetch(_workshopId);
      if (data.rules.isEmpty && localRules.isNotEmpty) {
        final uploaded = await widget.remote.saveRules(_workshopId, localRules);
        data = WorkshopRemoteData(
          records: data.records,
          contacts: data.contacts,
          rules: uploaded,
          settings: data.settings,
          workshopRow: data.workshopRow,
        );
      }
      await _workshopStorage.saveServiceRecords(_workshopId, data.records);
      await _workshopStorage.saveLoyaltyRules(_workshopId, data.rules);
      return data;
    } catch (e) {
      debugPrint(
          'WorkshopShell: server unreachable, showing the copy on this device: $e');
      return null;
    }
  }

  /// Names and phones of customers who have an account on this device.
  /// Until workshop links move to the server, this is the only source.
  Future<Map<String, CustomerContact>> _loadCustomerContacts() async {
    final accounts = await _accountStorage.loadAccounts();
    return {
      for (final a in accounts)
        if (a.role == AccountRole.customer)
          a.username.toLowerCase(): (
            name: a.profile.displayName,
            phone: a.profile.phoneNumber,
          ),
    };
  }

  Future<void> _refreshStaff() async {
    final staff = await _workshopStorage.loadStaffAccounts(_workshopId);
    if (!mounted) return;
    setState(() => _staffAccounts = staff);
  }

  Future<void> _openQrServiceScreen({CarQrData? initialQrData}) async {
    final workshop = _workshop;
    if (workshop == null) return;
    final result = await Navigator.of(context).push<RecordServiceResult>(
      MaterialPageRoute(
        builder: (_) => QrScanServiceScreen(
          workshop: workshop,
          staffAccount: _account,
          rules: _rules,
          existingRecords: _records,
          storage: _workshopStorage,
          initialQrData: initialQrData,
          remote: widget.remote,
          outbox: _outbox,
        ),
      ),
    );
    if (result == null || !mounted) return;
    if (result.queued) {
      setState(() => _queuedCount++);
      _retryTimer?.cancel();
      _retryTimer = Timer(const Duration(seconds: 60), _flushOutbox);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text(
          'لا اتصال الآن. حُفظت التغييرة على هذا الجهاز، وستُرسل تلقائياً عند '
          'عودة الاتصال، ثم تُحتسب الزيارة والمكافأة.',
        ),
        behavior: SnackBarBehavior.floating,
        duration: Duration(seconds: 6),
      ));
      return;
    }
    var updatedRecords = await _workshopStorage.loadServiceRecords(
      _workshopId,
    );
    if (_onServer) {
      final data = await _fetchFromServer(localRules: _rules);
      if (data != null) {
        updatedRecords = data.records;
        _contacts = {..._contacts, ...data.contacts};
      }
    }
    if (!mounted) return;
    setState(() => _records = updatedRecords);
    if (result.pendingApproval) {
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => PendingLinkScreen(record: result.record),
        ),
      );
      return;
    }

    final rewardText = result.record.hasAppliedReward
        ? ' • تم صرف المكافأة: ${result.record.appliedRewardLabel}'
        : '';
    final syncText = result.syncedToLocalCustomerCar
        ? ' (تم تحديث سجل ومنبه الزبون تلقائياً)'
        : '';
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'تم اعتماد الزيارة #${result.record.visitNumber}$rewardText$syncText',
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  String get _profilePendingKey => 'oil_workshop_profile_pending_$_workshopId';

  Future<bool> _profilePending() async =>
      (await SharedPreferences.getInstance()).getBool(_profilePendingKey) ??
      false;

  Future<void> _setProfilePending(bool pending) async {
    final prefs = await SharedPreferences.getInstance();
    if (pending) {
      await prefs.setBool(_profilePendingKey, true);
    } else {
      await prefs.remove(_profilePendingKey);
    }
  }

  /// Sends the profile (and a new logo) to the server; false when it failed.
  /// [previous] is the profile before this edit; null re-sends the logo if
  /// it never reached Storage.
  Future<bool> _pushProfile(
    WorkshopProfile profile, {
    WorkshopProfile? previous,
  }) async {
    try {
      var toSave = profile;
      final logoChanged = profile.logoBase64.isNotEmpty &&
          (profile.logoUrl.isEmpty ||
              previous == null ||
              previous.logoBase64 != profile.logoBase64);
      if (logoChanged) {
        final url = await widget.remote.uploadLogo(
          _workshopId,
          base64Decode(profile.logoBase64),
        );
        toSave = profile.copyWith(logoUrl: url);
        if (mounted) setState(() => _workshop = toSave);
        await _workshopStorage.saveWorkshopProfile(toSave);
      }
      await widget.remote.saveProfile(toSave);
      return true;
    } catch (e) {
      debugPrint('WorkshopShell: profile not saved on the server: $e');
      return false;
    }
  }

  Future<void> _updateWorkshopProfile(WorkshopProfile updated) async {
    final previous = _workshop;
    // A removed logo is removed for customers too.
    if (updated.logoBase64.isEmpty) updated = updated.copyWith(logoUrl: '');
    setState(() => _workshop = updated);
    await _workshopStorage.saveWorkshopProfile(updated);
    var reachedServer = true;
    if (_onServer) {
      reachedServer = await _pushProfile(updated, previous: previous);
      await _setProfilePending(!reachedServer);
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(reachedServer
            ? 'تم حفظ بيانات الورشة'
            : 'حُفظت بيانات الورشة على هذا الجهاز. ستُرسل لزبائنك عند عودة الاتصال.'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _updateRules(List<LoyaltyRule> nextRules) async {
    setState(() => _rules = nextRules);
    var saved = nextRules;
    if (_onServer) {
      try {
        saved = await widget.remote.saveRules(_workshopId, nextRules);
        if (mounted) setState(() => _rules = saved);
      } catch (e) {
        debugPrint('WorkshopShell: rules not saved on the server: $e');
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'حُفظت القواعد على هذا الجهاز فقط. تأكد من الاتصال واحفظها مجدداً.',
              ),
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      }
    }
    await _workshopStorage.saveLoyaltyRules(_workshopId, saved);
  }

  static WorkshopProfile _withCardSettings(
    WorkshopProfile w,
    LoyaltyCardSettings s,
  ) =>
      w.copyWith(
        loyaltyTrackingScope: s.scope,
        loyaltyAnyService: s.anyService,
        loyaltyExpiryMonths: s.expiryMonths,
        clearLoyaltyExpiry: s.expiryMonths == null,
      );

  /// Saves the card's rules on the device and, when online, on the server.
  Future<void> _updateCardSettings(LoyaltyCardSettings settings) async {
    final workshop = _workshop;
    if (workshop == null) return;
    final updated = _withCardSettings(workshop, settings);
    setState(() => _workshop = updated);
    await _workshopStorage.saveWorkshopProfile(updated);
    if (!_onServer) return;
    try {
      await widget.remote.saveCardSettings(settings);
    } catch (e) {
      debugPrint('WorkshopShell: card settings not saved on the server: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'حُفظت قواعد البطاقة على هذا الجهاز فقط. تأكد من الاتصال واحفظها مجدداً.',
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  Future<void> _updateThemePreference(AppThemePreference pref) async {
    final updatedAccount = _account.copyWith(
      profile: _account.profile.copyWith(themePreference: pref),
    );
    setState(() => _account = updatedAccount);
    widget.onThemePreferenceChanged?.call(pref);
    await _accountStorage.updateAccount(updatedAccount);
    widget.onAccountUpdated(updatedAccount);
  }

  /// The workshop account is gone on the server; this phone forgets it too.
  Future<void> _handleAccountDeleted() async {
    await _accountStorage.purgeAccountData(
      _account.id,
      workshopId: _workshopId,
    );
    if (!mounted) return;
    widget.onLoggedOut();
  }

  Future<void> _handleLogout() async {
    await _accountStorage.logout();
    if (!mounted) return;
    widget.onLoggedOut();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading || _workshop == null) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      persistentFooterButtons: _queuedCount > 0
          ? [
              Row(
                children: [
                  const Icon(Icons.cloud_upload_outlined, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _queuedCount == 1
                          ? 'تغييرة واحدة محفوظة على الجهاز بانتظار الاتصال'
                          : '$_queuedCount تغييرات محفوظة على الجهاز بانتظار الاتصال',
                      style: const TextStyle(fontSize: 13),
                    ),
                  ),
                  TextButton(
                    onPressed: _flushOutbox,
                    child: const Text('إرسال الآن'),
                  ),
                ],
              ),
            ]
          : null,
      body: IndexedStack(
        index: _tabIndex,
        children: [
          WorkshopDashboardScreen(
            workshop: _workshop!,
            staffAccount: _account,
            rules: _rules,
            records: _records,
            onOpenQrScanner: () => _openQrServiceScreen(),
            onOpenCustomers: () => setState(() {
              _customersTab = CustomersTab.all;
              _tabIndex = 1;
            }),
            onOpenDueCustomers: () => setState(() {
              _customersTab = CustomersTab.due;
              _tabIndex = 1;
            }),
            onOpenLoyalty: () => setState(() => _tabIndex = 2),
            onOpenProfile: () => setState(() => _tabIndex = 3),
          ),
          WorkshopCustomersScreen(
            workshop: _workshop!,
            rules: _rules,
            records: _records,
            contacts: _contacts,
            tab: _customersTab,
            onTabChanged: (tab) => _customersTab = tab,
            onQuickServiceForCustomer: (qrData) =>
                _openQrServiceScreen(initialQrData: qrData),
          ),
          LoyaltyRulesScreen(
            workshop: _workshop!,
            isOwner: _account.isWorkshopOwner,
            rules: _rules,
            records: _records,
            onRulesChanged: _updateRules,
            onCardSettingsChanged: _updateCardSettings,
          ),
          WorkshopProfileScreen(
            workshop: _workshop!,
            currentAccount: _account,
            staffAccounts: _staffAccounts,
            storage: _workshopStorage,
            themePreference: _account.profile.themePreference,
            onWorkshopUpdated: _updateWorkshopProfile,
            onStaffChanged: _refreshStaff,
            onThemePreferenceChanged: _updateThemePreference,
            onLogout: _handleLogout,
            rules: _rules,
            onServer: _onServer,
            subscription: _subscription,
            onAccountDeleted: _handleAccountDeleted,
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tabIndex,
        onDestinationSelected: (index) => setState(() => _tabIndex = index),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home),
            label: 'الرئيسية',
          ),
          NavigationDestination(
            icon: Icon(Icons.people_outline),
            selectedIcon: Icon(Icons.people),
            label: 'الزبائن',
          ),
          NavigationDestination(
            icon: Icon(Icons.card_giftcard_outlined),
            selectedIcon: Icon(Icons.card_giftcard),
            label: 'الولاء',
          ),
          NavigationDestination(
            icon: Icon(Icons.store_outlined),
            selectedIcon: Icon(Icons.store),
            label: 'الورشة',
          ),
        ],
      ),
    );
  }
}
