import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/ui/app.dart';

void main() {
  testWidgets('MapHomeScreen loads the bundled map and shows the map', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const ImperiumApp());
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(CustomPaint), findsWidgets);
    expect(find.textContaining('missing or unreadable asset'), findsNothing);
  });
}
