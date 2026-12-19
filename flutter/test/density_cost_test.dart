// What a denser play map costs to draw: the province fill pass alone, at the
// phone's size and world zoom, for whatever map AOC_MAP points at.
//
//   AOC_MAP=assets/maps/world-2026.gsmap flutter test test/density_cost_test.dart
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/map/map_format.dart';
import 'package:imperium/src/map/map_painter.dart';
import 'package:imperium/src/map/map_style.dart';
import 'package:imperium/src/map/map_view.dart';
import 'package:imperium/src/map/palette.dart';
import 'package:imperium/src/map/province_map.dart';

void main() {
  test('the fill pass at world zoom', () {
    final String mapPath =
        Platform.environment['AOC_MAP'] ?? 'assets/maps/world-2026.gsmap';
    final ProvinceMap map = MapFormat.read(File(mapPath).readAsBytesSync());
    final MapPalette palette = MapPalette(map);
    final Stopwatch warm = Stopwatch()..start();
    final ProvincePathCache paths = ProvincePathCache(map)..warmAll();
    warm.stop();
    final MapStyle style = MapStyle.highContrast(map, latin: true);
    const Size size = Size(1600, 720);
    final MapViewport view = MapViewport()
      ..viewport = size
      ..centreOn(const Offset(MapViewport.mapWidth / 2, MapViewport.mapHeight / 2));

    final CountryOutlineCache outlines = CountryOutlineCache(map);
    final MapLabelCache labels = MapLabelCache();

    void frame({bool withLabels = false}) {
      final ui.PictureRecorder recorder = ui.PictureRecorder();
      final Canvas canvas = Canvas(recorder);
      MapPainter(
        map: map,
        palette: palette,
        view: view,
        rasterBase: null,
        selectedProvince: -1,
        pathOf: paths.pathOf,
        style: style,
        devicePixelRatio: 2,
        outlines: withLabels ? outlines : null,
        labels: withLabels ? labels : null,
      ).paint(canvas, size);
      recorder.endRecording().dispose();
    }

    double run({required bool withLabels}) {
      frame(withLabels: withLabels);
      final Stopwatch watch = Stopwatch()..start();
      for (int i = 0; i < 20; i++) {
        frame(withLabels: withLabels);
      }
      watch.stop();
      return watch.elapsedMicroseconds / 1000 / 20;
    }

    final double bare = run(withLabels: false);
    final double labelled = run(withLabels: true);
    stdout.writeln(
        '${map.provinces.length} provinces: paths ${warm.elapsedMilliseconds} ms, '
        'fills ${bare.toStringAsFixed(2)} ms, with names ${labelled.toStringAsFixed(2)} ms');
    expect(map.provinces.length, greaterThan(0));
  });
}
