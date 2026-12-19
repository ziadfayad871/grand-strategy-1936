// How long one map frame costs to build, with and without the cached fills.
// Run on its own: flutter test test/map_paint_benchmark_test.dart
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/map/hit_test.dart';
import 'package:imperium/src/map/map_painter.dart';
import 'package:imperium/src/map/map_style.dart';
import 'package:imperium/src/map/map_view.dart';
import 'package:imperium/src/map/palette.dart';
import 'package:imperium/src/map/province_map.dart';
import 'package:imperium/src/map/map_format.dart';

void main() {
  test('one frame of the map, cached and uncached', () {
    final ProvinceMap map = MapFormat.read(File('assets/maps/world-2026.gsmap').readAsBytesSync());
    final MapPalette palette = MapPalette(map);
    final ProvincePathCache paths = ProvincePathCache(map)..warmAll();
    final CountryOutlineCache outlines = CountryOutlineCache(map);
    final MapStyle style = MapStyle.highContrast(map, latin: true);
    final MapLabelCache labels = MapLabelCache();
    final MapBackdropCache backdrop = MapBackdropCache();
    final MapViewport view = MapViewport()
      ..viewport = const Size(800, 360)
      ..centreOn(const Offset(MapViewport.mapWidth / 2, MapViewport.mapHeight / 2));

    MapPainter painter({MapBackdropCache? cache, bool noLabels = false, bool noBorders = false}) => MapPainter(
          map: map,
          palette: palette,
          view: view,
          rasterBase: null,
          selectedProvince: -1,
          owners: null,
          controllers: null,
          pathOf: paths.pathOf,
          outlines: noBorders ? null : outlines,
          labels: noLabels ? null : labels,
          style: style,
          backdropCache: cache,
          devicePixelRatio: 3,
        );

    double frameMs({MapBackdropCache? cache}) {
      final ui.PictureRecorder recorder = ui.PictureRecorder();
      final Canvas canvas = Canvas(recorder);
      painter(cache: cache).paint(canvas, const Size(800, 360));
      final ui.Picture picture = recorder.endRecording();
      picture.dispose();
      return 0;
    }

    // warm every path and the label painters
    frameMs();

    double average({MapBackdropCache? cache, int runs = 20}) {
      final Stopwatch watch = Stopwatch()..start();
      for (int i = 0; i < runs; i++) {
        frameMs(cache: cache);
      }
      watch.stop();
      return watch.elapsedMicroseconds / 1000.0 / runs;
    }

    for (final double scale in <double>[view.fitScale, 6]) {
      view.scale = scale;
      backdrop.dispose();
      double part({bool noLabels = false, bool noBorders = false, int runs = 10}) {
        final Stopwatch w = Stopwatch()..start();
        for (int i = 0; i < runs; i++) {
          final ui.PictureRecorder r = ui.PictureRecorder();
          painter(noLabels: noLabels, noBorders: noBorders).paint(Canvas(r), const Size(800, 360));
          r.endRecording().dispose();
        }
        return w.elapsedMicroseconds / 1000.0 / runs;
      }
      debugPrint('  scale ${scale.toStringAsFixed(2)} all ${part().toStringAsFixed(2)} · '
          'no labels ${part(noLabels: true).toStringAsFixed(2)} · '
          'no borders ${part(noBorders: true).toStringAsFixed(2)} · '
          'neither ${part(noLabels: true, noBorders: true).toStringAsFixed(2)}');
    }
    for (final double scale in <double>[view.fitScale, 6, 18, 60]) {
      view.scale = scale;
      backdrop.dispose();
      final double uncached = average();
      final Stopwatch record = Stopwatch()..start();
      frameMs(cache: backdrop); // the frame that draws the image
      record.stop();
      final double cached = average(cache: backdrop);
      debugPrint('scale ${scale.toStringAsFixed(2)}: '
          'uncached ${uncached.toStringAsFixed(2)} ms · '
          'cached ${cached.toStringAsFixed(2)} ms · '
          'recording ${record.elapsedMicroseconds / 1000.0} ms');
    }
    expect(backdrop.builds, greaterThan(0));
  });
}
