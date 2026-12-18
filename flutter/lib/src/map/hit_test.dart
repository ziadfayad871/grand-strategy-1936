import 'dart:typed_data';
import 'dart:ui' show Offset;

import 'map_view.dart';
import 'province_definition.dart';
import 'province_map.dart';

/// Tap-to-province resolution. This is a pure Dart port of the rules in
/// web/map.js (pickVector, pickNearest, pick) with the bug fixed: the polygon
/// test comes first, the nearest outline within the screen-space tolerance
/// second, and a coarse ID raster only as the last fallback.
///
/// Tolerance is in map pixels (screen pixels / zoom), so the finger's slop
/// is the same size on screen at every zoom.
class MapHitTester {
  final ProvinceMap map;
  ProvinceIdRaster? _raster;

  MapHitTester(this.map);

  double _projX(double lon) => (lon - map.minLon) / (map.maxLon - map.minLon) * MapViewport.mapWidth;
  double _projY(double lat) => (map.maxLat - lat) / (map.maxLat - map.minLat) * MapViewport.mapHeight;

  /// Step 1: point-in-polygon against the province paths; the nearest
  /// centroid wins if several contain the point.
  int pickVector(double worldX, double worldY) {
    int best = -1;
    double bestDistance = double.infinity;
    final double lon = map.minLon + worldX / MapViewport.mapWidth * (map.maxLon - map.minLon);
    final double lat = map.maxLat - worldY / MapViewport.mapHeight * (map.maxLat - map.minLat);
    for (int i = 0; i < map.provinces.length; i++) {
      final ProvinceDefinition province = map.provinces[i];
      // bbox reject in map space before touching a path
      if (worldX < _projX(province.minLon) || worldX > _projX(province.maxLon)) continue;
      if (worldY < _projY(province.maxLat) || worldY > _projY(province.minLat)) continue;
      final double px = _projX(province.centerLon);
      final double py = _projY(province.centerLat);
      final double dx = px - worldX;
      final double dy = py - worldY;
      final double distance = dx * dx + dy * dy;
      if (distance >= bestDistance) continue;
      if (!province.containsPoint(lon, lat)) continue;
      bestDistance = distance;
      best = i;
    }
    return best;
  }

  /// Distance from a map-space point to one province's outline, in map pixels.
  double distanceToOutline(int index, double worldX, double worldY) {
    final ProvinceDefinition province = map.provinces[index];
    double best = double.infinity;
    for (int r = 0; r < province.ringStart.length; r++) {
      final int start = province.ringStart[r] * 2;
      final int count = province.ringLength[r];
      if (count < 2) continue;
      double px = _projX(province.points[start]);
      double py = _projY(province.points[start + 1]);
      final double firstX = px;
      final double firstY = py;
      for (int k = 1; k < count; k++) {
        final double qx = _projX(province.points[start + k * 2]);
        final double qy = _projY(province.points[start + k * 2 + 1]);
        final double dx = qx - px;
        final double dy = qy - py;
        final double lengthSquared = dx * dx + dy * dy;
        double t = lengthSquared > 0 ? ((worldX - px) * dx + (worldY - py) * dy) / lengthSquared : 0;
        if (t < 0) t = 0;
        if (t > 1) t = 1;
        final double cx = px + dx * t - worldX;
        final double cy = py + dy * t - worldY;
        final double distance = cx * cx + cy * cy;
        if (distance < best) best = distance;
        px = qx;
        py = qy;
      }
      // close the ring back to its first point
      final double lx = firstX - px;
      final double ly = firstY - py;
      final double ls = lx * lx + ly * ly;
      double tt = ls > 0 ? ((worldX - px) * lx + (worldY - py) * ly) / ls : 0;
      if (tt < 0) tt = 0;
      if (tt > 1) tt = 1;
      final double ex = px + lx * tt - worldX;
      final double ey = py + ly * tt - worldY;
      final double ed = ex * ex + ey * ey;
      if (ed < best) best = ed;
    }
    return best == double.infinity ? best : _sqrt(best);
  }

