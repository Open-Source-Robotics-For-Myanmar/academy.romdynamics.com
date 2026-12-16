import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:romdynamics_landing/connecting_splash.dart';

void main() {
  testWidgets('connecting splash shows branding then finishes', (tester) async {
    var done = false;
    await tester.pumpWidget(
      MaterialApp(home: ConnectingSplash(onDone: () => done = true)),
    );

    expect(find.textContaining('ROM Learning Academy'), findsOneWidget);
    expect(find.textContaining('Connecting'), findsOneWidget);

    await tester.pump(const Duration(seconds: 3));
    expect(done, isTrue);
  });
}
