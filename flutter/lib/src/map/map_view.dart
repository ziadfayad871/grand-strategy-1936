import 'dart:ui' show Offset, Size;

import 'province_map.dart';

/// Map view transform and zoom limits. Mirrors web/app.js and web/map.js.
///
/// World space is the 2048 x 1024 map raster. Screen = world * scale + offset,
/// where scale is screen pixels per map pixel.
class MapViewport {
  /// Map raster size used by the web renderer.
  static const double mapWidth = 2048;
  static const double mapHeight = 1024;

  /// One zoom step, the same step a double tap takes.
  static const double step = 1.6;

  /// The zoom when a province drawer opens.
  static const double provinceZoom = 2.2;

  /// The minimum zoom is the fit scale of the map band.
  static const double minScaleFloor = 0.2;

  /// Deep enough that the smallest governorate fills a good part of the screen.
  static const double maxScale = 120;

  /// Above this scale provinces are drawn as vectors instead of the raster base.
  static const double vectorThreshold = 1.9;

  /// A finger is about 16 logical screen pixels wide.
  static const double pickScreenRadius = 16;

  double scale = 1;
  double x = 0;
  double y = 0;
  Size viewport = Size.zero;

  double get fitScale {
    if (viewport.width <= 0 || viewport.height <= 0) return minScaleFloor;
    final double w = viewport.width / mapWidth;
    final double h = viewport.height / mapHeight;
    return w < h ? w : h;
  }

  /// The minimum zoom is the fit scale of the map band.
  double get minScale => fitScale;

  /// Opening view: one step closer than the fit.
  double get openingScale => _clamp(fitScale * step, minScale, maxScale);

  double _clamp(double v, double lo, double hi) => v < lo ? lo : (v > hi ? hi : v);

  Offset project(double lon, double lat, ProvinceMap map) {
    final double sx = (lon - map.minLon) / (map.maxLon - map.minLon) * mapWidth;
    final double sy = (map.maxLat - lat) / (map.maxLat - map.minLat) * mapHeight;
    return Offset(sx, sy);
  }

  Offset worldToScreen(Offset world) => Offset(world.dx * scale + x, world.dy * scale + y);

  Offset screenToWorld(Offset screen) => Offset((screen.dx - x) / scale, (screen.dy - y) / scale);

  double get pickTolerance => pickScreenRadius / (scale < 0.0001 ? 0.0001 : scale);

  /// Keeps the drawn map covering the whole canvas at all times.
  void clampToViewport() {
    final double w = mapWidth * scale;
    final double h = mapHeight * scale;
    if (w <= viewport.width) {
      x = (viewport.width - w) / 2;
    } else {
      x = x > 0 ? 0 : (x < viewport.width - w ? viewport.width - w : x);
    }
    if (h <= viewport.height) {
      y = (viewport.height - h) / 2;
    } else {
      y = y > 0 ? 0 : (y < viewport.height - h ? viewport.height - h : y);
    }
  }

  void centreOn(Offset worldPoint) {
    scale = _clamp(scale, minScale, maxScale);
    x = viewport.width / 2 - worldPoint.dx * scale;
    y = viewport.height / 2 - worldPoint.dy * scale;
  }
}
