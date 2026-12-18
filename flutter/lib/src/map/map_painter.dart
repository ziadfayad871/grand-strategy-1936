import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'hit_test.dart';
import 'map_view.dart';
import 'palette.dart';
import 'province_definition.dart';
import 'province_map.dart';

/// Builds the raster base (2048 x 1024) once from the same geometry. Used
/// below scale 1.9 for speed; above it the vector pass keeps borders crisp.
Future<ui.Image> buildRasterBase(ProvinceMap map, MapPalette palette) async {
  final ui.PictureRecorder recorder = ui.PictureRecorder();
  final Canvas canvas = Canvas(recorder);
  final Paint fill = Paint()..style = PaintingStyle.fill;
  final Paint line = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 0.8
    ..color = const Color(0x66161C24);

  canvas.drawRect(
    const Rect.fromLTWH(0, 0, MapViewport.mapWidth, MapViewport.mapHeight),
    Paint()..color = const Color(MapPalette.seaColor),
  );

  for (final ProvinceDefinition province in map.provinces) {
    final Path path = buildProvincePath(map, province);
    fill.color = Color(palette.colorForOwner(province.nationId));
    canvas.drawPath(path, fill);
    canvas.drawPath(path, line);
  }
  final ui.Picture picture = recorder.endRecording();
  return picture.toImage(MapViewport.mapWidth.toInt(), MapViewport.mapHeight.toInt());
}

