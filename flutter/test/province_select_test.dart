// Selecting governorates: the full 2026 map is loaded and a tap picks the
// province under the finger at every zoom, including the whole-world view.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/assets/game_assets.dart';
import 'package:imperium/src/map/map_canvas.dart';
import 'package:imperium/src/map/palette.dart';
import 'package:imperium/src/map/province_map.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the 2026 map carries all 27 Egyptian governorates', () async {
    final ProvinceMap map = await GameAssets.loadMap('2026');
    final List<String> egypt = <String>[];
    for (final p in map.provinces) {
      if (p.nationId > 0 && map.nations[p.nationId].name == 'Egypt') egypt.add(p.name);
    }
    expect(egypt.length, 27);
    for (final String name in <String>['Cairo', 'Damietta', 'Port Said', 'Giza', 'Luxor', 'Aswan', 'Alexandria']) {
      expect(egypt, contains(name));
    }
    expect(map.provinces.length, greaterThan(4500));
  });

  testWidgets('a tap selects the governorate even far away from province zoom', (WidgetTester tester) async {
    final ProvinceMap map = await tester.runAsync(() => GameAssets.loadMap('2026')) ?? (throw StateError('map'));
    int? tapped;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SizedBox(
          width: 800,
          height: 400,
          child: MapCanvas(
            map: map,
            palette: MapPalette(map),
            onProvinceTap: (int id) => tapped = id,
            onCountryTap: (int nation, int province) => tapped = -100 - nation,
          ),
        ),
      ),
    ));
    await tester.pump();
    final MapCanvasState state = tester.state<MapCanvasState>(find.byType(MapCanvas));
    int indexOf(String name) => map.provinces.indexWhere((p) => p.name == name);

    Future<void> tapProvince(int id) async {
      final Offset world = state.view.project(map.provinces[id].centerLon, map.provinces[id].centerLat, map);
      tapped = null;
      await tester.tapAt(state.view.worldToScreen(world));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();
    }

    // Whole-world zoom: the old rule sent every tap here to the country card
    // instead of the province. Big governorates must still be picked directly.
    state.setState(() {
      state.view.scale = 0.5;
      state.view.centreOn(state.view.project(31.0, 27.0, map));
      state.view.clampToViewport();
    });
    await tester.pump();
    for (final String name in <String>['New Valley', 'Matrouh', 'Red Sea', 'Aswan', 'Al Sharqia', 'Cairo']) {
      final int id = indexOf(name);
      await tapProvince(id);
      expect(tapped, id, reason: 'tap on $name at world zoom');
      expect(state.selectedProvince, id, reason: 'selection highlight on $name');
    }

    // Province zoom: every one of the 27 governorates is selectable.
    state.setState(() {
      state.view.scale = 4.5;
      state.view.centreOn(state.view.project(30.5, 27.2, map));
      state.view.clampToViewport();
    });
    await tester.pump();
    final List<String> missed = <String>[];
    for (final p in map.provinces) {
      if (p.nationId <= 0 || map.nations[p.nationId].name != 'Egypt') continue;
      await tapProvince(map.provinces.indexOf(p));
      if (tapped != map.provinces.indexOf(p)) missed.add('${p.name}->${tapped == null ? "none" : map.provinces[tapped!].name}');
    }
    expect(missed, isEmpty, reason: 'all 27 governorates selectable');
  });
}
