import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'config/crash_reporting.dart';
import 'config/supabase_config.dart';
import 'features/workshop/screens/workshop_shell.dart';
import 'models/user_settings.dart';
import 'screens/auth_screen.dart';
import 'screens/main_shell.dart';
import 'services/notification_service.dart';
import 'services/push_service.dart';
import 'services/remote_auth_service.dart';
import 'services/storage_service.dart';
import 'theme/addad_theme.dart';

Future<void> main() async {
  await CrashReporting.run(() async {
    WidgetsFlutterBinding.ensureInitialized();
    // Nothing here may keep the app from opening.
    await _initSupabase().timeout(
      const Duration(seconds: 12),
      onTimeout: () => debugPrint('Supabase: init timed out'),
    );
    await NotificationService.instance.initialize().timeout(
          const Duration(seconds: 5),
          onTimeout: () => debugPrint('Notifications: init timed out'),
        );
    runApp(CrashReporting.wrap(const OilReminderApp()));
  });
}

/// Connects to Supabase when SUPABASE_URL and SUPABASE_ANON_KEY are passed
/// with --dart-define. Without them the app runs in local mode (dev only).
Future<void> _initSupabase() async {
  if (!SupabaseConfig.isConfigured) {
    debugPrint('Supabase غير مُعدّ: التطبيق يعمل محلياً فقط.');
    return;
  }
  try {
    await Supabase.initialize(
      url: SupabaseConfig.url,
      anonKey: SupabaseConfig.anonKey,
    );
    SupabaseConfig.markInitialized();
  } catch (e) {
    debugPrint('تعذّر تهيئة Supabase: $e');
  }
}

class OilReminderApp extends StatefulWidget {
  const OilReminderApp({super.key});

  @override
  State<OilReminderApp> createState() => _OilReminderAppState();
}

class _OilReminderAppState extends State<OilReminderApp> {
  final StorageService _storage = StorageService();
  UserAccount? _activeAccount;
  bool _checkingAuth = true;
  AppThemePreference _themePreference = AppThemePreference.system;

  @override
  void initState() {
    super.initState();
    _restoreSession();
  }

  Future<void> _restoreSession() async {
    try {
      var account = await _storage.loadActiveAccount();
      // A remote account without a valid server session must log in again.
      if (account != null &&
          RemoteAuthService.instance.isEnabled &&
          !RemoteAuthService.instance.hasSession) {
        await _storage.setActiveAccountId(null);
        account = null;
      }
      if (!mounted) return;
      setState(() {
        _activeAccount = account;
        _themePreference =
            account?.profile.themePreference ?? AppThemePreference.system;
        _checkingAuth = false;
      });
      if (account != null) {
        unawaited(PushService.instance.registerCurrentUser());
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _checkingAuth = false);
    }
  }

  void _handleAuthenticated(UserAccount account) {
    unawaited(PushService.instance.registerCurrentUser());
    setState(() {
      _activeAccount = account;
      _themePreference = account.profile.themePreference;
      _checkingAuth = false;
    });
  }

  void _handleLoggedOut() {
    unawaited(PushService.instance.unregister());
    setState(() {
      _activeAccount = null;
      _themePreference = AppThemePreference.system;
    });
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'عدّاد',
      debugShowCheckedModeBanner: false,
      locale: const Locale('ar'),
      supportedLocales: const [
        Locale('ar'),
        Locale('en'),
      ],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      themeMode: _themePreference.themeMode,
      theme: AddadTheme.light(),
      darkTheme: AddadTheme.dark(),
      // On a computer the phone layout is kept in a centred column instead of
      // stretching across the screen; layouts that read the width see 600.
      // A fleet manager on a computer gets the full-width dashboard.
      builder: (context, child) => _activeAccount?.isFleet ?? false
          ? child!
          : _PhoneWidth(child: child!),
      home: _checkingAuth
          ? const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            )
          : _activeAccount == null
              ? AuthScreen(
                  storage: _storage,
                  onAuthenticated: _handleAuthenticated,
                )
              : _activeAccount!.isWorkshop
                  ? WorkshopShell(
                      key: ValueKey(_activeAccount!.id),
                      account: _activeAccount!,
                      onAccountUpdated: (updated) {
                        setState(() {
                          _activeAccount = updated;
                          _themePreference = updated.profile.themePreference;
                        });
                      },
                      onLoggedOut: _handleLoggedOut,
                      onThemePreferenceChanged: (pref) {
                        if (_themePreference != pref) {
                          setState(() => _themePreference = pref);
                        }
                      },
                    )
                  : MainShell(
                      key: ValueKey(_activeAccount!.id),
                      account: _activeAccount!,
                      onAccountUpdated: (updated) {
                        setState(() {
                          _activeAccount = updated;
                          _themePreference = updated.profile.themePreference;
                        });
                      },
                      onLoggedOut: _handleLoggedOut,
                      onThemePreferenceChanged: (pref) {
                        if (_themePreference != pref) {
                          setState(() => _themePreference = pref);
                        }
                      },
                    ),
    );
  }
}

class _PhoneWidth extends StatelessWidget {
  const _PhoneWidth({required this.child});

  static const double maxWidth = 600;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    if (mq.size.width <= maxWidth + 120) return child;
    return ColoredBox(
      color: AddadColors.petrol.withValues(alpha: 0.06),
      child: Center(
        child: SizedBox(
          width: maxWidth,
          child: MediaQuery(
            data: mq.copyWith(size: Size(maxWidth, mq.size.height)),
            child: ClipRect(child: child),
          ),
        ),
      ),
    );
  }
}
