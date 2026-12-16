import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:romdynamics_admin/api_service.dart';
import 'package:romdynamics_admin/auth_controller.dart';
import 'package:romdynamics_admin/design_system.dart';
import 'package:romdynamics_admin/sign_in_page.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('breakpoints adapt to width and text scale', () {
    expect(AdminBreakpoints.usePersistentNav(820, 1), isFalse);
    expect(AdminBreakpoints.usePersistentNav(1440, 1), isTrue);
    expect(AdminBreakpoints.usePersistentNav(1440, 2), isFalse);
    expect(AdminBreakpoints.columns(390, 1), 1);
    expect(AdminBreakpoints.columns(600, 1), 2);
    expect(AdminBreakpoints.columns(820, 1), 3);
    expect(AdminBreakpoints.columns(1440, 1), 4);
  });

  testWidgets('sign in page renders without layout errors', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final prefs = await SharedPreferences.getInstance();
    final auth = AuthController(AdminApiService(prefs: prefs));

    await tester.pumpWidget(MaterialApp(home: SignInPage(auth: auth)));

    expect(find.text('Administrator sign-in'), findsOneWidget);
    expect(find.byType(TextFormField), findsNWidgets(2));
  });
}
