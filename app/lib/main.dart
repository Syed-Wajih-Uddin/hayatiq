import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'core/config.dart';
import 'core/theme.dart';
import 'screens/admin/admin_shell.dart';
import 'screens/auth/login_screen.dart';
import 'screens/bloodbank/bloodbank_shell.dart';
import 'screens/doctor/doctor_shell.dart';
import 'screens/other/role_home.dart';
import 'screens/patient/patient_shell.dart';
import 'services/session_services.dart';
import 'state/auth_state.dart';
import 'widgets/ui.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final auth = AuthState();
  SessionServices.I.attach(auth);
  auth.bootstrap();
  runApp(
    ChangeNotifierProvider.value(
      value: auth,
      child: const HayatIQApp(),
    ),
  );
}

class HayatIQApp extends StatelessWidget {
  const HayatIQApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: AppConfig.appName,
      navigatorKey: navigatorKey,
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      home: const AuthGate(),
    );
  }
}

/// Decides which screen to show: splash -> login -> the dashboard for the user's role.
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthState>();
    if (auth.loading) {
      return const Scaffold(body: Center(child: BrandMark(size: 88)));
    }
    if (!auth.loggedIn) return const LoginScreen();
    switch (auth.role) {
      case 'patient':
        return const PatientShell();
      case 'bloodbank':
        return const BloodBankShell();
      case 'doctor':
        return const DoctorShell();
      case 'admin':
        return const AdminShell();
      default:
        return RoleHome(role: auth.role);
    }
  }
}