  /// Step 2: the nearest province whose outline is within [tolerance] map
  /// pixels, preferring the smaller province when two are equally close.
  int pickNearest(double worldX, double worldY, double tolerance) {
    int best = -1;
    double bestDistance = tolerance;
    double bestArea = double.infinity;
    for (int i = 0; i < map.provinces.length; i++) {
      final ProvinceDefinition province = map.provinces[i];
      final double px = _projX(province.minLon);
      final double px1 = _projX(province.maxLon);
      final double py = _projY(province.maxLat);
      final double py1 = _projY(province.minLat);
      if (worldX < px - tolerance || worldX > px1 + tolerance) continue;
      if (worldY < py - tolerance || worldY > py1 + tolerance) continue;
      final double distance = distanceToOutline(i, worldX, worldY);
      if (distance > bestDistance + 1e-9) continue;
      final double area = (px1 - px) * (py1 - py);
      final bool closer = distance < bestDistance - 1e-6;
      final bool equallyClose = (distance - bestDistance).abs() <= 1e-6;
      if (best < 0 || closer || (equallyClose && area < bestArea)) {
        if (distance < bestDistance) bestDistance = distance;
        bestArea = area;
        best = i;
      }
    }
    return best;
  }

  /// Step 3: coarse ID raster lookup (fallback only).
  int pickRaster(double worldX, double worldY) {
    final ProvinceIdRaster raster = _raster ??= ProvinceIdRaster(map);
    return raster.provinceAt(worldX, worldY);
  }

  /// The full tap rule: polygon, then nearest outline, then raster.
  int pick(double worldX, double worldY, double tolerance) {
    final int exact = pickVector(worldX, worldY);
    if (exact >= 0) return exact;
    if (tolerance > 0) {
      final int nearest = pickNearest(worldX, worldY, tolerance);
      if (nearest >= 0) return nearest;
    }
    final int rasterId = pickRaster(worldX, worldY);
    if (rasterId >= 0) return rasterId;
    if (!(tolerance > 0)) return -1;
    final int near = _pickNear(worldX, worldY, tolerance);
    if (near >= 0) return near;
    return _pickNear(worldX, worldY, tolerance * 3);
  }

  /// Screen-space tap helper: x/y are logical pixels inside the map widget.
  int pickScreen(MapViewport view, double screenX, double screenY) {
    final double wx = (screenX - view.x) / view.scale;
    final double wy = (screenY - view.y) / view.scale;
    return pick(wx, wy, view.pickTolerance);
  }

  /// Nearest non-empty raster pixel in a square around the point.
  int _pickNear(double worldX, double worldY, double radius) {
    final ProvinceIdRaster raster = _raster ??= ProvinceIdRaster(map);
    return raster.nearestWithin(worldX, worldY, radius);
  }

  static double _sqrt(double v) {
    if (v <= 0) return 0;
    double x = v;
    for (int i = 0; i < 40; i++) {
      final double next = 0.5 * (x + v / x);
      if ((next - x).abs() < 1e-12) return next;
      x = next;
    }
    return x;
  }
}

/// Coarse province ID raster: id + 1 per pixel, 0 is sea. Built lazily and
/// only consulted after the polygons and outlines failed.
class ProvinceIdRaster {
  static const int width = 2048;
  static const int height = 1024;

  final ProvinceMap map;
  Int32List? _ids;

  ProvinceIdRaster(this.map);

  Int32List get ids => _ids ??= _build();