/// Builds one province's rings as a Path in map space (2048 x 1024).
Path buildProvincePath(ProvinceMap map, ProvinceDefinition province) {
  final Path path = Path();
  final double spanLon = map.maxLon - map.minLon;
  final double spanLat = map.maxLat - map.minLat;
  for (int r = 0; r < province.ringStart.length; r++) {
    final int start = province.ringStart[r] * 2;
    final int count = province.ringLength[r];
    for (int k = 0; k < count; k++) {
      final double x = (province.points[start + k * 2] - map.minLon) / spanLon * MapViewport.mapWidth;
      final double y = (map.maxLat - province.points[start + k * 2 + 1]) / spanLat * MapViewport.mapHeight;
      if (k == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    path.close();
  }
  return path;
}

/// Path cache: built lazily, kept for the life of the map.
class ProvincePathCache {
  final ProvinceMap map;
  final Map<int, Path> _cache = <int, Path>{};

  ProvincePathCache(this.map);

  Path pathOf(int index) => _cache[index] ??= buildProvincePath(map, map.provinces[index]);

  void warmAll() {
    for (int i = 0; i < map.provinces.length; i++) {
      pathOf(i);
    }
  }
}

/// The map painter: raster base below scale 1.9, cached vector paths above.
/// Hairlines are one logical pixel at every zoom (1 / scale in map units),
/// drawn in ink, never a colour derived from the nation.
class MapPainter extends CustomPainter {
  final ProvinceMap map;
  final MapPalette palette;
  final MapViewport view;
  final ui.Image? rasterBase;
  final int selectedProvince;
  final List<int>? owners;
  final List<int>? controllers;
  final List<ArmyToken> armyTokens;
  final Path Function(int index) pathOf;

  MapPainter({
    required this.map,
    required this.palette,
    required this.view,
    required this.rasterBase,
    required this.selectedProvince,
    required this.pathOf,
    this.owners,
    this.controllers,
    this.armyTokens = const <ArmyToken>[],
  });

  int _ownerOf(int i) => owners != null ? owners![i] : map.provinces[i].nationId;
  int _controllerOf(int i, int owner) => controllers != null ? controllers![i] : owner;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(MapPalette.seaColor));

    final double scale = view.scale;
    final bool vector = scale > MapViewport.vectorThreshold;

    if (!vector) {
      final ui.Image? base = rasterBase;
      if (base != null) {
        final Paint paint = Paint()..filterQuality = FilterQuality.low;
        canvas.drawImageRect(
          base,
          const Rect.fromLTWH(0, 0, MapViewport.mapWidth, MapViewport.mapHeight),
          Rect.fromLTWH(view.x, view.y, MapViewport.mapWidth * scale, MapViewport.mapHeight * scale),
          paint,
        );
      }
    } else {
      _paintVectors(canvas, size);
    }
    _paintSelection(canvas, scale);
    _paintArmies(canvas, scale);
  }

  /// Army markers: a dot per army at the point the engine says it stands on, in
  /// the colour of the nation that owns it, one screen size at every zoom.
  void _paintArmies(Canvas canvas, double scale) {
    if (armyTokens.isEmpty) return;
    final Paint fill = Paint()..style = PaintingStyle.fill;
    final Paint ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5 / scale
      ..color = const Color(0xCC1A1712);
    canvas.save();
    canvas.translate(view.x, view.y);
    canvas.scale(scale);
    for (final ArmyToken token in armyTokens) {
      final double radius = 5 / scale;
      fill.color = Color(palette.colorForOwner(token.nation));
      canvas.drawCircle(token.worldPoint, radius, fill);
      canvas.drawCircle(token.worldPoint, radius, ring);
    }
    canvas.restore();
  }

  void _paintVectors(Canvas canvas, Size size) {
    final double scale = view.scale;
    final double left = -view.x / scale;
    final double top = -view.y / scale;
    final double right = left + size.width / scale;
    final double bottom = top + size.height / scale;
    final double spanLon = map.maxLon - map.minLon;
    final double spanLat = map.maxLat - map.minLat;

    final Paint fill = Paint()..style = PaintingStyle.fill;
    final Paint border = Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round;
    final Paint hairline = Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = 1 / scale
      ..color = const Color(MapPalette.hairlineInk);

    canvas.save();
    canvas.translate(view.x, view.y);
    canvas.scale(scale);

    for (int i = 0; i < map.provinces.length; i++) {
      final ProvinceDefinition province = map.provinces[i];
      // cull by province bounding box before touching a path
      final double px0 = (province.minLon - map.minLon) / spanLon * MapViewport.mapWidth;
      final double px1 = (province.maxLon - map.minLon) / spanLon * MapViewport.mapWidth;
      final double py0 = (map.maxLat - province.maxLat) / spanLat * MapViewport.mapHeight;
      final double py1 = (map.maxLat - province.minLat) / spanLat * MapViewport.mapHeight;
      if (px1 < left || px0 > right || py1 < top || py0 > bottom) continue;
      // a province smaller than a few screen pixels shows no detail worth a
      // vector pass; the raster underneath already carries its colour
      if ((px1 - px0) * scale < 5 || (py1 - py0) * scale < 5) continue;

      final int owner = _ownerOf(i);
      final int controller = _controllerOf(i, owner);
      final Path path = pathOf(i);
      fill.color = Color(palette.colorForOwner(owner));
      canvas.drawPath(path, fill);
      final double borderWidth = 0.9 / scale < 0.35 ? 0.35 : 0.9 / scale;
      border
        ..strokeWidth = borderWidth
        ..color = Color(owner == 0 ? 0x3838342A : palette.nationBorder[owner]);
      canvas.drawPath(path, border);
      canvas.drawPath(path, hairline);
      if (controller != owner && controller > 0) {
        fill.color = Color(palette.nationColor[controller]).withValues(alpha: 0.35);
        canvas.drawPath(path, fill);
      }
    }
    canvas.restore();
  }

  void _paintSelection(Canvas canvas, double scale) {
    if (selectedProvince < 0 || selectedProvince >= map.provinces.length) return;
    final Path path = pathOf(selectedProvince);
    canvas.save();
    canvas.translate(view.x, view.y);
    canvas.scale(scale);
    final double width = scale > MapViewport.vectorThreshold ? 3 / scale : 4 / scale;
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = width
        ..color = const Color(MapPalette.selectionColor),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant MapPainter oldDelegate) {
    return oldDelegate.view.scale != view.scale ||
        oldDelegate.view.x != view.x ||
        oldDelegate.view.y != view.y ||
        oldDelegate.selectedProvince != selectedProvince ||
        oldDelegate.rasterBase != rasterBase ||
        oldDelegate.owners != owners ||
        oldDelegate.controllers != controllers;
  }
}
