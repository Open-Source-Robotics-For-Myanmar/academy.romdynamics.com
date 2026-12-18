import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api_service.dart';
import 'auth_controller.dart';
import 'connecting_splash.dart';
import 'sign_in_page.dart';
import 'app_shell.dart';
import 'design_system.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  final api = AdminApiService(prefs: prefs);
  runApp(AdminApp(api: api));
}

class AdminApp extends StatelessWidget {
  final AdminApiService api;

  const AdminApp({super.key, required this.api});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ROM Dynamics Learn — Admin',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: AdminColors.seed),
        scaffoldBackgroundColor: AdminColors.canvas,
        materialTapTargetSize: MaterialTapTargetSize.padded,
        visualDensity: VisualDensity.standard,
        inputDecorationTheme: const InputDecorationTheme(errorMaxLines: 3),
        appBarTheme: const AppBarTheme(centerTitle: false),
        cardTheme: CardThemeData(
          elevation: 0,
          color: Colors.white,
          margin: EdgeInsets.zero,
          shape: RoundedRectangleBorder(
            side: const BorderSide(color: Color(0xffdde5f0)),
            borderRadius: BorderRadius.circular(AdminSpace.radius),
          ),
        ),
      ),
      home: _LaunchScreen(api: api),
    );
  }
}

class _LaunchScreen extends StatefulWidget {
  const _LaunchScreen({required this.api});

  final AdminApiService api;

  @override
  State<_LaunchScreen> createState() => _LaunchScreenState();
}

class _LaunchScreenState extends State<_LaunchScreen> {
  bool _ready = false;

  @override
  Widget build(BuildContext context) {
    if (_ready) return _AuthGate(api: widget.api);
    return ConnectingSplash(onDone: () => setState(() => _ready = true));
  }
}

class _AuthGate extends StatefulWidget {
  final AdminApiService api;

  const _AuthGate({required this.api});

  @override
  State<_AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<_AuthGate> {
  late final AuthController auth;

  @override
  void initState() {
    super.initState();
    auth = AuthController(widget.api);
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: auth,
      builder: (context, _) {
        if (auth.signedIn) {
          return AdminShell(api: widget.api, onSignOut: auth.signOut);
        }
        return SignInPage(auth: auth);
      },
    );
  }
}
