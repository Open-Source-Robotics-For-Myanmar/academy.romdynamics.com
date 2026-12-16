/** ROM Dynamics Learn — Flutter Material 3 student landing app. */

import 'package:flutter/material.dart';

import 'api_service.dart';
import 'auth_controller.dart';
import 'connecting_splash.dart';
import 'design_system.dart';
import 'home_page.dart';
import 'profile_page.dart';
import 'wallet_page.dart';
import 'sign_in_page.dart';
import 'sign_up_page.dart';

void main() {
  final authController = AuthController(AuthService());
  authController.restore();
  runApp(ROMDynamicsApp(authController: authController));
}

class ROMDynamicsApp extends StatelessWidget {
  const ROMDynamicsApp({super.key, required this.authController});

  final AuthController authController;

  @override
  Widget build(BuildContext context) {
    return AuthScope(
      controller: authController,
      child: MaterialApp(
        title: 'ROM Dynamics Learn',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        initialRoute: '/',
        routes: {
          '/': (_) => _LaunchScreen(authController: authController),
          '/wallet': (_) => const WalletPage(),
          '/profile': (_) => const ProfilePage(),
          '/sign-in': (_) => const SignInPage(),
          '/sign-up': (_) => const SignUpPage(),
        },
      ),
    );
  }
}

class _LaunchScreen extends StatefulWidget {
  const _LaunchScreen({required this.authController});

  final AuthController authController;

  @override
  State<_LaunchScreen> createState() => _LaunchScreenState();
}

class _LaunchScreenState extends State<_LaunchScreen> {
  bool _ready = false;

  @override
  Widget build(BuildContext context) {
    if (_ready) return const HomePage();
    return ConnectingSplash(
      onDone: () => setState(() => _ready = true),
    );
  }
}
