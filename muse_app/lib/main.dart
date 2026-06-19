import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import 'models/user_model.dart';
import 'screens/login_screen.dart';
import 'screens/scanner/scanner_home_screen.dart';
import 'screens/evaluator/evaluator_home_screen.dart';
import 'screens/manager/manager_dashboard_screen.dart';
import 'services/auth_service.dart';
import 'theme/app_theme.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
    ),
  );
  runApp(const MuseApp());
}

class MuseApp extends StatelessWidget {
  const MuseApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => AuthService()..tryAutoLogin(),
      child: MaterialApp(
        title: 'MUSE',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        home: const _AuthGate(),
      ),
    );
  }
}

class _AuthGate extends StatelessWidget {
  const _AuthGate();

  @override
  Widget build(BuildContext context) {
    return Consumer<AuthService>(
      builder: (_, auth, __) {
        if (!auth.isLoggedIn) {
          return const LoginScreen();
        }
        switch (auth.user!.role) {
          case UserRole.scanner:
            return const ScannerHomeScreen();
          case UserRole.evaluator:
            return const EvaluatorHomeScreen();
          case UserRole.manager:
            return const ManagerDashboardScreen();
        }
      },
    );
  }
}