  Int32List _build() {
    final Int32List ids = Int32List(width * height);
    final List<double> xs = <double>[];
    for (int i = 0; i < map.provinces.length; i++) {
      final ProvinceDefinition p = map.provinces[i];
      final double py0 = (map.maxLat - p.maxLat) / (map.maxLat - map.minLat) * height;
      final double py1 = (map.maxLat - p.minLat) / (map.maxLat - map.minLat) * height;
      final int yStart = py0.floor().clamp(0, height - 1);
      final int yEnd = py1.ceil().clamp(0, height - 1);
      for (int y = yStart; y <= yEnd; y++) {
        final double scanY = y + 0.5;
        xs.clear();
        for (int r = 0; r < p.ringStart.length; r++) {
          final int start = p.ringStart[r] * 2;
          final int count = p.ringLength[r];
          if (count < 3) continue;
          for (int k = 0, j = count - 1; k < count; j = k++) {
            final double x1 = (p.points[start + k * 2] - map.minLon) / (map.maxLon - map.minLon) * width;
            final double y1 = (map.maxLat - p.points[start + k * 2 + 1]) / (map.maxLat - map.minLat) * height;
            final double x2 = (p.points[start + j * 2] - map.minLon) / (map.maxLon - map.minLon) * width;
            final double y2 = (map.maxLat - p.points[start + j * 2 + 1]) / (map.maxLat - map.minLat) * height;
            if ((y1 > scanY) != (y2 > scanY)) {
              xs.add(x1 + (scanY - y1) / (y2 - y1) * (x2 - x1));
            }
          }
        }
        if (xs.length < 2) continue;
        xs.sort();
        for (int k = 0; k + 1 < xs.length; k += 2) {
          final int x0 = xs[k].ceil().clamp(0, width).toInt();
          final int x1 = xs[k + 1].floor().clamp(0, width).toInt();
          for (int x = x0; x < x1; x++) {
            ids[y * width + x] = i + 1;
          }
        }
      }
    }
    return ids;
  }

  int provinceAt(double worldX, double worldY) {
    final int x = worldX.round();
    final int y = worldY.round();
    if (x < 0 || y < 0 || x >= width || y >= height) return -1;
    final int id = ids[y * width + x];
    return id == 0 ? -1 : id - 1;
  }

  int nearestWithin(double worldX, double worldY, double radius) {
    final int r = radius.round() < 1 ? 1 : radius.round();
    final int cx = worldX.round();
    final int cy = worldY.round();
    final int x0 = (cx - r).clamp(0, width - 1);
    final int y0 = (cy - r).clamp(0, height - 1);
    final int x1 = (cx + r).clamp(0, width - 1);
    final int y1 = (cy + r).clamp(0, height - 1);
    final Int32List buf = ids;
    int best = -1;
    double bestDistance = double.infinity;
    for (int y = y0; y <= y1; y++) {
      for (int x = x0; x <= x1; x++) {
        final int id = buf[y * width + x];
        if (id == 0) continue;
        final double dx = (x - worldX).toDouble();
        final double dy = (y - worldY).toDouble();
        final double distance = dx * dx + dy * dy;
        if (distance < bestDistance) {
          bestDistance = distance;
          best = id - 1;
        }
      }
    }
    return best;
  }
}

/// An army token drawn on the map (screen-space badge at a world point).
class ArmyToken {
  final int id;
  final int province;
  final Offset worldPoint;
  final int nation;
  const ArmyToken(this.id, this.province, this.worldPoint, {this.nation = 0});
}

/// A resolved tap: which province is under the finger and which army token,
/// if any, the tap is aimed at.
class TapResult {
  final int province;
  final int? armyId;
  const TapResult(this.province, this.armyId);
}

/// Resolves a tap the way onPointerUp does in app.js: the province is picked
/// first, then an army token only counts when the tap is not inside a
/// different province. A token can never swallow a tap meant for another
/// province (the Port Said bug).
TapResult resolveTap(
  MapHitTester tester,
  MapViewport view,
  double screenX,
  double screenY,
  List<ArmyToken> tokens,
) {
  final int province = tester.pickScreen(view, screenX, screenY);
  int? pickedArmy;
  double bestDistance = 26; // screen pixels
  for (final ArmyToken token in tokens) {
    final Offset screen = view.worldToScreen(token.worldPoint);
    final double dx = screen.dx - screenX;
    final double dy = screen.dy - screenY;
    final double distance = _sqrt(dx * dx + dy * dy);
    if (distance <= bestDistance) {
      bestDistance = distance;
      pickedArmy = token.id;
    }
  }
  if (pickedArmy != null) {
    final ArmyToken token = tokens.firstWhere((ArmyToken t) => t.id == pickedArmy);
    if (province >= 0 && province != token.province) pickedArmy = null;
  }
  return TapResult(province, pickedArmy);
}

double _sqrt(double v) {
  if (v <= 0) return 0;
  double x = v;
  for (int i = 0; i < 40; i++) {
    final double next = 0.5 * (x + v / x);
    if ((next - x).abs() < 1e-12) return next;
    x = next;
  }
  return x;
}
