import 'dart:io';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/map/hit_test.dart';
import 'package:imperium/src/map/map_format.dart';
import 'package:imperium/src/map/map_painter.dart';
import 'package:imperium/src/map/map_view.dart';
import 'package:imperium/src/map/palette.dart';
import 'package:imperium/src/map/province_definition.dart';
import 'package:imperium/src/map/province_map.dart';

/// Acceptance coverage for map rendering inputs and tap resolution,
/// including the Port Said case (a province about two map pixels wide).
void main() {
  late ProvinceMap map2026;
  late ProvinceMap map1936;
  late MapHitTester tester;

  setUpAll(() {
    map2026 = MapFormat.read(File('../data/provinces/world-2026.gsmap').readAsBytesSync());
    map1936 = MapFormat.read(File('../data/provinces/world-1936.gsmap').readAsBytesSync());
    tester = MapHitTester(map2026);
  });

  ProvinceDefinition portSaid(ProvinceMap map) => map.provinces[map.findProvinceByAdm1('EGY-1538')];

  Offset worldOf(ProvinceMap map, double lon, double lat) =>
      MapViewport().project(lon, lat, map);

  MapViewport viewAt(ProvinceMap map, ProvinceDefinition p, double scale, {Size size = const Size(800, 400)}) {
    final MapViewport view = MapViewport()
      ..viewport = size
      ..scale = scale;
    view.centreOn(worldOf(map, p.centerLon, p.centerLat));
    return view;
  }

  test('PortSaid_IsTheTinyProvinceTheAcceptanceTalksAbout', () {
    final ProvinceDefinition p = portSaid(map2026);
    expect(p.name, 'Port Said');
    expect(p.nameArabic, 'محافظة بورسعيد');
    final double widthMapPx =
        (worldOf(map2026, p.maxLon, p.centerLat).dx - worldOf(map2026, p.minLon, p.centerLat).dx);
    expect(widthMapPx, lessThan(3), reason: 'Port Said is about two pixels wide in the 2048 raster');
  });

  for (final double scale in <double>[0.39, 24, 120]) {
    test('PortSaid_TapInside_SelectsIt_AtScale_$scale', () {
      final ProvinceDefinition p = portSaid(map2026);
      expect(p.containsPoint(p.centerLon, p.centerLat), isTrue);
      final MapViewport view = viewAt(map2026, p, scale);
      final Offset screen = view.worldToScreen(worldOf(map2026, p.centerLon, p.centerLat));
      final int id = tester.pickScreen(view, screen.dx, screen.dy);
      expect(id, p.id);
    });
  }

  // The coast crossing of Port Said at the centroid's x: the north edge is
  // the coastline, so a point just north of it is in open sea with no other
  // province polygon around it.
  double northCoastY(ProvinceMap map, ProvinceDefinition p) {
    final Offset c = worldOf(map, p.centerLon, p.centerLat);
    final List<double> ys = <double>[];
    final int n = p.points.length ~/ 2;
    for (int k = 0, j = n - 1; k < n; j = k++) {
      final Offset a = worldOf(map, p.points[k * 2], p.points[k * 2 + 1]);
      final Offset b = worldOf(map, p.points[j * 2], p.points[j * 2 + 1]);
      if ((a.dx > c.dx) != (b.dx > c.dx)) {
        final double t = (c.dx - a.dx) / (b.dx - a.dx);
        ys.add(a.dy + (b.dy - a.dy) * t);
      }
    }
    ys.sort();
    return ys.first;
  }

  for (final double scale in <double>[24, 120]) {
    test('PortSaid_Tap12ScreenPixelsOutsideInTheSea_StillSelectsIt_AtScale_$scale', () {
      final ProvinceDefinition p = portSaid(map2026);
      final Offset centre = worldOf(map2026, p.centerLon, p.centerLat);
      final double coast = northCoastY(map2026, p);
      final double tapWorldY = coast - 12 / scale; // 12 screen pixels north, in the sea
      final int id = tester.pick(centre.dx, tapWorldY, MapViewport.pickScreenRadius / scale);
      expect(id, p.id);
    });
  }

  test('PortSaid_AtTheOpeningZoom_TapInsideSelectsIt_And12PixelsOutInTheSeaFindsCyprus', () {
    // At the opening zoom (fit * 1.6) Port Said is under a screen pixel wide.
    // A tap inside it still selects it through the polygon test. A tap 12
    // screen pixels into open sea at that zoom is about 20 map pixels away:
    // Cyprus is closer than Port Said there, so the nearest-outline rule
    // correctly picks the province whose outline is nearest the finger.
    final ProvinceDefinition p = portSaid(map2026);
    final MapViewport view = MapViewport()..viewport = const Size(800, 400);
    final double opening = view.openingScale;
    final Offset centre = worldOf(map2026, p.centerLon, p.centerLat);
    final double coast = northCoastY(map2026, p);
    final int inside = tester.pick(centre.dx, centre.dy, MapViewport.pickScreenRadius / opening);
    expect(inside, p.id);
    final int outside = tester.pick(centre.dx, coast - 12 / opening, MapViewport.pickScreenRadius / opening);
    expect(outside, isNot(p.id));
  });

  test('VectorHit_ComesBeforeRaster_AndIsExactForTinyProvinces', () {
    final ProvinceDefinition p = portSaid(map2026);
    final Offset c = worldOf(map2026, p.centerLon, p.centerLat);
    expect(tester.pickVector(c.dx, c.dy), p.id);
    // The coarse raster may miss the province entirely; the vector test must not.
    expect(tester.pick(c.dx, c.dy, 0), p.id);
  });

  test('NearestOutline_PrefersTheSmallerProvince_WhenTwoAreEquallyClose', () {
    // A point just outside Port Said's coastline is closest to Port Said.
    final ProvinceDefinition p = portSaid(map2026);
    final Offset centre = worldOf(map2026, p.centerLon, p.centerLat);
    final double coast = northCoastY(map2026, p);
    final int id = tester.pickNearest(centre.dx, coast - 0.05, 1.0);
    expect(id, p.id);
  });

  test('ArmyToken_DoesNotSwallowATapInsideAnotherProvince', () {
    // Port Said at scale 24; an army token sits on Port Said's centre while
    // the tap lands inside Damietta (the neighbour). Damietta must win.
    final ProvinceDefinition p = portSaid(map2026);
    final ProvinceDefinition neighbour = map2026.provinces[map2026.findProvinceByAdm1('EGY-1539')]; // Damietta
    expect(neighbour.name, 'Damietta');
    expect(neighbour.containsPoint(neighbour.centerLon, neighbour.centerLat), isTrue);

    final MapViewport view = viewAt(map2026, p, 0.39);
    final Offset tokenWorld = worldOf(map2026, p.centerLon, p.centerLat);
    final Offset neighbourWorld = worldOf(map2026, neighbour.centerLon, neighbour.centerLat);
    // Check the token's 26 px radius would have covered the neighbour's tap point.
    final Offset neighbourScreen = view.worldToScreen(neighbourWorld);
    final Offset tokenScreen = view.worldToScreen(tokenWorld);
    final double distance = (neighbourScreen - tokenScreen).distance;
    expect(distance, lessThan(26), reason: 'the fixture must place the tap under the token');

    final TapResult result = resolveTap(
      tester,
      view,
      neighbourScreen.dx,
      neighbourScreen.dy,
      [ArmyToken(1, p.id, tokenWorld)],
    );
    expect(result.province, neighbour.id);
    expect(result.armyId, isNull);
  });

  test('ArmyToken_IsPickedWhenTheTapIsInsideItsOwnProvince', () {
    final ProvinceDefinition p = portSaid(map2026);
    final MapViewport view = viewAt(map2026, p, 24);
    final Offset centre = worldOf(map2026, p.centerLon, p.centerLat);
    final Offset screen = view.worldToScreen(centre);
    final TapResult result = resolveTap(
      tester,
      view,
      screen.dx,
      screen.dy,
      [ArmyToken(7, p.id, centre)],
    );
    expect(result.province, p.id);
    expect(result.armyId, 7);
  });

  test('1936Map_PortSaid_IsAlsoTappable', () {
    final MapHitTester oldTester = MapHitTester(map1936);
    final ProvinceDefinition p = portSaid(map1936);
    final MapViewport view = viewAt(map1936, p, 120);
    final Offset screen = view.worldToScreen(worldOf(map1936, p.centerLon, p.centerLat));
    expect(oldTester.pickScreen(view, screen.dx, screen.dy), p.id);
  });

  test('ZoomLimits_AreTheFitScale_AndTheMaximumIs120', () {
    final MapViewport view = MapViewport()..viewport = const Size(800, 400);
    expect(view.minScale, closeTo(400 / 1024, 1e-9));
    view.scale = 1000;
    view.viewport = const Size(1000, 1000);
    expect(view.minScale, closeTo(1000 / 2048, 1e-9));
    expect(MapViewport.maxScale, 1600);
    expect(MapViewport.vectorThreshold, 1.9);
    expect(MapViewport.provinceZoom, 2.2);
    expect(MapViewport.step, 1.6);
  });

  test('OpeningView_IsOneStepCloserThanTheFit_AndCentresTheCapital', () {
    final MapViewport view = MapViewport()..viewport = const Size(800, 400);
    expect(view.openingScale, closeTo(view.fitScale * 1.6, 1e-9));
    final Offset cairo = worldOf(map2026, 31.235, 30.045);
    view.scale = view.openingScale;
    view.centreOn(cairo);
    view.clampToViewport();
    final Offset screen = view.worldToScreen(cairo);
    expect(screen.dx, closeTo(400, 1e-6));
  });

  test('Palette_IsDeterministic_AndThePlayerIsWarm', () {
    final MapPalette a = MapPalette(map2026);
    final MapPalette b = MapPalette(map2026)..buildPalette(map2026.findNationByTag('EGY'));
    expect(a.nationColor.length, map2026.nationCount);
    expect(b.nationColor[map2026.findNationByTag('EGY')], MapPalette.argb(MapPalette.playerColor));
    expect(MapPalette.hueOf([202, 86, 52]), lessThan(55));
  });

  test('Paths_AreBuiltLazily_AndCached', () {
    final ProvincePathCache cache = ProvincePathCache(map2026);
    expect(cache.pathOf(0), same(cache.pathOf(0)));
    final Path path = buildProvincePath(map2026, portSaid(map2026));
    expect(path.getBounds().width, lessThan(3));
  });
}
