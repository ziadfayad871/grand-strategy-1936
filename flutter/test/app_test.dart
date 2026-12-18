// The app boots, offers a country, and lands on the map with the numbers the
// engine sent. This is the smallest proof that the port is a running game and
// not a set of payloads.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/ui/app.dart';
import 'package:imperium/src/ui/group_screen.dart';

Future<void> settle(WidgetTester tester) async {
  await tester.pump();
  for (int i = 0; i < 40; i++) {
    await tester.pump(const Duration(milliseconds: 50));
    if (find.text('IMPERIUM').evaluate().isNotEmpty) return;
  }
}

void main() {
  testWidgets('the app boots to the start screen and starts a campaign', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1600, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const ImperiumApp());
    await settle(tester);

    expect(find.text('IMPERIUM'), findsOneWidget);
    // Arabic is the default, so the choose-country button is the Arabic label.
    expect(find.text('اختار بلدك'), findsOneWidget);

    await tester.tap(find.text('اختار بلدك'));
    await tester.pump();

    // The picker lists real nations from the map.
    expect(find.byType(GridView), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Egypt');
    await tester.pump();

    final Finder egypt = find.text('مصر');
    expect(egypt, findsWidgets);
    await tester.tap(egypt.first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    // The map screen: the clock, the treasury and the order bar are on screen.
    expect(find.text('الخزانة'), findsOneWidget);
    // the strip under the map keeps only what the province box does not carry
    expect(find.text('الحرب'), findsWidgets);
    expect(find.text('جنّد جيش'), findsNothing);
    expect(find.text('1 يناير 2026'), findsOneWidget);
  });

  testWidgets('the menu opens the economy screen with the engine figures', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1600, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const ImperiumApp());
    await settle(tester);
    await tester.tap(find.text('اختار بلدك'));
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'Egypt');
    await tester.pump();
    await tester.tap(find.text('مصر').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    await tester.tap(find.byIcon(Icons.menu));
    await tester.pump();
    // The section heading and its button share a name; the button is the last.
    await tester.tap(find.text('الاقتصاد').last);
    await tester.pump();

    expect(find.byType(GroupScreen), findsOneWidget);
    expect(find.text('البنك'), findsOneWidget);
    expect(find.text('الموارد'), findsOneWidget);
    expect(find.text('المياه'), findsOneWidget);
    // Nothing the engine sent shows up as a bare null.
    expect(find.textContaining('null'), findsNothing);
  });
}
