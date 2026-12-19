// What a frame costs with the sea layer on, at the size and zoom of the phone.
// This measures the work the app does on the CPU to build a frame (paths,
// labels, fills). The GPU pass on a real handset is not part of a host test, so
// the number here is a floor, not the phone's frame time.
//
//   flutter test test/sea_perf_benchmark_test.dart
import 'dart:io';
import 'dart:math' as math;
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

void main() {
  test('a world-zoom frame with and without the sea layer', () {
    SeaZoneShapes.loadFromJson(
        File('assets/maps/sea-zones.json').readAsStringSync());
    final String mapPath =
        Platform.environment['AOC_MAP'] ?? 'assets/maps/world-2026.gsmap';
    final ProvinceMap map = MapFormat.read(File(mapPath).readAsBytesSync());
    stdout.writeln('map: $mapPath, ${map.provinces.length} provinces');
    final MapPalette palette = MapPalette(map);
    final ProvincePathCache paths = ProvincePathCache(map)..warmAll();
    final CountryOutlineCache outlines = CountryOutlineCache(map);
    final MapStyle style = MapStyle.highContrast(map, latin: true);
    final MapLabelCache labels = MapLabelCache();
    final MapBackdropCache backdrop = MapBackdropCache();
    const Size size = Size(1600, 720);

    MapViewport worldView() => MapViewport()
      ..viewport = size
      ..centreOn(const Offset(MapViewport.mapWidth / 2, MapViewport.mapHeight / 2));

    void record(MapViewport view,
        {required bool seas, bool gesturing = false, bool labelsOn = true}) {
      final ui.PictureRecorder recorder = ui.PictureRecorder();
      final Canvas canvas = Canvas(recorder);
      MapPainter(
        map: map,
        palette: palette,
        view: view,
        rasterBase: null,
        selectedProvince: -1,
        pathOf: paths.pathOf,
        outlines: outlines,
        labels: labelsOn ? labels : null,
        style: style,
        backdropCache: backdrop,
        devicePixelRatio: 2,
        seas: seas ? SeaZoneShapes.loaded : null,
        selectedSea: -1,
        gesturing: gesturing,
      ).paint(canvas, size);
      recorder.endRecording().dispose();
    }

    double average(MapViewport Function(int i) viewAt,
        {required bool seas, bool gesturing = false, bool labelsOn = true, int runs = 30}) {
      record(viewAt(0), seas: seas, gesturing: gesturing, labelsOn: labelsOn);
      final Stopwatch watch = Stopwatch()..start();
      for (int i = 0; i < runs; i++) {
        record(viewAt(i), seas: seas, gesturing: gesturing, labelsOn: labelsOn);
      }
      watch.stop();
      return watch.elapsedMicroseconds / 1000 / runs;
    }

    final MapViewport world = worldView();

    // the three numbers a pinch is made of: a frame that reuses the cached
    // ground, a frame that redraws it at full resolution, and a frame that
    // redraws it coarser because the fingers are still down
    double reuseCost() {
      record(world, seas: true);
      final Stopwatch watch = Stopwatch()..start();
      for (int i = 0; i < 40; i++) {
        record(world, seas: true);
      }
      watch.stop();
      return watch.elapsedMicroseconds / 1000 / 40;
    }

    final double reuse = reuseCost();

    int zoomRebuilds({required bool gesturing}) {
      final MapBackdropCache cache = MapBackdropCache();
      void frame(int i) {
        final MapViewport v = worldView();
        v.scale = v.scale * math.pow(1.03, i + 1).toDouble();
        v.clampToViewport();
        final ui.PictureRecorder recorder = ui.PictureRecorder();
        final Canvas canvas = Canvas(recorder);
        MapPainter(
          map: map,
          palette: palette,
          view: v,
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
        recorder.endRecording().dispose();
      }

      frame(0);
      final int before = cache.builds;
      for (int i = 1; i <= 30; i++) {
        frame(i);
      }
      return cache.builds - before;
    }

    stdout.writeln(
        '  cache redraws over 30 pinch frames: normal ${zoomRebuilds(gesturing: false)}, pinching ${zoomRebuilds(gesturing: true)}');

    // what one rebuild of the cached ground costs, full and coarser: the same
    // painter the app uses, on a cold cache
    double rebuildCost({required bool gesturing}) {
      final MapBackdropCache cache = MapBackdropCache();
      final MapViewport v = worldView();
      final ui.PictureRecorder recorder = ui.PictureRecorder();
      final Canvas canvas = Canvas(recorder);
      final Stopwatch watch = Stopwatch()..start();
      MapPainter(
        map: map,
        palette: palette,
        view: v,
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
      watch.stop();
      recorder.endRecording().dispose();
      return watch.elapsedMicroseconds / 1000;
    }

    double pinchAverage({required bool gesturing}) {
      final MapBackdropCache cache = MapBackdropCache();
      void frame(int i) {
        final MapViewport v = worldView();
        v.scale = v.scale * math.pow(1.03, i + 1).toDouble();
        v.clampToViewport();
        final ui.PictureRecorder recorder = ui.PictureRecorder();
        final Canvas canvas = Canvas(recorder);
        MapPainter(
          map: map,
          palette: palette,
          view: v,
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
        recorder.endRecording().dispose();
      }

      frame(0);
      final Stopwatch watch = Stopwatch()..start();
      for (int i = 1; i <= 30; i++) {
        frame(i);
      }
      watch.stop();
      return watch.elapsedMicroseconds / 1000 / 30;
    }

    MapPainter.debugTimings = true;
    {
      final MapViewport v = worldView();
      v.scale = v.scale * 1.6;
      v.clampToViewport();
      record(v, seas: true, gesturing: true);
      stdout.writeln('  --- stages of one mid-pinch frame ---');
      record(v, seas: true, gesturing: true);
    }
    MapPainter.debugTimings = false;

    stdout.writeln('  30-frame pinch, average per frame: before-style ${pinchAverage(gesturing: false).toStringAsFixed(1)} ms, with the fix ${pinchAverage(gesturing: true).toStringAsFixed(1)} ms');


    stdout.writeln('1600x720, world zoom, ${map.provinces.length} provinces, sea layer on:');
    stdout.writeln('  frame that reuses the cached ground: ${reuse.toStringAsFixed(2)} ms');
    stdout.writeln('  frame that redraws it, full resolution: ${rebuildCost(gesturing: false).toStringAsFixed(0)} ms');
    stdout.writeln('  frame that redraws it, coarser during a pinch: ${rebuildCost(gesturing: true).toStringAsFixed(0)} ms');
    expect(reuse, greaterThan(0));
  });
}
