import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:romdynamics_landing/api_service.dart';
import 'package:romdynamics_landing/auth_controller.dart';
import 'package:romdynamics_landing/course_detail_page.dart';
import 'package:romdynamics_landing/models.dart';
import 'package:romdynamics_landing/sign_up_page.dart';
import 'package:romdynamics_landing/sign_in_page.dart';
import 'package:romdynamics_landing/sign_up_page.dart';

class _FakeAuthService extends AuthService {
  @override
  Future<AuthResult> signIn({
    required String email,
    required String password,
  }) async {
    return AuthResult(
      accessToken: 'test-token',
      user: const User(
        id: 1,
        fullName: 'Test User',
        email: 'test@example.com',
        role: 'STUDENT',
        isActive: true,
      ),
    );
  }

  @override
  Future<AuthResult> signUp({
    required String fullName,
    required String email,
    required String password,
  }) async {
    return AuthResult(
      accessToken: 'test-signup-token',
      user: User(
        id: 2,
        fullName: fullName,
        email: email,
        role: 'STUDENT',
        isActive: true,
      ),
    );
  }

  @override
  Future<User> me(String accessToken) async {
    throw ApiException('Not used in this test.');
  }
}

void main() {
  test('Course model parses fees and module names', () {
    final course = Course.fromJson({
      'slug': 'test-course',
      'title': 'Test Course',
      'category': 'Robotics',
      'duration': '1 month',
      'summary': 'A test course.',
      'availability': 'contact_to_confirm',
      'modules': [
        'Module One',
        {'name': 'Module Two'},
      ],
      'fees': [
        {'mode': 'Online', 'amount': 100000, 'basis': 'month'},
      ],
    });

    expect(course.title, 'Test Course');
    expect(course.modules, ['Module One', 'Module Two']);
    expect(course.fees.single.amount, 100000);
    expect(course.lowestFee!.amount, 100000);
  });

  testWidgets('Course detail page shows the course facts', (tester) async {
    final course = Course(
      slug: 'test-course',
      title: 'Test Course',
      category: 'Robotics',
      duration: '1 month',
      summary: 'A test course.',
      availability: 'contact_to_confirm',
      modules: const ['Module One', 'Module Two'],
      fees: const [
        CourseFee(mode: 'Online', amount: 100000, basis: 'month'),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: AuthScope(
          controller: AuthController(_FakeAuthService()),
          child: CourseDetailPage(course: course),
        ),
      ),
    );

    expect(find.text('Test Course'), findsOneWidget);
    expect(find.text('Online'), findsOneWidget);
    expect(find.text('Module One'), findsOneWidget);
    expect(find.text('Module Two'), findsOneWidget);
  });

  testWidgets('Sign-up shows validation errors for an empty form', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: AuthScope(
          controller: AuthController(_FakeAuthService()),
          child: const SignUpPage(),
        ),
      ),
    );

    await tester.tap(find.widgetWithText(FilledButton, 'Create account'));
    await tester.pump();

    expect(find.text('Name is required.'), findsOneWidget);
    expect(find.text('Email is required.'), findsOneWidget);
    expect(find.text('Password is required.'), findsOneWidget);
  });

  testWidgets('Sign-in submits credentials and reaches the home route', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final auth = AuthController(_FakeAuthService());

    await tester.pumpWidget(
      AuthScope(
        controller: auth,
        child: MaterialApp(
          initialRoute: '/sign-in',
          routes: {
            '/sign-in': (_) => const SignInPage(),
            '/': (_) => const Scaffold(body: Text('Home')),
          },
        ),
      ),
    );

    await tester.enterText(find.byType(TextFormField).at(0), 'test@example.com');
    await tester.enterText(find.byType(TextFormField).at(1), 'password123');
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.pumpAndSettle();

    expect(auth.isAuthenticated, isTrue);
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Welcome back, Test User'), findsOneWidget);
  });

  testWidgets('Sign-up submits the form and reaches the home route', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final auth = AuthController(_FakeAuthService());

    await tester.pumpWidget(
      AuthScope(
        controller: auth,
        child: MaterialApp(
          initialRoute: '/sign-up',
          routes: {
            '/sign-up': (_) => const SignUpPage(),
            '/': (_) => const Scaffold(body: Text('Home')),
          },
        ),
      ),
    );

    await tester.enterText(find.byType(TextFormField).at(0), 'New Student');
    await tester.enterText(find.byType(TextFormField).at(1), 'new@example.com');
    await tester.enterText(find.byType(TextFormField).at(2), 'password123');
    await tester.enterText(find.byType(TextFormField).at(3), 'password123');
    await tester.tap(find.widgetWithText(FilledButton, 'Create account'));
    await tester.pumpAndSettle();

    expect(auth.isAuthenticated, isTrue);
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Welcome, New Student'), findsOneWidget);
  });

  for (final size in <Size>[const Size(390, 844), const Size(820, 1180), const Size(1440, 900)]) {
    testWidgets('Sign-in layout adapts to phone, tablet and laptop (${size.width}px)', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          home: AuthScope(
            controller: AuthController(_FakeAuthService()),
            child: const SignInPage(),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Sign in'), findsWidgets);
      expect(find.text('Email'), findsOneWidget);
      expect(find.text('Password'), findsOneWidget);
    });
  }

  testWidgets('Sign-up page adapts to phone width', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: AuthScope(
          controller: AuthController(_FakeAuthService()),
          child: const SignUpPage(),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Create account'), findsWidgets);
    expect(find.text('Full name'), findsOneWidget);
    expect(find.text('Confirm password'), findsOneWidget);
  });

  for (final size in <Size>[const Size(390, 844), const Size(820, 1180), const Size(1440, 900)]) {
    testWidgets('Course detail layout adapts to phone, tablet and laptop (${size.width}px)', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final course = Course(
        slug: 'responsive-course',
        title: 'Responsive Course',
        category: 'Robotics',
        duration: '1 month',
        summary: 'A responsive layout test course.',
        availability: 'contact_to_confirm',
        modules: const ['Module One', 'Module Two'],
        fees: const [
          CourseFee(mode: 'Online', amount: 100000, basis: 'month'),
        ],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: AuthScope(
            controller: AuthController(_FakeAuthService()),
            child: CourseDetailPage(course: course),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Responsive Course'), findsOneWidget);
      expect(find.text('Module One'), findsOneWidget);
      expect(find.text('Online'), findsOneWidget);
    });
  }
}
