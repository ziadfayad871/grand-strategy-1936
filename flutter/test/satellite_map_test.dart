// The satellite map pipeline: tile math, tile selection, the cache, the layer
// switches and the real solar terminator. No network is used here.
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/assets/game_assets.dart';
import 'package:imperium/src/core/game_time.dart';
import 'package:imperium/src/map/day_night.dart';
import 'package:imperium/src/map/map_layers.dart';
import 'package:imperium/src/map/map_view.dart';
import 'package:imperium/src/map/province_map.dart';
import 'package:imperium/src/map/satellite_tiles.dart';

ui.Image tinyImage() {
  final ui.PictureRecorder recorder = ui.PictureRecorder();
  final Canvas canvas = Canvas(recorder);
  canvas.drawRect(const Rect.fromLTWH(0, 0, 2, 2), Paint()..color = const Color(0xFF336699));
  return recorder.endRecording().toImageSync(2, 2);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('tile math', () {
    test('longitude and tile x round-trip at every zoom', () {
      for (final int z in <int>[0, 3, 8, 14, 19]) {
        for (final double lon in <double>[-180, -73.9, 0, 31.235, 139.7, 179.9]) {
          final double x = TileMath.lonToTileX(lon, z);
          final double back = TileMath.tileXToLon(x, z);
          expect(back, closeTo(lon, 1e-6));
        }
      }
    });

    test('latitude and tile y round-trip inside the Mercator band', () {
      for (final int z in <int>[0, 4, 10, 16]) {
        for (final double lat in <double>[-80, -30, 0, 30.045, 60, 80]) {
          final double y = TileMath.latToTileY(lat, z);
          final double back = TileMath.tileYToLat(y, z);
          expect(back, closeTo(lat, 1e-6));
        }
      }
    });

    test('Cairo and the Suez Canal fall in the expected tiles', () {
      // Cairo 31.235 E, 30.045 N at z10
      final int cx = TileMath.lonToTileX(31.235, 10).floor();
      final int cy = TileMath.latToTileY(30.045, 10).floor();
      expect(cx, 600);
      expect(cy, 422);
      // Port Said 32.30 E, 31.26 N is just east and north of Cairo's tile row
      expect(TileMath.lonToTileX(32.30, 10).floor(), 603);
      expect(TileMath.latToTileY(31.26, 10).floor(), 418);
      // the tile centre of z0 is the equator and the prime meridian
      expect(TileMath.tileXToLon(0.5, 0), closeTo(0, 1e-9));
      expect(TileMath.tileYToLat(0.5, 0), closeTo(0, 1e-9));
    });

    test('zoom follows the camera scale and the quality setting', () {
      expect(TileMath.zoomForScale(1.0, MapQuality.medium), 3); // world
      expect(TileMath.zoomForScale(2.0, MapQuality.medium), 4);
      expect(TileMath.zoomForScale(8.0, MapQuality.medium), 6);
      expect(TileMath.zoomForScale(64.0, MapQuality.medium), 9);
      expect(TileMath.zoomForScale(512.0, MapQuality.medium), 12);
      expect(TileMath.zoomForScale(1600.0, MapQuality.medium), 13);
      expect(TileMath.zoomForScale(1.0, MapQuality.low), lessThan(TileMath.zoomForScale(1.0, MapQuality.medium)));
      expect(TileMath.zoomForScale(1.0, MapQuality.high), greaterThan(TileMath.zoomForScale(1.0, MapQuality.medium)));
    });

    test('the visible range covers the whole world at low zoom and is bounded', () {
      final TileRange world = TileRange.forBounds(
        z: 2,
        minLon: -180,
        maxLon: 180,
        minLat: -85,
        maxLat: 85,
      );
      expect(world.columns, 4);
      expect(world.rows, 4);
      expect(world.count, 16);

      final TileRange egypt = TileRange.forBounds(
        z: 10,
        minLon: 31.0,
        maxLon: 32.5,
        minLat: 30.0,
        maxLat: 31.5,
        margin: 1,
      );
      expect(egypt.count, greaterThan(0));
      expect(egypt.count, lessThan(100));
      expect(egypt.x0, greaterThanOrEqualTo(0));
      expect(egypt.x1, lessThan(1 << 10));
    });

    test('provider templates fill in and stay https', () {
      for (final TileProvider p in <TileProvider>[
        TileProviders.sentinel2,
        TileProviders.esriImagery,
        TileProviders.esriHillshade,
      ]) {
        final String url = p.url(5, 10, 12);
        expect(url.startsWith('https://'), isTrue, reason: p.id);
        expect(url.contains('{'), isFalse, reason: p.id);
        expect(url.contains('5'), isTrue, reason: p.id);
        expect(p.attribution, isNotEmpty, reason: p.id);
      }
      expect(TileProviders.imageryFor(19).map((TileProvider p) => p.id), contains('esri_imagery'));
      expect(TileProviders.imageryFor(19).map((TileProvider p) => p.id), isNot(contains('sentinel2')));
      expect(TileProviders.imageryFor(10).length, 2); // Esri first, Sentinel-2 fallback
      expect(TileProviders.hillshadeFor(17), isEmpty);
      expect(TileProviders.hillshadeFor(14).single.id, 'esri_hillshade');
    });
  });

  group('tile manager', () {
    test('memory cache keeps recent tiles and evicts the oldest', () {
      final SatelliteTileManager manager = SatelliteTileManager.instance;
      manager.clearMemoryForTest();
      manager.setLimitsForTest(maxImages: 3);
      final List<ui.Image> images = <ui.Image>[];
      for (int i = 0; i < 4; i++) {
        final ui.Image image = tinyImage();
        images.add(image);
        manager.putForTest(TileKey(TileKind.imagery, 3, i, 0), image);
      }
      expect(manager.memoryCount, 3);
      expect(manager.cached(const TileKey(TileKind.imagery, 3, 0, 0)), isNull); // oldest gone
      expect(manager.cached(const TileKey(TileKind.imagery, 3, 1, 0)), isNotNull);
      // touching an old one makes it fresh again
      manager.putForTest(TileKey(TileKind.imagery, 3, 4, 0), tinyImage());
      expect(manager.cached(const TileKey(TileKind.imagery, 3, 1, 0)), isNotNull);
      manager.clearMemoryForTest();
      manager.setLimitsForTest(maxImages: 56, maxConcurrent: 5);
    });

    test('a failed fetch returns no image, does not throw, and is not retried at once', () async {
      final SatelliteTileManager manager = SatelliteTileManager.instance;
      manager.clearMemoryForTest();
      manager
        ..allowNetwork = true
        ..fetchOverride = (String url) async => throw const SocketException('offline');
      int calls = 0;
      manager.fetchOverride = (String url) async {
        calls++;
        throw const SocketException('offline');
      };
      final TileKey key = TileKey(TileKind.imagery, 17, 1, 1); // zoom 17: Esri only -> one provider
      manager.request(key);
      // let the async load finish
      for (int i = 0; i < 40 && manager.pendingCount > 0; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      expect(manager.cached(key), isNull);
      expect(calls, 2); // one retry, then give up
      manager.request(key);
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(calls, 2); // not retried inside the cooldown
      manager.clearMemoryForTest();
      manager.fetchOverride = null;
      manager.allowNetwork = false;
    });

    test('a good fetch is decoded and cached, and only one request flies', () async {
      final SatelliteTileManager manager = SatelliteTileManager.instance;
      manager.clearMemoryForTest();
      manager.clearDiskCache(); // a previous run may have cached this key
      // a real 1x1 PNG
      final List<int> png = <int>[
        0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
        0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01, 0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
        0x89, 0x00, 0x00, 0x00, 0x0D, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0xF8, 0xCF, 0xC0, 0xF0,
        0x1F, 0x00, 0x05, 0x00, 0x01, 0xFF, 0x89, 0x99, 0x3D, 0x1D, 0x00, 0x00, 0x00, 0x00, 0x49, 0x45,
        0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
      ];
      int calls = 0;
      manager
        ..allowNetwork = true
        ..fetchOverride = (String url) async {
          calls++;
          await Future<void>.delayed(const Duration(milliseconds: 5));
          return Uint8List.fromList(png);
        };
      final TileKey key = TileKey(TileKind.imagery, 15, 2, 2);
      manager.request(key);
      manager.request(key); // duplicate while in flight
      for (int i = 0; i < 60 && manager.pendingCount > 0; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      expect(manager.cached(key), isNotNull);
      expect(calls, 1);
      manager.clearMemoryForTest();
      manager.fetchOverride = null;
      manager.allowNetwork = false;
    });
  });

  group('layers and zoom levels', () {
    test('layer settings are immutable snapshots and bump the revision', () {
      const MapLayerSettings a = MapLayerSettings();
      final MapLayerSettings b = a.copyWith(satellite: false, terrain: true);
      expect(b.satellite, isFalse);
      expect(b.terrain, isTrue);
      expect(b.political, isTrue); // untouched layers keep their value
      expect(b.revision, a.revision + 1);
      expect(b == a, isFalse);
      expect(a == const MapLayerSettings(), isTrue);
    });

    test('MapLayers toggles and notifies', () {
      final MapLayers layers = MapLayers.instance;
      layers.resetForTest();
      int notified = 0;
      void listener() => notified++;
      layers.addListener(listener);
      layers.toggleDayNight();
      expect(layers.value.dayNight, isTrue);
      layers.toggleSatellite();
      expect(layers.value.satellite, isFalse);
      layers.setQuality(MapQuality.high);
      expect(layers.value.quality, MapQuality.high);
      layers.setQuality(MapQuality.high); // no change, no notification
      expect(notified, 3);
      layers.removeListener(listener);
      layers.resetForTest();
    });

    test('six zoom levels map to the camera scale', () {
      expect(ZoomLevels.indexFor(0.5), 0); // global
      expect(ZoomLevels.indexFor(3.0), 1); // continent
      expect(ZoomLevels.indexFor(10.0), 2); // country
      expect(ZoomLevels.indexFor(40.0), 3); // province
      expect(ZoomLevels.indexFor(200.0), 4); // city
      expect(ZoomLevels.indexFor(1000.0), 5); // close-up
      expect(ZoomLevels.namesEn.length, 6);
      expect(ZoomLevels.namesAr.length, 6);
      expect(ZoomLevels.nameFor(40.0, arabic: false), 'Province');
    });

    test('the scale bar picks a round length that fits', () {
      final double world = scaleBarKm(scale: 0.5, latDeg: 0);
      expect(world, greaterThanOrEqualTo(2000));
      expect(scaleBarKm(scale: 1000, latDeg: 30), lessThanOrEqualTo(1.0));
      expect(formatKm(5), '5 km');
      expect(formatKm(0.5), '500 m');
      expect(MapViewport.maxScale, greaterThanOrEqualTo(1000)); // city close-up is reachable
    });
  });

  group('day and night', () {
    test('the subsolar point moves west 15 degrees per hour', () {
      final SolarPosition nine = solarPositionAt(const GameDate(2026, 3, 21, 9));
      final SolarPosition noon = solarPositionAt(const GameDate(2026, 3, 21, 12));
      // the middle of the hour is the half hour: 12:30 UTC is 7.5 W
      expect(noon.subsolarLon, closeTo(-7.5, 0.01));
      expect(nine.subsolarLon, closeTo(37.5, 0.01));
      expect((noon.subsolarLon - nine.subsolarLon).abs(), closeTo(45, 0.01));
      // wraps into -180..180
      final SolarPosition late = solarPositionAt(const GameDate(2026, 3, 21, 23));
      expect(late.subsolarLon, lessThan(0));
      expect(late.subsolarLon, greaterThanOrEqualTo(-180));
    });

    test('Cairo has day at local noon and night at local midnight', () {
      // Cairo 31.235 E: noon UTC is 14:00 local
      final SolarPosition day = solarPositionAt(const GameDate(2026, 6, 21, 10));
      expect(isNightAt(30.045, 31.235, day), isFalse);
      expect(solarElevationSin(30.045, 31.235, day), greaterThan(0.8));
      final SolarPosition night = solarPositionAt(const GameDate(2026, 6, 21, 22));
      expect(isNightAt(30.045, 31.235, night), isTrue);
      expect(solarElevationSin(30.045, 31.235, night), lessThan(-0.5));
    });

    test('June lights the north pole and darkens the south; December is the reverse', () {
      final SolarPosition june = solarPositionAt(const GameDate(2026, 6, 21, 12));
      final SolarPosition december = solarPositionAt(const GameDate(2026, 12, 21, 12));
      for (final double lon in <double>[-150, -30, 30, 150]) {
        expect(solarElevationSin(85, lon, june), greaterThan(0));
        expect(solarElevationSin(-85, lon, june), lessThan(0));
        expect(solarElevationSin(85, lon, december), lessThan(0));
        expect(solarElevationSin(-85, lon, december), greaterThan(0));
      }
      expect(june.declination, greaterThan(0.3));
      expect(december.declination, lessThan(-0.3));
    });

    test('the night path is a closed polygon across the map width', () async {
      final ProvinceMap map = await GameAssets.loadMap('2026');
      final SolarPosition sun = solarPositionAt(const GameDate(2026, 3, 21, 12));
      final Path night = nightPath(map, sun);
      final Rect bounds = night.getBounds();
      expect(bounds.width, greaterThan(1800));
      expect(bounds.height, greaterThan(400));
      // the path is closed and non-empty
      expect(night.computeMetrics().isNotEmpty, isTrue);
      // at 12:30 UTC in March, Cairo is in daylight and Tokyo is in night
      final Offset cairo = Offset((31.235 + 180) / 360 * 2048, (90 - 30.045) / 180 * 1024);
      final Offset tokyo = Offset((139.7 + 180) / 360 * 2048, (90 - 35.7) / 180 * 1024);
      expect(night.contains(cairo), isFalse);
      expect(night.contains(tokyo), isTrue);
    });

    test('the sun follows the game clock tick', () {
      final int tick = GameTime.tickAt(2026, 6, 21, 12);
      final SolarPosition sun = solarPositionAtTick(tick);
      expect(sun.declination, greaterThan(0.3));
      expect(sun.subsolarLon, closeTo(-7.5, 0.01)); // 12:30 UTC: the sun is over 7.5 W
    });
  });
}
