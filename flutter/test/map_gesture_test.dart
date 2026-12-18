// The map has to feel like a map: a double tap zooms to the point you tapped and
// animates there, a fling keeps sliding after the finger lifts, and neither takes
// the view outside its limits.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/assets/game_assets.dart';
import 'package:imperium/src/map/map_canvas.dart';
import 'package:imperium/src/map/map_view.dart';
import 'package:imperium/src/map/palette.dart';
import 'package:imperium/src/map/province_map.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ProvinceMap map;
  late MapPalette palette;

  setUpAll(() async {
    map = await GameAssets.loadMap('2026');
    palette = MapPalette(map);
  });

  Future<MapCanvasState> pumpMap(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1600, 720);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: MapCanvas(map: map, palette: palette)),
    ));
    await tester.pump();
    final Finder finder = find.byType(MapCanvas);
    return tester.state<MapCanvasState>(finder);
  }

  testWidgets('a double tap zooms in and keeps the tapped point under the finger', (WidgetTester tester) async {
    final MapCanvasState state = await pumpMap(tester);
    final double before = state.view.scale;
    final Offset tap = const Offset(300, 120);
    final Offset worldBefore = state.view.screenToWorld(tap);

    final Offset origin = tester.getTopLeft(find.byType(MapCanvas));
    await tester.tapAt(origin + tap);
    await tester.pump(const Duration(milliseconds: 60));
    await tester.tapAt(origin + tap);
    await tester.pump(const Duration(milliseconds: 60));
    await tester.pump(const Duration(milliseconds: 300));

    expect(state.view.scale, greaterThan(before));
    final Offset worldAfter = state.view.screenToWorld(tap);
    expect((worldAfter - worldBefore).distance, lessThan(4.0),
        reason: 'the point under the finger has to stay put while it zooms');
  });

  testWidgets('a fling keeps the map moving after the finger lifts', (WidgetTester tester) async {
    final MapCanvasState state = await pumpMap(tester);
    // zoom in first, so there is room to pan in both directions
    state.view.scale = 3;
    state.view.clampToViewport();
    await tester.pump();
    final double xBefore = state.view.x;

    final Offset start = tester.getTopLeft(find.byType(MapCanvas)) + const Offset(300, 120);
    await tester.flingFrom(start, const Offset(-160, 0), 1200);
    await tester.pump(const Duration(milliseconds: 16));
    final double xAfterGesture = state.view.x;
    await tester.pump(const Duration(milliseconds: 120));
    final double xAfterCoast = state.view.x;

    expect(xAfterGesture, lessThan(xBefore), reason: 'the drag itself moves the map');
    expect(xAfterCoast, lessThan(xAfterGesture),
        reason: 'the map keeps sliding after the finger is off it');
  });

  testWidgets('the view stays inside its zoom limits', (WidgetTester tester) async {
    final MapCanvasState state = await pumpMap(tester);
    state.view.scale = state.view.minScale;
    state.view.clampToViewport();
    await tester.pump();
    expect(state.view.scale, greaterThanOrEqualTo(state.view.minScale));
    expect(state.view.scale, lessThanOrEqualTo(MapViewport.maxScale));
  });
}
