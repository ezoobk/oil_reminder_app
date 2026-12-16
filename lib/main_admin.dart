import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'features/admin/models/admin_models.dart';
import 'features/admin/repositories/admin_repository.dart';
import 'features/admin/repositories/local_admin_repository.dart';
import 'features/admin/screens/admin_auth_screen.dart';
import 'features/admin/screens/admin_shell.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(SuperAdminWebApp(repository: LocalAdminRepository()));
}

class SuperAdminWebApp extends StatefulWidget {
  const SuperAdminWebApp({
    super.key,
    required this.repository,
  });

  final AdminRepository repository;

  @override
  State<SuperAdminWebApp> createState() => _SuperAdminWebAppState();
}

class _SuperAdminWebAppState extends State<SuperAdminWebApp> {
  AdminAccount? _activeAdmin;
  bool _checking = true;

  @override
  void initState() {
    super.initState();
    _restore();
  }

  Future<void> _restore() async {
    try {
      final restored = await widget.repository.restoreSession();
      if (!mounted) return;
      setState(() {
        _activeAdmin = restored;
        _checking = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _checking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'لوحة المسؤول الأعلى - منبه تغيير الزيت',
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
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF0F766E),
          brightness: Brightness.light,
        ),
      ),
      home: _checking
          ? const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            )
          : _activeAdmin == null
              ? AdminAuthScreen(
                  repository: widget.repository,
                  onAuthenticated: (account) {
                    setState(() => _activeAdmin = account);
                  },
                )
              : AdminShell(
                  key: ValueKey(_activeAdmin!.id),
                  repository: widget.repository,
                  account: _activeAdmin!,
                  onLoggedOut: () {
                    setState(() => _activeAdmin = null);
                  },
                ),
    );
  }
}
