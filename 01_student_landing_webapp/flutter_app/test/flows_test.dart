import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:romdynamics_landing/api_service.dart';
import 'package:romdynamics_landing/auth_controller.dart';
import 'package:romdynamics_landing/home_page.dart';
import 'package:romdynamics_landing/profile_page.dart';
import 'package:romdynamics_landing/design_system.dart';
import 'package:romdynamics_landing/course_detail_page.dart';
import 'package:romdynamics_landing/models.dart';
import 'package:romdynamics_landing/widgets.dart';
import 'package:romdynamics_landing/my_wallet_section.dart';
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
    required String phone,
    required String country,
    required String career,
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

class _FakeCourseService extends CourseService {
  _FakeCourseService(this.courses);

  final List<Course> courses;

  @override
  Future<List<Course>> fetchCourses() async => courses;
}

List<Course> _catalogCourses() {
  return [
    Course(
      slug: 'robotics-engineering',
      title: 'Professional Robotic Engineering Diploma',
      category: 'Robotics',
      duration: '1 year',
      summary: 'Build a foundation in robot software, embedded systems and autonomous navigation.',
      availability: 'contact_to_confirm',
      modules: const ['Linux', 'ROS 2', 'SLAM', 'Navigation 2'],
      fees: const [
        CourseFee(mode: 'In campus', amount: 800000, basis: 'month'),
        CourseFee(mode: 'Online live', amount: 500000, basis: 'month'),
      ],
    ),
    Course(
      slug: 'robotics-developer',
      title: 'Robotics Developer Class',
      category: 'Robotics',
      duration: '4 months',
      summary: 'Learn the Linux, C++ and ROS 2 skills used to develop and simulate robots.',
      availability: 'contact_to_confirm',
      modules: const ['Linux Foundation', 'C++ Programming', 'ROS 2'],
      fees: const [
        CourseFee(mode: 'Online recording', amount: 350000, basis: 'module'),
      ],
    ),
    Course(
      slug: 'ai-crash-course',
      title: 'AI Crash Course',
      category: 'Artificial Intelligence',
      duration: '3 months',
      summary: 'Explore mathematical foundations, machine learning, neural networks and intelligent agents.',
      availability: 'contact_to_confirm',
      modules: const ['Machine Learning', 'Deep Learning', 'AI Agents'],
      fees: const [
        CourseFee(mode: 'Online recording', amount: 500000, basis: 'course'),
      ],
    ),
  ];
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
      fees: const [CourseFee(mode: 'Online', amount: 100000, basis: 'month')],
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

  testWidgets('Sign-up shows validation errors for an empty form', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: AuthScope(
          controller: AuthController(_FakeAuthService()),
          child: const SignUpPage(),
        ),
      ),
    );

    await tester.ensureVisible(
      find.widgetWithText(FilledButton, 'Create account'),
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Create account'));
    await tester.pump();

    expect(find.text('Name is required.'), findsOneWidget);
    expect(find.text('Email is required.'), findsOneWidget);
    expect(find.text('Password is required.'), findsOneWidget);
  });

  testWidgets('Sign-in submits credentials and reaches the home route', (
    tester,
  ) async {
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

    await tester.enterText(
      find.byType(TextFormField).at(0),
      'test@example.com',
    );
    await tester.enterText(find.byType(TextFormField).at(1), 'password123');
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.pumpAndSettle();

    expect(auth.isAuthenticated, isTrue);
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Welcome back, Test User'), findsOneWidget);
  });

  testWidgets('Sign-up submits the form and reaches the home route', (
    tester,
  ) async {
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
    await tester.enterText(find.byType(TextFormField).at(2), '+95912345678');
    await tester.enterText(find.byType(TextFormField).at(3), 'Myanmar');
    await tester.enterText(find.byType(TextFormField).at(4), 'Engineering');
    await tester.enterText(find.byType(TextFormField).at(5), 'password123');
    await tester.enterText(find.byType(TextFormField).at(6), 'password123');
    await tester.ensureVisible(
      find.widgetWithText(FilledButton, 'Create account'),
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Create account'));
    await tester.pumpAndSettle();

    expect(auth.isAuthenticated, isTrue);
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Welcome, New Student'), findsOneWidget);
  });

  for (final size in <Size>[
    const Size(390, 844),
    const Size(820, 1180),
    const Size(1440, 900),
  ]) {
    testWidgets(
      'Sign-in layout adapts to phone, tablet and laptop (${size.width}px)',
      (tester) async {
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
      },
    );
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
    expect(find.text('Username'), findsOneWidget);
    expect(find.text('Confirm password'), findsOneWidget);
  });

  for (final size in <Size>[
    const Size(390, 844),
    const Size(820, 1180),
    const Size(1440, 900),
  ]) {
    testWidgets(
      'Course detail layout adapts to phone, tablet and laptop (${size.width}px)',
      (tester) async {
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
      },
    );
  }

  testWidgets('CourseCover height follows available width', (tester) async {
    final course = Course(
      slug: 'cover-course',
      title: 'Cover Course',
      category: 'Robotics',
      duration: '1 month',
      summary: 'Cover test.',
      availability: 'contact_to_confirm',
      modules: const ['Module One'],
      fees: const [],
    );

    for (final width in <double>[320, 400, 480]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: width,
              child: CourseCover(course: course),
            ),
          ),
        ),
      );
      await tester.pump();

      final size = tester.getSize(find.byType(CourseCover));
      expect(size.width, width);
      expect(
        size.height,
        closeTo(width / (16 / 9), 0.1),
        reason: 'cover should stay proportional to its width',
      );
    }
  });

  for (final size in <Size>[
    const Size(390, 844),
    const Size(820, 1180),
    const Size(1440, 900),
  ]) {
    testWidgets(
      'Catalogue grid adapts to phone, tablet and laptop (${size.width}px)',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          AuthScope(
            controller: AuthController(_FakeAuthService()),
            child: MaterialApp(
              home: HomePage(
                coursesService: _FakeCourseService(_catalogCourses()),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(AppBar), findsNothing);
        expect(
          find.text('Learn by building the machines of tomorrow.'),
          findsOneWidget,
        );
        expect(
          find.text('Professional Robotic Engineering Diploma'),
          findsOneWidget,
        );
        expect(find.text('AI Crash Course'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }

  Widget responsiveApp(Widget page, {double scale = 1}) => AuthScope(
    controller: AuthController(_FakeAuthService()),
    child: MaterialApp(
      theme: AppTheme.light(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(scale),
          disableAnimations: true,
        ),
        child: child!,
      ),
      routes: {'/sign-in': (_) => const SignInPage()},
      home: page,
    ),
  );

  const longCourse = Course(
    slug: 'robotics-second-year',
    title: 'Professional Robotic Engineering Diploma (Second Year)',
    category: 'Artificial Intelligence',
    duration: '1.5 months',
    summary: 'Robotics and machine learning in real-world projects.',
    availability: 'coming_soon',
    modules: ['Real-time systems and embedded programming for robotics'],
    fees: [
      CourseFee(
        mode: 'Online Recording (Google Classroom) Class',
        amount: 1500000,
        basis: 'course',
      ),
    ],
  );

  testWidgets(
    'Resizing retains filters and uses one to four readable columns',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final service = _FakeCourseService([..._catalogCourses(), longCourse]);
      await tester.pumpWidget(responsiveApp(HomePage(coursesService: service)));
      await tester.pumpAndSettle();
      final covers = find.byType(CourseCover);
      for (final (width, columns) in [
        (320, 1),
        (440, 1),
        (640, 2),
        (820, 2),
        (1024, 2),
        (1280, 3),
        (1440, 4),
        (2560, 4),
      ]) {
        tester.view.physicalSize = Size(width.toDouble(), 540);
        await tester.pumpAndSettle();
        final first = tester.getTopLeft(covers.first);
        final last = tester.getTopRight(covers.at(columns - 1));
        expect(last.dy, first.dy);
        final left = width < 1000
            ? 0
            : tester.getTopRight(find.byType(VerticalDivider)).dx;
        expect(width - last.dx, closeTo(first.dx - left, 1));
        if (columns < 4) {
          expect(
            tester.getTopLeft(covers.at(columns)).dy,
            greaterThan(first.dy),
          );
        }
        expect(tester.takeException(), isNull);
      }
      final ai = find.widgetWithText(ChoiceChip, 'Artificial Intelligence');
      await tester.ensureVisible(ai);
      await tester.tap(ai);
      await tester.pumpAndSettle();
      expect(covers, findsNWidgets(2));
      await tester.enterText(find.byType(TextField), 'agent');
      await tester.pumpAndSettle();
      expect(covers, findsOneWidget);
      tester.view.physicalSize = const Size(390, 844);
      await tester.pumpAndSettle();
      expect(find.byType(DropdownButtonFormField<String>), findsOneWidget);
      expect(covers, findsOneWidget);
      final clear = find.byTooltip('Clear search');
      await tester.ensureVisible(clear);
      await tester.tap(clear);
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        isEmpty,
      );
      expect(covers, findsNWidgets(2));
    },
  );

  testWidgets(
    'Desktop sidebar scrolls to sections and keeps wallet on the landing page',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1440, 780);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        responsiveApp(
          HomePage(coursesService: _FakeCourseService(_catalogCourses())),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byTooltip('Open menu'), findsNothing);
      final dashboard = find.byKey(const ValueKey('menu-dashboard'));
      final origin = tester.getTopLeft(dashboard);
      for (final (name, title) in [
        ('courses', 'Course catalogue'),
        ('support', 'Questions before you enroll?'),
        ('dashboard', 'Learn by building the machines of tomorrow.'),
      ]) {
        final tile = find.byKey(ValueKey('menu-$name'));
        await tester.tap(tile);
        await tester.pumpAndSettle();
        expect(tester.widget<ListTile>(tile).selected, isTrue);
        expect(tester.getTopLeft(dashboard), origin);
        expect(tester.getCenter(find.text(title)).dy, inInclusiveRange(0, 780));
      }
      expect(find.byKey(const ValueKey('menu-learning')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('menu-wallet')));
      await tester.pumpAndSettle();
      expect(find.byType(MyWalletSection), findsOneWidget);
      expect(
        find.text('Sign in to see your PCD balance and wallet history.'),
        findsOneWidget,
      );
      expect(dashboard, findsOneWidget);
    },
  );

  testWidgets('Desktop sidebar collapses to icons and expands with labels', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1440, 780);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      responsiveApp(
        HomePage(coursesService: _FakeCourseService(_catalogCourses())),
      ),
    );
    await tester.pumpAndSettle();

    final courses = find.byKey(const ValueKey('menu-courses'));
    expect(tester.widget<ListTile>(courses).title, isA<Text>());
    await tester.tap(find.byTooltip('Collapse menu'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Expand menu'), findsOneWidget);
    expect(courses, findsOneWidget);
    expect(find.widgetWithText(ListTile, 'Courses'), findsNothing);
    expect(tester.widget<IconButton>(courses).icon, isA<Icon>());

    await tester.tap(courses);
    await tester.pumpAndSettle();
    expect(find.text('Course catalogue'), findsOneWidget);
    await tester.tap(find.byTooltip('Expand menu'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ListTile, 'Courses'), findsOneWidget);
  });

  testWidgets(
    'Phone menu closes after navigating and remains reachable while scrolling',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 710);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        responsiveApp(
          HomePage(coursesService: _FakeCourseService(_catalogCourses())),
        ),
      );
      await tester.pumpAndSettle();
      for (final (name, title) in [
        ('Support', 'Questions before you enroll?'),
        ('Dashboard', 'Learn by building the machines of tomorrow.'),
      ]) {
        await tester.tap(find.byTooltip('Open menu'));
        await tester.pumpAndSettle();
        expect(find.byType(Drawer), findsOneWidget);
        await tester.tap(find.widgetWithText(ListTile, name));
        await tester.pumpAndSettle();
        expect(find.byType(Drawer), findsNothing);
        expect(tester.getCenter(find.text(title)).dy, inInclusiveRange(0, 710));
      }
    },
  );

  testWidgets('Drawer handles large text on a short screen', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 420);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      responsiveApp(
        HomePage(coursesService: _FakeCourseService(_catalogCourses())),
        scale: 2,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Open menu'));
    await tester.pumpAndSettle();
    final support = find.byKey(const ValueKey('menu-support'));
    await tester.ensureVisible(support);
    await tester.tap(support);
    await tester.pumpAndSettle();
    expect(find.byType(Drawer), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Narrow layouts and double text size allow content to grow', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    for (final size in [
      const Size(320, 640),
      const Size(932, 390),
      const Size(1280, 480),
    ]) {
      tester.view.physicalSize = size;
      for (final page in <Widget>[
        HomePage(
          coursesService: _FakeCourseService([
            ..._catalogCourses(),
            longCourse,
          ]),
        ),
        const CourseDetailPage(course: longCourse),
        const SignUpPage(),
        const SignInPage(),
      ]) {
        await tester.pumpWidget(responsiveApp(page, scale: 2));
        await tester.pumpAndSettle();
        expect(
          tester.takeException(),
          isNull,
          reason: '$size ${page.runtimeType}',
        );
      }
    }
  });

  testWidgets('Short desktop sign-up form scrolls through validation errors', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 360);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(responsiveApp(const SignUpPage()));
    final submit = find.widgetWithText(FilledButton, 'Create account');
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(find.text('Name is required.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Buying requires sign-in and unavailable courses have no buy action',
    (tester) async {
      await tester.pumpWidget(
        responsiveApp(CourseDetailPage(course: _catalogCourses().first)),
      );
      final buy = find.text('Sign in to buy');
      expect(buy, findsNWidgets(2));
      await tester.ensureVisible(buy.first);
      await tester.tap(buy.first);
      await tester.pumpAndSettle();
      expect(find.byType(SignInPage), findsOneWidget);
      expect(find.text('Submit for approval'), findsNothing);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.pumpWidget(
        responsiveApp(const CourseDetailPage(course: longCourse)),
      );
      expect(buy, findsNothing);
      expect(find.text('Contact admissions'), findsOneWidget);
    },
  );

  test('Profile prefers username and never uses an email as a name', () {
    final legacy = {
      'email': 'learner@example.com',
      'fullName': 'learner@example.com',
    };
    expect(User.fromJson(legacy).fullName, 'learner');
    expect(
      User.fromJson({...legacy, 'username': '  My Name  '}).fullName,
      'My Name',
    );
    expect(User.fromJson({'username': '', 'full_name': 'Mya'}).fullName, 'Mya');
  });

  testWidgets(
    'Unverified courses stay hidden, then a new student can browse and buy',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final auth = AuthController(_FakeAuthService());
      await auth.signIn(email: 'test@example.com', password: 'test');
      var learning = '{}';
      await http.runWithClient(
        () async {
          await tester.pumpWidget(
            AuthScope(
              controller: auth,
              child: MaterialApp(
                theme: AppTheme.light(),
                home: HomePage(
                  coursesService: _FakeCourseService(_catalogCourses()),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.byType(CourseCover), findsNothing);
          expect(find.text('Could not verify your courses'), findsOneWidget);
          expect(find.text('Browse courses'), findsNothing);
          expect(find.text('0 PCD'), findsNWidgets(2));

          learning = '{"items": [], "pending": []}';
          await tester.tap(find.byTooltip('Refresh My Learning'));
          await tester.pumpAndSettle();
          expect(
            find.text('You haven’t purchased a course yet.'),
            findsOneWidget,
          );
          expect(find.byType(CourseCover), findsNWidgets(3));
          final browse = find.text('Browse courses');
          await tester.ensureVisible(browse);
          await tester.tap(browse);
          await tester.pumpAndSettle();
          expect(find.text('Course catalogue').hitTestable(), findsOneWidget);
          final course = find.text('AI Crash Course');
          await tester.ensureVisible(course);
          await tester.tap(course);
          await tester.pumpAndSettle();
          final buy = find.text('Buy course');
          await tester.ensureVisible(buy);
          await tester.tap(buy);
          await tester.pumpAndSettle();
          expect(find.text('Submit for approval'), findsNothing);
          learning = '{"items":[{"slug":"ai-crash-course","title":"AI Crash Course"}]}';
          await tester.tap(find.text('Return to dashboard'));
          await tester.pumpAndSettle();
          expect(find.text('Open course'), findsOneWidget);
          expect(find.text('AI Crash Course'), findsOneWidget);
          expect(find.text('Browse courses'), findsNothing);
          await tester.pumpWidget(const SizedBox.shrink());
        },
        () => MockClient(
          (request) async => switch (request.url.path) {
            '/api/wallet/learning' => http.Response(learning, 200),
            '/api/wallet/' => http.Response('{"balance":0}', 200),
            '/api/pcd/rate' => http.Response(
              '{"detail":"Rate unavailable"}',
              503,
            ),
            '/api/payments/checkout' => http.Response(
              '{"detail":"Already enrolled"}',
              409,
            ),
            _ => http.Response('{"items":[]}', 200),
          },
        ),
      );
    },
  );

  test('PCD formatting preserves whole credits and fractional units', () {
    expect(pcdValue(0), '0');
    expect(pcdValue(5000), '5000');
    expect(pcdValue('100.0000'), '100');
    expect(pcdValue('1.0250'), '1.025');
  });

  testWidgets('Wallet reads credits and status from the signed-in account', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final auth = AuthController(_FakeAuthService());
    await auth.signIn(email: 'test@example.com', password: 'test');
    await http.runWithClient(
      () async {
        await tester.pumpWidget(
          AuthScope(
            controller: auth,
            child: MaterialApp(
              theme: AppTheme.light(),
              home: const Scaffold(body: MyWalletSection(token: 'test-token')),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('100 PCD'), findsOneWidget);
        await tester.tap(find.text('Recent wallet activity'));
        await tester.pumpAndSettle();
        expect(find.text('APPROVED'), findsOneWidget);
        expect(find.text('1 PCD = 5000 MMK'), findsOneWidget);
      },
      () => MockClient((request) async {
        expect(request.headers['Authorization'], 'Bearer test-token');
        if (request.url.path == '/api/pcd/rate') {
          return http.Response('{"rate":{"mmk_per_pcd":5000.0}}', 200);
        }
        return http.Response(
          '{"balance":100.0,"transactions":[{"course_title":"AI Crash Course","amount_mmk":500000,"status":"APPROVED","submitted_at":"2026-01-01","credited":100}]}',
          200,
        );
      }),
    );
  });

  testWidgets(
    'Sign-in resumes the selected fee with no client-supplied amount',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final requests = <String>[];
      await http.runWithClient(
        () async {
          await tester.pumpWidget(
            responsiveApp(CourseDetailPage(course: _catalogCourses().first)),
          );
          final buy = find.text('Sign in to buy').last;
          await tester.ensureVisible(buy);
          await tester.tap(buy);
          await tester.pumpAndSettle();
          await tester.enterText(
            find.byType(TextFormField).first,
            'test@example.com',
          );
          await tester.enterText(
            find.byType(TextFormField).last,
            'password123',
          );
          final submit = find.widgetWithText(FilledButton, 'Sign in');
          await tester.ensureVisible(submit);
          await tester.tap(submit);
          await tester.pumpAndSettle();
          expect(find.text('Course payment'), findsOneWidget);
          expect(requests, [
            '/api/payments/checkout',
            '/api/payments/quote/info/0',
            '/api/payments/quote/info/1',
          ]);
          expect(find.text('MMK 500,000 per month'), findsOneWidget);
          expect(find.text('Submit for approval'), findsOneWidget);
        },
        () => MockClient((req) async {
          requests.add(req.url.path);
          expect(req.headers['Authorization'], 'Bearer test-token');
          if (req.method == 'POST') {
            expect(jsonDecode(req.body), {
              'course_slug': 'robotics-engineering',
              'fee_index': 1,
            });
            return http.Response(
              '{"id":"quote","course_title":"Robotics","fee":{"mode":"Online live","basis":"month"},"amount_mmk":500000,"pcd":100,"mmk_per_pcd":5000}',
              201,
            );
          }
          return http.Response.bytes(
            base64Decode(
              'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
            ),
            200,
          );
        }),
      );
    },
  );

  for (final (size, scale) in [
    (const Size(320, 568), 1.0),
    (const Size(360, 480), 2.0),
    (const Size(820, 1024), 1.0),
    (const Size(1280, 460), 1.0),
    (const Size(1920, 1080), 1.0),
  ]) {
    testWidgets('Signed-in navigation, inbox and purchases at $size × $scale', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({});
      final auth = AuthController(_FakeAuthService());
      await auth.signIn(email: 'test@example.com', password: 'test');
      var read = false;
      await http.runWithClient(
        () async {
          await tester.pumpWidget(
            AuthScope(
              controller: auth,
              child: MaterialApp(
                theme: AppTheme.light(),
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context)
                      .copyWith(textScaler: TextScaler.linear(scale)),
                  child: child!,
                ),
                home: HomePage(
                  coursesService: _FakeCourseService(_catalogCourses()),
                ),
                routes: {'/profile': (context) => const ProfilePage()},
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(
            find.text('Learn by building the machines of tomorrow.'),
            findsNothing,
          );
          expect(find.text('100.025 PCD'), findsNWidgets(2));
          expect(find.byType(CourseCover), findsNWidgets(2));
          expect(
            find.byKey(const ValueKey('learning-ai-crash-course')),
            findsOneWidget,
          );
          expect(find.text('AI Crash Course'), findsOneWidget);
          expect(
            find.text('Professional Robotic Engineering Diploma'),
            findsNothing,
          );
          expect(find.text('Robotics Developer Class'), findsOneWidget);
          expect(find.text('Open course'), findsOneWidget);
          expect(find.text('test@example.com'), findsNothing);
          expect(find.text('Learning path'), findsNothing);
          expect(find.text('Payment in review'), findsOneWidget);
          final inbox = find.byTooltip('1 unread notifications');
          final pos = tester.getCenter(inbox);
          Future<void> tap(Finder finder) async {
            await tester.ensureVisible(finder);
            await tester.pumpAndSettle();
            await tester.tap(finder);
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
          }

          expect(pos.dx, closeTo(size.width - 32, 1));
          final wallet = find.byKey(const ValueKey('top-wallet'));
          final balancePosition = tester.getCenter(wallet);
          await tap(wallet);
          expect(find.byType(HomePage), findsOneWidget);
          expect(tester.getCenter(wallet), balancePosition);
          expect(tester.getCenter(inbox), pos);
          await tap(find.text('Recent wallet activity'));
          expect(find.text('+100.025 PCD'), findsOneWidget);
          await tap(find.text('AI Crash Course'));
          expect(find.text('Enrolled'), findsOneWidget);
          expect(find.text('Buy course'), findsNothing);
          await tap(find.byTooltip('Back to courses'));
          await tester.pumpAndSettle();
          expect(tester.getCenter(inbox), pos);
          await tap(inbox);
          await tap(find.text('Mark all read'));
          expect(find.text('Mark all read'), findsNothing);
          await tap(find.text('Close'));
          await tap(find.byTooltip('Profile: Test User'));
          expect(find.text('Username'), findsOneWidget);
          expect(
            find.descendant(
              of: find.byType(AppBar),
              matching: find.text('Test User'),
            ),
            findsOneWidget,
          );
          expect(find.text('Lock & sign out'), findsNothing);
          await tap(find.widgetWithText(OutlinedButton, 'Delete account'));
          tester.view.viewInsets = FakeViewPadding(bottom: size.height * 0.4);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          await tap(find.text('Cancel'));
          await tester.pumpWidget(const SizedBox.shrink());
        },
        () => MockClient((request) async {
          final path = request.url.path;
          if (path.endsWith('read-all')) read = true;
          final data = switch (path) {
            '/api/wallet/' => {
              'balance': 100.025,
              'transactions': [
                {
                  'course_title': 'Previous course',
                  'status': 'APPROVED',
                  'credited': 100.025,
                },
              ],
            },
            '/api/pcd/rate' => {
              'rate': {'mmk_per_pcd': 5000},
            },
            '/api/wallet/learning' => {
              'items': [
                {'slug': 'ai-crash-course', 'title': 'AI Crash Course'},
              ],
              'pending': [
                {
                  'slug': 'robotics-engineering',
                  'title': 'Robotics Engineering',
                },
              ],
            },
            '/api/wallet/notifications' => {
              'items': [
                {
                  'title': 'Payment update',
                  'message': 'Your payment has been approved.',
                  'id': '1',
                  if (read) 'read_at': '2026-12-01',
                },
              ],
            },
            '/api/auth/profile' => auth.user!.toJson(),
            _ => {'items': []},
          };
          return http.Response(jsonEncode(data), 200);
        }),
      );
    });
  }
}
