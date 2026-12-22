import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:romdynamics_admin/api_service.dart';
import 'package:romdynamics_admin/app_shell.dart';
import 'package:romdynamics_admin/models.dart';
import 'package:romdynamics_admin/pages/user_detail_page.dart';

class _Api extends AdminApiService {
  _Api(SharedPreferences prefs) : super(prefs: prefs);
  int reviews = 0;

  @override
  Future<AdminSummary> summary() async => AdminSummary.fromJson({
    'users': 15,
    'activeUsers': 12,
    'lockedUsers': 3,
    'activeSessions': 5,
    'pendingPayments': 17,
    'approvedPayments': 45,
  });

  @override
  Future<RateInfo> rate() async => RateInfo.fromJson({'mmk_per_pcd': 5000});

  @override
  Future<List<AdminUser>> users({
    String query = '',
    String status = 'all',
  }) async => [
    AdminUser.fromJson({'id': '1', 'email': 'longname.student@example.com'}),
  ];

  @override
  Future<UserDetail> userDetail(String id) async => UserDetail.fromJson({
    'fullName': 'Example Student',
    'email': 'longname.student@example.com',
    'courses': [
      {
        'title': 'Robotics for beginners',
        'status': 'APPROVED',
        'transactionId': 'ABCD1234567890',
      },
    ],
    'logins': [
      {'event': 'Sign in', 'at': '2026-01-01T05:50:00Z'},
    ],
  });

  @override
  Future<List<PaymentRecord>> payments() async => [
    PaymentRecord.fromJson({
      'id': 'p1',
      'user': 'student@example.com',
      'amount': 500000,
      'course': 'Intro to Robotics',
      'submittedAt': '2026-02-02T00:00:00Z',
      'status': 'PENDING',
    }),
  ];

  @override
  Future<void> reviewPayment(String id, String decision) async {
    reviews++;
  }

  @override
  Future<TelegramStatus> telegramStatus() async =>
      TelegramStatus.fromJson({'configured': true});

  @override
  Future<EmailSettings> emailSettings() async => EmailSettings.fromJson({
    'configured': true,
    'host': 'smtp.example.test',
    'port': 587,
    'security': 'starttls',
    'username': 'academy@romdynamics.com',
    'password_set': true,
    'from_email': 'academy@romdynamics.com',
    'from_name': 'ROM Dynamics Academy',
    'timeout_seconds': 15,
  });

  @override
  Future<List<BackupFile>> backups() async => [
    BackupFile.fromJson({
      'name': 'student-20261202T090722-0123456789abcdef.json',
      'size': 654321,
    }),
  ];

  @override
  Future<List<AdminCourse>> courses() async => [
    AdminCourse.fromJson({
      'slug': 'robotics',
      'course_id': '003',
      'title': 'Professional Robotic Engineering Diploma (Second Year)',
    }),
  ];

  @override
  Future<String> courseMarkdown(String slug) async => '# Robotics';
}

void main() {
  for (final (size, scale) in [
    (const Size(320, 568), 1.0),
    (const Size(360, 430), 2.0),
    (const Size(820, 1024), 1.0),
    (const Size(1024, 390), 1.0),
    (const Size(1440, 900), 1.0),
  ]) {
    testWidgets('Admin pages, dialogs and navigation at $size × $scale', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      final api = _Api(await SharedPreferences.getInstance());
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: AdminShell(api: api, onSignOut: () async {}),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('17'), findsOneWidget);
      expect(find.text('12'), findsOneWidget);
      expect(tester.takeException(), isNull);

      Future<void> tap(Finder target) async {
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        await tester.tap(target);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }

      Future<void> navigate(String label) async {
        if (size.width / scale < 720) {
          await tap(find.byIcon(Icons.menu));
          final tile = find.widgetWithText(ListTile, label);
          await tester.scrollUntilVisible(
            tile,
            140,
            scrollable: find
                .descendant(
                  of: find.byType(Drawer),
                  matching: find.byType(Scrollable),
                )
                .first,
          );
          await tap(tile);
        } else {
          await tap(find.byTooltip(label));
        }
      }

      await navigate('User accounts');
      await tap(find.text('Details'));
      expect(find.byType(UserDetailPage), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await navigate('Overview');
      await tap(find.text('Pending payments'));
      expect(
        tester
            .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Pending'))
            .selected,
        isTrue,
      );
      await tap(find.text('Approved'));
      expect(find.text('No payments match this filter.'), findsOneWidget);
      await tap(find.text('All'));
      expect(find.text('student@example.com'), findsOneWidget);
      expect(find.text('Intro to Robotics'), findsOneWidget);
      await tap(find.text('Approve'));
      await tap(find.text('Cancel'));
      expect(api.reviews, 0);
      await navigate('PCD rate');
      await navigate('Telegram');
      await navigate('Email');
      expect(find.text('SMTP configuration'), findsOneWidget);
      await navigate('Backups');
      await tap(find.text('Restore'));
      await tap(find.text('Cancel'));
      await navigate('Courses');
      await tap(find.text('Edit Markdown'));
      tester.view.viewInsets = FakeViewPadding(bottom: size.height * .45);
      await tester.pumpAndSettle();
      expect(find.text('# Robotics'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tap(find.byTooltip('Cancel'));
    });
  }
}
