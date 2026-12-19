// Two frames of the same pinch: one with the fingers still down, one the instant
// they lift. Rendered from the app's painter at the phone's size.
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/map/map_format.dart';
import 'package:imperium/src/map/map_painter.dart';
import 'package:imperium/src/map/map_style.dart';
import 'package:imperium/src/map/map_view.dart';
import 'package:imperium/src/map/palette.dart';
import 'package:imperium/src/map/province_map.dart';
import 'package:imperium/src/map/sea_zones.dart';

import 'golden_test.dart' show loadArabicFont;

void main() {
  test('mid-pinch and released', () async {
    await loadArabicFont();
    SeaZoneShapes.loadFromJson(
        File('assets/maps/sea-zones.json').readAsStringSync());
    final ProvinceMap map =
        MapFormat.read(File('assets/maps/world-2026.gsmap').readAsBytesSync());
    final MapPalette palette = MapPalette(map);
    final ProvincePathCache paths = ProvincePathCache(map)..warmAll();
    final CountryOutlineCache outlines = CountryOutlineCache(map);
    final MapStyle style = MapStyle.highContrast(map, latin: true);
    final MapLabelCache labels = MapLabelCache();
    const Size size = Size(1600, 720);

    MapViewport viewAt(double zoom) => MapViewport()
      ..viewport = size
      ..scale = zoom
      ..centreOn(const Offset(
          MapViewport.mapWidth * 0.52, MapViewport.mapHeight * 0.42));

    Future<void> shoot(String name, {required bool gesturing}) async {
      final MapBackdropCache cache = MapBackdropCache();
      for (int i = 0; i < 2; i++) {
        final ui.PictureRecorder recorder = ui.PictureRecorder();
        final Canvas canvas = Canvas(recorder);
        MapPainter(
          map: map,
          palette: palette,
          view: viewAt(1.9),
          rasterBase: null,
          selectedProvince: -1,
          pathOf: paths.pathOf,
          outlines: outlines,
          labels: labels,
          style: style,
          backdropCache: cache,
          devicePixelRatio: 2,
          seas: SeaZoneShapes.loaded,
          selectedSea: -1,
          gesturing: gesturing,
        ).paint(canvas, size);
        final ui.Picture picture = recorder.endRecording();
        if (i == 1) {
          final ui.Image image = await picture.toImage(1600, 720);
          final ByteData? png =
              await image.toByteData(format: ui.ImageByteFormat.png);
          image.dispose();
          File(name).writeAsBytesSync(png!.buffer.asUint8List());
        }
        picture.dispose();
      }
    }

    await shoot('/downloads/pinch_mid.png', gesturing: true);
    await shoot('/downloads/pinch_after.png', gesturing: false);
  });
}
