import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';

import 'hit_test.dart';
import 'map_style.dart';
import 'map_view.dart';
import 'palette.dart';
import 'province_definition.dart';
import 'province_map.dart';
import 'sea_zones.dart';

/// Builds the raster base (2048 x 1024) once from the same geometry. Nothing
/// draws it any more - the vector pass below is what is on screen - but the
/// warm-up path still builds it.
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

/// Fills recorded once into an image for the current zoom and window, so a pan
/// replays one image instead of filling every province again. It is rebuilt only
/// when the zoom leaves a few percent of the recorded scale, when the window
/// walks off the recorded ground, or when ownership changes.
class MapBackdropCache {
  ui.Image? _image;
  Rect _world = Rect.zero;
  double _scale = 0;
  double _dpr = 0;
  int _owners = 0;
  int _controllers = 0;

  /// How many times the map had to be drawn into the image. Tests read it.
  int builds = 0;

  ui.Image? get image => _image;
  Rect get world => _world;

  static const double _zoomTolerance = 0.06;

  /// While a pinch is in progress the cached ground is stretched a little
  /// further instead of being redrawn every frame: a fifth of a zoom step is
  /// invisible on a flat fill, and it turns a rebuild per frame into a rebuild
  /// every few frames. The sharp redraw lands as soon as the fingers stop.
  static const double _gestureZoomTolerance = 0.45;
  static const double _margin = 0.35;
  static const double _pixelCap = 3072;

  /// A device below 2x is drawn at twice its density, so the downscale keeps the
  /// edges as smooth as the vector pass did. A denser screen is drawn at its own
  /// density: it is already sharp, and a bigger image is memory a cheap phone
  /// does not have.
  static double supersampleFor(double dpr) => dpr >= 2 ? 1.0 : 2.0;

  /// Below this many visible provinces the vector pass is cheap enough that an
  /// image would only cost more.
  static const int _usefulAbove = 500;

  bool _covers(
      Rect viewWorld, Rect worldBounds, double scale, double dpr, int ownersId, int controllersId,
      {double tolerance = _zoomTolerance}) {
    final ui.Image? image = _image;
    if (image == null || _scale <= 0) return false;
    if (dpr != _dpr || ownersId != _owners || controllersId != _controllers) return false;
    if ((math.log(scale / _scale)).abs() > tolerance) return false;
    // the window may be wider than the world when the map is pulled right back:
    // only the ground inside the world has to be covered
    final Rect need = viewWorld.intersect(worldBounds);
    if (need.isEmpty) return false;
    return _world.contains(need.topLeft) && _world.contains(need.bottomRight);
  }

  bool ensure({
    required Rect viewWorld,
    required double scale,
    required double dpr,
    required int ownersId,
    required int controllersId,
    required Rect worldBounds,
    required void Function(Canvas canvas, Rect worldRect, double pixelsPerWorld, Size imageSize)
        paintLayer,
    bool gesturing = false,
    double resolutionScale = 1.0,
  }) {
    if (_covers(viewWorld, worldBounds, scale, dpr, ownersId, controllersId,
        tolerance: gesturing ? _gestureZoomTolerance : _zoomTolerance)) {
      return true;
    }
    final Rect want = Rect.fromLTRB(
      viewWorld.left - viewWorld.width * _margin,
      viewWorld.top - viewWorld.height * _margin,
      viewWorld.right + viewWorld.width * _margin,
      viewWorld.bottom + viewWorld.height * _margin,
    ).intersect(worldBounds);
    if (want.width <= 0 || want.height <= 0) return false;
    double pixelsPerWorld = scale * dpr * supersampleFor(dpr) * resolutionScale;
    final double longest = math.max(want.width, want.height);
    // the cap is what keeps a cheap phone's memory in check, and it shrinks with
    // the resolution asked for, so a build made during a pinch is truly smaller
    final double cap = _pixelCap * resolutionScale;
    if (longest * pixelsPerWorld > cap) pixelsPerWorld = cap / longest;
    if (pixelsPerWorld <= 0) return false;
    final int width = math.max(1, (want.width * pixelsPerWorld).ceil());
    final int height = math.max(1, (want.height * pixelsPerWorld).ceil());
    final ui.PictureRecorder recorder = ui.PictureRecorder();
    final Canvas canvas = Canvas(recorder);
    paintLayer(canvas, want, width / want.width, Size(width.toDouble(), height.toDouble()));
    final ui.Picture picture = recorder.endRecording();
    final ui.Image image = picture.toImageSync(width, height);
    picture.dispose();
    _image?.dispose();
    _image = image;
    _world = want;
    _scale = scale;
    _dpr = dpr;
    _owners = ownersId;
    _controllers = controllersId;
    builds++;
    return true;
  }

  void dispose() {
    _image?.dispose();
    _image = null;
  }
}

/// Where a nation's name goes on the map: the middle of the ground it holds,
/// and the box that ground fills, so the name can be spread across it.
class CountryLabel {
  CountryLabel(this.nation, this.centre, this.bounds, this.weight);

  final int nation;
  final Offset centre;
  final Rect bounds;

  /// Sum of the province boxes, in square map pixels: a bigger country gets a
  /// bigger name.
  final double weight;
}

/// The map's boundary segments, each one once. The map data does not share
/// vertices between neighbouring provinces, so a segment cannot be matched to
/// the province on its other side by key; the ownership raster below decides
/// which side of it holds what.
class MapEdgeIndex {
  MapEdgeIndex(this.map) {
    _build();
  }

  final ProvinceMap map;
  late final Float32List coords; // x1, y1, x2, y2 per segment, in map pixels

  static int _key(double x, double y) => (x.round() << 20) ^ (y.round() & 0xFFFFF);

  void _build() {
    final Set<int> seen = <int>{};
    final List<double> c = <double>[];
    final double spanLon = map.maxLon - map.minLon;
    final double spanLat = map.maxLat - map.minLat;
    for (int p = 0; p < map.provinces.length; p++) {
      final ProvinceDefinition province = map.provinces[p];
      for (int r = 0; r < province.ringStart.length; r++) {
        final int start = province.ringStart[r] * 2;
        final int count = province.ringLength[r];
        if (count < 3) continue;
        for (int i = 0; i < count; i++) {
          final int j = (i + 1) % count;
          final double x1 = (province.points[start + i * 2] - map.minLon) / spanLon * MapViewport.mapWidth;
          final double y1 = (map.maxLat - province.points[start + i * 2 + 1]) / spanLat * MapViewport.mapHeight;
          final double x2 = (province.points[start + j * 2] - map.minLon) / spanLon * MapViewport.mapWidth;
          final double y2 = (map.maxLat - province.points[start + j * 2 + 1]) / spanLat * MapViewport.mapHeight;
          int k1 = _key(x1, y1);
          int k2 = _key(x2, y2);
          if (k1 > k2) {
            final int t = k1;
            k1 = k2;
            k2 = t;
          }
          final int key = k1 * 0x2545F4914F6CDD1D + k2;
          if (!seen.add(key)) continue;
          c.addAll(<double>[x1, y1, x2, y2]);
        }
      }
    }
    coords = Float32List.fromList(c);
  }

  int get edgeCount => coords.length ~/ 4;
}

/// Who owns the ground, on a coarse raster: four map pixels per cell, one
/// scanline fill per province. Cheap enough to rebuild when the owners change,
/// and it is what tells a border inside a country from a border between two.
class OwnerRaster {
  static const int width = 1024;
  static const int height = 512;
  static const double cellX = MapViewport.mapWidth / width;
  static const double cellY = MapViewport.mapHeight / height;

  final ProvinceMap map;
  final Int32List cells = Int32List(width * height);

  OwnerRaster(this.map);

  void rebuild(List<int>? owners) {
    cells.fillRange(0, cells.length, -1);
    final double spanLon = map.maxLon - map.minLon;
    final double spanLat = map.maxLat - map.minLat;
    final List<double> xs = <double>[];
    for (int p = 0; p < map.provinces.length; p++) {
      final int owner = owners != null ? owners[p] : map.provinces[p].nationId;
      final ProvinceDefinition province = map.provinces[p];
      for (int r = 0; r < province.ringStart.length; r++) {
        final int start = province.ringStart[r] * 2;
        final int count = province.ringLength[r];
        if (count < 3) continue;
        final double y0 = (map.maxLat - province.maxLat) / spanLat * MapViewport.mapHeight;
        final double y1 = (map.maxLat - province.minLat) / spanLat * MapViewport.mapHeight;
        int rowStart = (y0 / cellY).floor();
        int rowEnd = (y1 / cellY).ceil();
        if (rowStart < 0) rowStart = 0;
        if (rowEnd > height) rowEnd = height;
        for (int row = rowStart; row < rowEnd; row++) {
          final double sy = (row + 0.5) * cellY;
          final double lat = map.maxLat - sy / MapViewport.mapHeight * spanLat;
          xs.clear();
          for (int i = 0, j = count - 1; i < count; j = i++) {
            final double yi = province.points[start + i * 2 + 1];
            final double yj = province.points[start + j * 2 + 1];
            if ((yi > lat) == (yj > lat)) continue;
            final double xi = province.points[start + i * 2];
            final double xj = province.points[start + j * 2];
            xs.add(xi + (lat - yi) * (xj - xi) / (yj - yi));
          }
          if (xs.length < 2) continue;
          xs.sort();
          for (int k = 0; k + 1 < xs.length; k += 2) {
            final double from = (xs[k] - map.minLon) / spanLon * MapViewport.mapWidth;
            final double to = (xs[k + 1] - map.minLon) / spanLon * MapViewport.mapWidth;
            int colStart = (from / cellX).floor();
            int colEnd = (to / cellX).ceil();
            if (colStart < 0) colStart = 0;
            if (colEnd > width) colEnd = width;
            final int base = row * width;
            for (int col = colStart; col < colEnd; col++) {
              cells[base + col] = owner;
            }
          }
        }
      }
    }
  }

  int ownerAt(double x, double y) {
    final int col = (x / cellX).floor();
    final int row = (y / cellY).floor();
    if (col < 0 || row < 0 || col >= width || row >= height) return -1;
    return cells[row * width + col];
  }
}

/// The borders at this moment and where the country names go. The segments
/// inside a country are one path and the segments between two countries (and
/// the coasts) another, so each can be drawn with its own pen: two draw calls
/// for the whole map instead of one stroke per province.
class CountryOutlineCache {
  CountryOutlineCache(this.map)
      : edges = MapEdgeIndex(map),
        raster = OwnerRaster(map);

  final ProvinceMap map;
  final MapEdgeIndex edges;
  final OwnerRaster raster;
  List<int>? _ownersKey;
  bool _built = false;
  List<CountryLabel> _labels = const <CountryLabel>[];
  Path _inner = Path();
  Path _outer = Path();
  Path? _innerDashed;

  /// The internal borders as a dashed line, the way Age of History draws a
  /// country's own provinces: one country, many provinces, a line that does not
  /// cut the country in half. Built once per ownership change.
  double _dashScale = 0;

  Path innerDashedFor(double scale) {
    final Path? cached = _innerDashed;
    if (cached != null && _dashScale == scale) return cached;
    // the dash is measured on screen, so it stays a dotted line at every zoom
    final double dash = 5.0 / (scale <= 0 ? 1 : scale);
    final double gap = 4.0 / (scale <= 0 ? 1 : scale);
    final Path dashed = Path();
    for (final ui.PathMetric metric in _inner.computeMetrics()) {
      double distance = 0;
      while (distance < metric.length) {
        final double next = math.min(distance + dash, metric.length);
        dashed.addPath(metric.extractPath(distance, next), Offset.zero);
        distance = next + gap;
      }
    }
    _innerDashed = dashed;
    _dashScale = scale;
    return dashed;
  }

  void _rebuild(List<int>? owners) {
    _ownersKey = owners == null ? null : List<int>.of(owners);
    _built = true;
    _innerDashed = null;
    raster.rebuild(owners);
    final Path inner = Path();
    final Path outer = Path();
    for (int e = 0; e < edges.edgeCount; e++) {
      final int base = e * 4;
      final double x1 = edges.coords[base], y1 = edges.coords[base + 1];
      final double x2 = edges.coords[base + 2], y2 = edges.coords[base + 3];
      final double dx = x2 - x1, dy = y2 - y1;
      final double length = math.sqrt(dx * dx + dy * dy);
      if (length < 0.0001) continue;
      // step off the middle of the segment, to either side of it
      final double mx = (x1 + x2) * 0.5, my = (y1 + y2) * 0.5;
      final double nx = -dy / length * 3, ny = dx / length * 3;
      final int left = raster.ownerAt(mx + nx, my + ny);
      final int right = raster.ownerAt(mx - nx, my - ny);
      final Path target = left == right ? inner : outer;
      target.moveTo(x1, y1);
      target.lineTo(x2, y2);
    }
    _inner = inner;
    _outer = outer;

    final Map<int, List<int>> byNation = <int, List<int>>{};
    for (int i = 0; i < map.provinces.length; i++) {
      final int owner = owners != null ? owners[i] : map.provinces[i].nationId;
      if (owner <= 0) continue;
      (byNation[owner] ??= <int>[]).add(i);
    }
    final List<CountryLabel> labels = <CountryLabel>[];
    final double spanLon = map.maxLon - map.minLon;
    final double spanLat = map.maxLat - map.minLat;
    byNation.forEach((int nation, List<int> provinces) {
      double minX = double.infinity, minY = double.infinity;
      double maxX = -double.infinity, maxY = -double.infinity;
      double weightSum = 0, cx = 0, cy = 0;
      for (final int index in provinces) {
        final ProvinceDefinition province = map.provinces[index];
        final double x0 = (province.minLon - map.minLon) / spanLon * MapViewport.mapWidth;
        final double x1 = (province.maxLon - map.minLon) / spanLon * MapViewport.mapWidth;
        final double y0 = (map.maxLat - province.maxLat) / spanLat * MapViewport.mapHeight;
        final double y1 = (map.maxLat - province.minLat) / spanLat * MapViewport.mapHeight;
        if (x0 < minX) minX = x0;
        if (x1 > maxX) maxX = x1;
        if (y0 < minY) minY = y0;
        if (y1 > maxY) maxY = y1;
        final double weight = (x1 - x0) * (y1 - y0);
        weightSum += weight;
        cx += (x0 + x1) * 0.5 * weight;
        cy += (y0 + y1) * 0.5 * weight;
      }
      if (weightSum <= 0) return;
      labels.add(CountryLabel(
        nation,
        Offset(cx / weightSum, cy / weightSum),
        Rect.fromLTRB(minX, minY, maxX, maxY),
        weightSum,
      ));
    });
    // the biggest countries first, so a small one drawn later still shows
    labels.sort((CountryLabel a, CountryLabel b) => b.weight.compareTo(a.weight));
    _labels = labels;
  }

  void sync(List<int>? owners) {
    // the screen rebuilds its owner list from the bridge payload on every build,
    // so identity never holds: the contents are what decide a rebuild
    if (_built && listEquals(owners, _ownersKey)) return;
    _rebuild(owners);
  }

  /// Segments with the same owner on both sides: a border inside a country.
  Path get innerBorders {
    if (!_built) _rebuild(null);
    return _inner;
  }

  /// Segments between two owners, and the coasts: the edge of a country.
  Path get outerBorders {
    if (!_built) _rebuild(null);
    return _outer;
  }

  List<CountryLabel> get labels => _labels;
}

/// Laid-out text, cached: the same name is measured once and drawn scaled.
class MapLabelCache {
  final Map<String, TextPainter> _painters = <String, TextPainter>{};
  Map<int, Offset>? _seaAnchors;
  ProvinceMap? _anchorMap;

  /// Where a sea's name goes: the zone centre, moved out to open water when the
  /// centre falls on land. It is worked out once per map, not once per frame.
  Offset seaAnchor(SeaZone zone, ProvinceMap map, bool Function(Offset world) isLand) {
    if (!identical(_anchorMap, map) || _seaAnchors == null) {
      _anchorMap = map;
      _seaAnchors = <int, Offset>{};
    }
    final Offset? cached = _seaAnchors![zone.id];
    if (cached != null) return cached;
    final double spanLon = map.maxLon - map.minLon;
    final double spanLat = map.maxLat - map.minLat;
    Offset world(double lon, double lat) => Offset(
        (lon - map.minLon) / spanLon * MapViewport.mapWidth,
        (map.maxLat - lat) / spanLat * MapViewport.mapHeight);
    Offset best = world(zone.lon, zone.lat);
    if (isLand(best)) {
      double bestClearance = -1;
      for (final double radius in <double>[10, 20, 35, 55, 80, 120, 170]) {
        for (int k = 0; k < 12; k++) {
          final double angle = k * math.pi / 6;
          final Offset candidate =
              world(zone.lon, zone.lat) + Offset(math.cos(angle) * radius, math.sin(angle) * radius);
          if (isLand(candidate)) continue;
          // prefer a spot that has water around it, so the name sits in the sea
          double clearance = 0;
          for (int j = 0; j < 4; j++) {
            final double a2 = j * math.pi / 2;
            if (!isLand(candidate + Offset(math.cos(a2) * 14, math.sin(a2) * 14))) clearance += 1;
          }
          if (clearance > bestClearance) {
            bestClearance = clearance;
            best = candidate;
          }
        }
        if (bestClearance >= 3) break;
      }
    }
    _seaAnchors![zone.id] = best;
    return best;
  }

  TextPainter painter(String text, {required bool country, MapStyle? style, bool sea = false}) {
    final MapStyle used = style ?? MapStyle.aoc();
    final String key = (sea ? 's:' : (country ? 'c:' : 'p:')) + used.name + ':' + text;
    TextPainter? cached = _painters[key];
    if (cached != null) return cached;
    cached = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: 'Cairo',
          fontSize: 100,
          height: 1.0,
          fontWeight: sea ? FontWeight.w700 : (country ? used.countryWeight : FontWeight.w600),
          color: Color(sea ? 0xFFBFE3F2 : (country ? used.countryNameColor : used.provinceLabelColor)),
          shadows: const <Shadow>[
            Shadow(color: Color(0x99000000), blurRadius: 8, offset: Offset(0, 1)),
          ],
        ),
      ),
      textDirection: used.latinNames ? TextDirection.ltr : TextDirection.rtl,
      textAlign: TextAlign.center,
      maxLines: 1,
    )..layout();
    _painters[key] = cached;
    return cached;
  }

  void clear() => _painters.clear();
}

/// What the colours of the map mean. Political is the map the game is played on;
/// the others answer a question about the same provinces without leaving it.
enum MapMode { political, supply, population }

/// A fleet at sea, drawn on the water it is in rather than in a province.
class SeaFleetToken {
  const SeaFleetToken(this.id, this.zone, this.nation, {this.ships = 0});

  final int id;
  final int zone;
  final int nation;
  final int ships;
}

/// One province's claim to a name: how big it is on screen decides the order.
class _ProvinceLabel {
  _ProvinceLabel(this.index, this.area, this.box);

  final int index;
  final double area;
  final Rect box;
}

/// The map painter: flat fills at every zoom, a thick country line over thin
/// province lines, country names spread across the ground they name at far
/// zoom, province names at close zoom, both fading between.
class MapPainter extends CustomPainter {
  final ProvinceMap map;
  final MapPalette palette;
  final MapViewport view;
  final ui.Image? rasterBase;
  final int selectedProvince;
  final List<int>? owners;
  final List<int>? controllers;
  final List<ArmyToken> armyTokens;
  final int highlightedArmy;
  final int marchTarget;
  final int constructionProvince;
  final List<SeaFleetToken> seaFleets;
  final int highlightedFleet;
  final Path Function(int index) pathOf;
  final CountryOutlineCache? outlines;
  final MapLabelCache? labels;
  final MapStyle style;
  final MapBackdropCache? backdropCache;

  /// The water as sea provinces, and the one the player has open.
  final SeaZoneShapes? seas;
  final int selectedSea;
  final double devicePixelRatio;

  /// True where the point is on land, so a sea name can be moved off the coast.
  final bool Function(Offset world)? isLand;

  /// True while a pinch is in progress, which lets the cached ground stretch
  /// rather than being redrawn on every frame of the gesture.
  final bool gesturing;
  final MapMode mapMode;
  final Uint8List? supplyTiers;
  final Uint8List? populationTiers;

  MapPainter({
    required this.map,
    required this.palette,
    required this.view,
    required this.rasterBase,
    required this.selectedProvince,
    required this.pathOf,
    this.seas,
    this.selectedSea = -1,
    this.owners,
    this.controllers,
    this.armyTokens = const <ArmyToken>[],
    this.highlightedArmy = -1,
    this.marchTarget = -1,
    this.constructionProvince = -1,
    this.seaFleets = const <SeaFleetToken>[],
    this.highlightedFleet = -1,
    this.outlines,
    this.labels,
    this.backdropCache,
    this.devicePixelRatio = 1.0,
    this.gesturing = false,
    this.isLand,
    this.mapMode = MapMode.political,
    this.supplyTiers,
    this.populationTiers,
    this.style = const MapStyle(
      name: 'aoc',
      seaColor: MapPalette.seaColor,
      countryWidth: 2.2,
      provinceWidth: 0.7,
      countryBorderColor: 0xCC12181F,
      provinceBorderColor: MapPalette.hairlineInk,
      countryWeight: FontWeight.w700,
      countryMaxHeight: 20,
      countrySmallHeight: 13,
      countryNameColor: 0xFFFFFFFF,
      provinceLabels: true,
      provinceLabelSize: MapViewport.provinceLabelScreenSize,
      provinceLabelColor: 0xFFFFFFFF,
    ),
  });

  int _ownerOf(int i) => owners != null ? owners![i] : map.provinces[i].nationId;
  int _controllerOf(int i, int owner) => controllers != null ? controllers![i] : owner;

  /// Each named sea gets its own faint shade, the way the reference paints its
  /// sea provinces a shade apart from the open water. The shades are worked out
  /// once into a small image and stretched over the map, so painting stays one
  /// draw call per frame.
  static final Map<int, ui.Image> _seaTintCache = <int, ui.Image>{};

  static const int _seaTintCols = 128;
  static const int _seaTintRows = 64;

  static ui.Image _seaTint(int seaColor) {
    final ui.Image? cached = _seaTintCache[seaColor];
    if (cached != null) return cached;
    final ui.PictureRecorder recorder = ui.PictureRecorder();
    final Canvas canvas = Canvas(recorder);
    final int r = (seaColor >> 16) & 0xFF;
    final int g = (seaColor >> 8) & 0xFF;
    final int b = seaColor & 0xFF;
    for (int row = 0; row < _seaTintRows; row++) {
      final double lat = 90 - (row + 0.5) / _seaTintRows * 180;
      for (int col = 0; col < _seaTintCols; col++) {
        final double lon = -180 + (col + 0.5) / _seaTintCols * 360;
        final int zone = SeaZones.nearest(lon, lat);
        // a stable shade per sea, from -9% to +9% of the water colour
        final int step = ((zone * 2654435761) % 19) - 9;
        int shade(int channel) {
          final int v = channel + channel * step ~/ 100;
          return v < 0 ? 0 : (v > 255 ? 255 : v);
        }
        canvas.drawRect(
          Rect.fromLTWH(col.toDouble(), row.toDouble(), 1, 1),
          Paint()..color = Color.fromARGB(255, shade(r), shade(g), shade(b)),
        );
      }
    }
    final ui.Image image = recorder.endRecording().toImageSync(_seaTintCols, _seaTintRows);
    _seaTintCache[seaColor] = image;
    return image;
  }

  /// Set by a benchmark to print where a frame's time goes.
  static bool debugTimings = false;

  @override
  void paint(Canvas canvas, Size size) {
    final Stopwatch? clock = debugTimings ? (Stopwatch()..start()) : null;
    void mark(String what) {
      if (clock == null) return;
      // ignore: avoid_print
      print('  [frame] $what ${clock.elapsedMicroseconds / 1000} ms');
      clock.reset();
    }
    canvas.drawRect(Offset.zero & size, Paint()..color = Color(style.seaColor));
    canvas.drawImageRect(
      _seaTint(style.seaColor),
      Rect.fromLTWH(0, 0, _seaTintCols.toDouble(), _seaTintRows.toDouble()),
      Offset.zero & size,
      Paint()..filterQuality = FilterQuality.low,
    );

    final double scale = view.scale;
    mark('background');
    _paintVectors(canvas, size);
    mark('vectors');
    _paintSelection(canvas, scale);
    _paintOrders(canvas);
    mark('selection+orders');
    _paintLabels(canvas, size);
    mark('labels');
    _paintArmies(canvas, scale);
    _paintSeaFleets(canvas, scale);
  }

  Offset _provincePoint(int id) {
    final ProvinceDefinition province = map.provinces[id];
    return view.worldToScreen(view.project(province.centerLon, province.centerLat, map));
  }

  void _paintOrders(Canvas canvas) {
    final Paint gold = Paint()
      ..color = const Color(MapPalette.selectionColor)
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    if (marchTarget >= 0 && marchTarget < map.provinceCount) {
      for (final ArmyToken army in armyTokens) {
        if (army.id != highlightedArmy) continue;
        final Offset from = view.worldToScreen(army.worldPoint);
        final Offset to = _provincePoint(marchTarget);
        canvas.drawLine(from, to, Paint()
          ..color = const Color(0xEE17130F)
          ..strokeWidth = 4);
        canvas.drawLine(from, to, gold);
        canvas.drawCircle(to, 4, gold);
        break;
      }
    }
    if (constructionProvince >= 0 && constructionProvince < map.provinceCount) {
      final Offset point = _provincePoint(constructionProvince) + const Offset(0, -12);
      final Path badge = Path()
        ..moveTo(point.dx, point.dy - 6)
        ..lineTo(point.dx + 6, point.dy)
        ..lineTo(point.dx, point.dy + 6)
        ..lineTo(point.dx - 6, point.dy)
        ..close();
      canvas.drawPath(badge, Paint()..color = const Color(0xFF211B13));
      canvas.drawPath(badge, gold);
    }
  }

  /// Army markers: a dot per army at the point the engine says it stands on, in
  /// the colour of the nation that owns it, one screen size at every zoom.
  void _paintSeaFleets(Canvas canvas, double scale) {
    if (seaFleets.isEmpty) return;
    final Paint fill = Paint()..style = PaintingStyle.fill;
    final Paint ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5 / scale
      ..color = const Color(0xCC0E1A22);
    canvas.save();
    canvas.translate(view.x, view.y);
    canvas.scale(scale);
    for (final SeaFleetToken token in seaFleets) {
      final SeaZone zone = SeaZones.byId(token.zone);
      final Offset point = view.project(zone.lon, zone.lat, map);
      final double radius = 6 / scale;
      fill.color = Color(palette.colorForOwner(token.nation));
      // a ship is a triangle, so it never reads as an army dot
      final Path hull = Path()
        ..moveTo(point.dx, point.dy - radius)
        ..lineTo(point.dx + radius, point.dy + radius)
        ..lineTo(point.dx - radius, point.dy + radius)
        ..close();
      canvas.drawPath(hull, fill);
      canvas.drawPath(hull, ring);
      if (token.id == highlightedFleet) {
        canvas.drawCircle(point, 9 / scale, Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2 / scale
          ..color = const Color(MapPalette.selectionColor));
      }
    }
    canvas.restore();
  }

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
      if (token.id == highlightedArmy) {
        canvas.drawCircle(token.worldPoint, 7 / scale, Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2 / scale
          ..color = const Color(MapPalette.selectionColor));
      }
    }
    canvas.restore();
  }

  void _paintVectors(Canvas canvas, Size size) {
    final double scale = view.scale;
    final double left = -view.x / scale;
    final double top = -view.y / scale;
    final double right = left + size.width / scale;
    final double bottom = top + size.height / scale;

    // Border hierarchy: the country line is always heavier than the province
    // line, and both thin out as the map is pulled back so the world does not
    // turn into a mesh at fit zoom.
    canvas.save();
    canvas.translate(view.x, view.y);
    canvas.scale(scale);

    final Rect viewWorld = Rect.fromLTRB(left, top, right, bottom);
    final MapBackdropCache? cache = backdropCache;
    // The province names are what costs a frame; below the zoom where they
    // appear the vector pass is already cheaper than an image.
    final bool worthCaching = scale >= MapViewport.provinceLabelFadeInAtScale;
    final bool cached = cache != null &&
        worthCaching &&
        cache.ensure(
          viewWorld: viewWorld,
          scale: scale,
          dpr: devicePixelRatio,
          ownersId: identityHashCode(owners),
          controllersId: identityHashCode(controllers),
          worldBounds: Rect.fromLTWH(0, 0, MapViewport.mapWidth, MapViewport.mapHeight),
          paintLayer: _paintLayerInto,
          gesturing: gesturing,
          // a pinch is a moving picture: the ground is redrawn coarser while the
          // fingers are down, and sharp once they stop
          resolutionScale: gesturing ? 0.55 : 1.0,
        );
    if (cached) {
      final ui.Image image = cache.image!;
      canvas.drawImageRect(
        image,
        Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
        cache.world,
        Paint()..filterQuality = FilterQuality.medium,
      );
    } else {
      _paintFillsInto(canvas, viewWorld, scale);
    }

    _paintSeas(canvas, scale);
    _paintBorders(canvas, scale);
    canvas.restore();
  }

  /// The sea provinces: one flat water colour, the borders between them a
  /// hairline, and the open one lifted so the player can see which sea it is.
  /// The rings are stored in degrees, so they are projected into map space the
  /// same way the province paths are.
  void _paintSeas(Canvas canvas, double scale) {
    final SeaZoneShapes? shapes = seas;
    if (shapes == null) return;
    final ui.Path all = _projectedSeas(shapes);
    if (selectedSea >= 0) {
      // an open sea is marked the way an open province is: the player's colour
      // laid over the water, and the same gold line at the same weight
      final ui.Path one = _projectedSea(shapes, selectedSea);
      final List<int> player = MapPalette.playerColor;
      canvas.drawPath(
        one,
        Paint()
          ..style = PaintingStyle.fill
          ..color = Color.fromARGB(0x59, player[0], player[1], player[2]),
      );
      canvas.drawPath(
        one,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = 3.0 / scale
          ..color = const Color(MapPalette.selectionColor),
      );
    }
    canvas.drawPath(
      all,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0 / scale
        ..color = const Color(0x1FB4D8F2),
    );
  }

  ui.Path? _seaAll;
  ui.Path? _seaOne;
  int _seaOneId = -2;

  ui.Path _projectedSeas(SeaZoneShapes shapes) {
    if (_seaAll != null) return _seaAll!;
    _seaAll = _project(shapes, null);
    return _seaAll!;
  }

  ui.Path _projectedSea(SeaZoneShapes shapes, int zone) {
    if (_seaOne != null && _seaOneId == zone) return _seaOne!;
    _seaOneId = zone;
    _seaOne = _project(shapes, zone);
    return _seaOne!;
  }

  ui.Path _project(SeaZoneShapes shapes, int? only) {
    final ui.Path path = ui.Path();
    final double w = MapViewport.mapWidth;
    final double h = MapViewport.mapHeight;
    final double lonSpan = map.maxLon - map.minLon;
    final double latSpan = map.maxLat - map.minLat;
    shapes.forEachRing(only, (List<double> ring) {
      if (ring.length < 6) return;
      double x = (ring[0] - map.minLon) / lonSpan * w;
      double y = (map.maxLat - ring[1]) / latSpan * h;
      path.moveTo(x, y);
      for (int i = 2; i < ring.length; i += 2) {
        x = (ring[i] - map.minLon) / lonSpan * w;
        y = (map.maxLat - ring[i + 1]) / latSpan * h;
        path.lineTo(x, y);
      }
      path.close();
    });
    return path;
  }

  /// The two boundary layers, drawn under the transform already in place: the
  /// pens are given in screen pixels and divided by the scale, so the line keeps
  /// its weight at every zoom.
  void _paintBorders(Canvas canvas, double scale) {
    final CountryOutlineCache? outlineCache = outlines;
    if (outlineCache == null) return;
    final double thin = scale < MapViewport.worldZoom ? 0.8 : 1.0;
    final double provinceWidth = style.provinceWidth * thin;
    final double countryWidth = style.countryWidth * (scale < MapViewport.worldZoom ? 0.75 : 1.0);
    outlineCache.sync(owners);
    final Paint innerPen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = provinceWidth / scale
      ..color = Color(style.provinceBorderColor);
    final Paint outerPen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = countryWidth / scale
      ..color = Color(style.countryBorderColor);
    // the inside of a country is drawn dashed; the edge of it stays solid
    canvas.drawPath(outlineCache.innerDashedFor(scale), innerPen);
    canvas.drawPath(outlineCache.outerBorders, outerPen);
  }

  /// Everything that does not change between frames unless the world or the
  /// window does: fills, borders and names. It is drawn into the cached image in
  /// that image's own pixels, so a pan is one image and a zoom bucket change is
  /// one redraw of this.
  void _paintLayerInto(Canvas canvas, Rect worldRect, double pixelsPerWorld, Size imageSize) {
    canvas.save();
    canvas.scale(pixelsPerWorld, pixelsPerWorld);
    canvas.translate(-worldRect.left, -worldRect.top);
    _paintFillsInto(canvas, worldRect, pixelsPerWorld);
    _paintBorders(canvas, pixelsPerWorld);
    canvas.restore();
    // names are laid out in screen pixels, so the image is read as a screen of
    // its own: the same scale, offset so the recorded ground starts at its corner
    final MapViewport labelView = MapViewport()
      ..viewport = imageSize
      ..scale = pixelsPerWorld
      ..x = -worldRect.left * pixelsPerWorld
      ..y = -worldRect.top * pixelsPerWorld;
    _paintLabels(canvas, imageSize, at: labelView);
  }

  /// Roughly how many provinces are on screen: the share of the world the window
  /// covers, times the provinces in it. It decides whether an image is worth
  /// more than drawing them.
  int _visibleProvinceEstimate(Rect viewWorld) {
    final Rect world = Rect.fromLTWH(0, 0, MapViewport.mapWidth, MapViewport.mapHeight);
    final Rect on = viewWorld.intersect(world);
    if (on.width <= 0 || on.height <= 0) return 0;
    final double share = (on.width * on.height / (world.width * world.height)).clamp(0.0, 1.0);
    return (share * map.provinces.length).round();
  }

  /// The colour a province takes under the map mode on screen.
  Color _fillFor(int province, int owner) {
    switch (mapMode) {
      case MapMode.political:
        return Color(style.fillFor(palette, owner, province));
      case MapMode.supply:
        final int tier = supplyTiers != null && province < supplyTiers!.length
            ? supplyTiers![province]
            : 0;
        return _heat(1.0 - tier / 100.0);
      case MapMode.population:
        final int tier = populationTiers != null && province < populationTiers!.length
            ? populationTiers![province]
            : 0;
        return _heat(1.0 - tier / 255.0);
    }
  }

  /// Red where the number is bad, green where it is good, through a dull middle
  /// so the map still reads as a map.
  static Color _heat(double badness) {
    final double t = badness.clamp(0.0, 1.0);
    const Color good = Color(0xFF2E6B3A);
    const Color mid = Color(0xFF8A7A32);
    const Color bad = Color(0xFF8C2F22);
    if (t < 0.5) {
      final double k = t * 2;
      return Color.lerp(good, mid, k)!;
    }
    return Color.lerp(mid, bad, (t - 0.5) * 2)!;
  }

  /// The province fills: the owner's colour, with the occupier's colour over it
  /// where the two differ. Called either straight onto the frame or into the
  /// cached image, so it takes the ground it must cover and the scale that
  /// decides which specks are too small to draw.
  void _paintFillsInto(Canvas canvas, Rect cull, double pixelsPerWorld) {
    final double spanLon = map.maxLon - map.minLon;
    final double spanLat = map.maxLat - map.minLat;
    final Paint fill = Paint()..style = PaintingStyle.fill;
    for (int i = 0; i < map.provinces.length; i++) {
      final ProvinceDefinition province = map.provinces[i];
      final double px0 = (province.minLon - map.minLon) / spanLon * MapViewport.mapWidth;
      final double px1 = (province.maxLon - map.minLon) / spanLon * MapViewport.mapWidth;
      final double py0 = (map.maxLat - province.maxLat) / spanLat * MapViewport.mapHeight;
      final double py1 = (map.maxLat - province.minLat) / spanLat * MapViewport.mapHeight;
      if (px1 < cull.left || px0 > cull.right || py1 < cull.top || py0 > cull.bottom) continue;
      // below a couple of screen pixels a province still has to be filled: there
      // is no raster underneath, and a hole would read as open sea
      if ((px1 - px0) * pixelsPerWorld < 1.5 && (py1 - py0) * pixelsPerWorld < 1.5) continue;
      final int owner = _ownerOf(i);
      final int controller = _controllerOf(i, owner);
      final Path path = pathOf(i);
      fill.color = _fillFor(i, owner);
      canvas.drawPath(path, fill);
      if (controller != owner && controller > 0) {
        fill.color = Color(palette.nationColor[controller]).withValues(alpha: 0.35);
        canvas.drawPath(path, fill);
      }
    }
  }

  void _paintSelection(Canvas canvas, double scale) {
    if (selectedProvince < 0 || selectedProvince >= map.provinces.length) return;
    final Path path = pathOf(selectedProvince);
    canvas.save();
    canvas.translate(view.x, view.y);
    canvas.scale(scale);
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = 3 / scale
        ..color = const Color(MapPalette.selectionColor),
    );
    canvas.restore();
  }

  /// Names on the map. The country name is drawn large and spread across the
  /// ground it names, and fades out as the map is pulled in; the province name
  /// is small, sits at the middle of its province, and fades in once there is
  /// room for it.
  void _paintLabels(Canvas canvas, Size size, {MapViewport? at}) {
    final MapLabelCache? cache = labels;
    if (cache == null) return;
    final MapViewport view = at ?? this.view;
    final double scale = view.scale;
    final double left = -view.x / scale;
    final double top = -view.y / scale;
    final double right = left + size.width / scale;
    final double bottom = top + size.height / scale;
    // every box a name has already claimed on screen: a second name on top of it
    // would read as neither
    final List<Rect> taken = <Rect>[];

    final CountryOutlineCache? outlineCache = outlines;
    if (outlineCache != null) {
      final double countryAlpha = 1.0 -
          _smooth(scale, from: style.countryFullAtScale, to: style.countryFadeOutAtScale);
      if (countryAlpha > 0.01) {
        for (final CountryLabel label in outlineCache.labels) {
          if (label.bounds.right < left ||
              label.bounds.left > right ||
              label.bounds.bottom < top ||
              label.bounds.top > bottom) {
            continue;
          }
          // a name whose own centre is off screen is only a sliver of letters at
          // the edge of the frame
          if (label.centre.dx < left || label.centre.dx > right ||
              label.centre.dy < top || label.centre.dy > bottom) {
            continue;
          }
          final String name = style.latinNames
              ? map.nations[label.nation].name
              : map.nations[label.nation].nameArabic;
          if (name.isEmpty) continue;
          // a name only earns its place when its country is big enough to hold
          // it on screen
          // even a middle-sized country gets a name: Egypt at world zoom is only
          // about 40 pixels wide, and it is not a label to drop
          final double screenW = label.bounds.width * scale;
          final double screenH = label.bounds.height * scale;
          if (screenW < 26 || screenH < 12) continue;
          // a country too small on screen does not get a name at all: those are
          // the ones that turned Central Africa and the Gulf into one long string
          final bool big = screenW >= 150 && screenH >= 55;
          if (!big && screenW * screenH < 1400) continue;
          final TextPainter painter = cache.painter(name, country: true, style: style);
          // spread: fill most of the width the country has, and never more than
          // half its height
          final double targetWidth = label.bounds.width * 0.7;
          final double targetHeight = label.bounds.height * 0.42;
          if (targetWidth < 18 || targetHeight < 6) continue;
          final double sx = targetWidth / painter.width;
          final double sy = targetHeight / painter.height;
          double stretch = sx < sy ? sx : sy;
          // a short name in a wide country would otherwise be blown up until it
          // filled the box: hold the height to a readable band on screen
          // the biggest names stay big; the smaller ones take a step down so
          // neighbours are not written into each other
          final double maxHeightWorld =
              (big ? style.countryMaxHeight : style.countrySmallHeight) / scale;
          final double minHeightWorld = 7 / scale;
          final double height = painter.height * stretch;
          if (height > maxHeightWorld) stretch = maxHeightWorld / painter.height;
          // and it may never be wider than the ground it names
          final double maxWidthWorld = label.bounds.width * 0.95;
          if (painter.width * stretch > maxWidthWorld) stretch = maxWidthWorld / painter.width;
          // and never wider than half the frame on screen, however wide the ground
          // it names is: a label bigger than that is a wall of letters, not a name
          final double screenCapWorld = size.width * 0.5 / scale;
          if (painter.width * stretch > screenCapWorld) stretch = screenCapWorld / painter.width;
          if (painter.height * stretch < minHeightWorld) continue;
          if (stretch <= 0) continue;
          // The collision test is the rectangle of the text that is actually
          // drawn, not the country's extent: Russia's box spans half the map and
          // would swallow China, while its name does not.
          final double drawnWidth = painter.width * stretch * scale;
          final double drawnHeight = painter.height * stretch * scale;
          final Rect box = Rect.fromCenter(
            center: Offset(
              label.centre.dx * scale + view.x,
              label.centre.dy * scale + view.y,
            ),
            width: drawnWidth,
            height: drawnHeight,
          );
          // a country this big on screen always gets its name; only the smaller
          // ones give way when they would land on another name
          final bool alwaysShown = big;
          // the test box is the text box plus a little air: two names that touch
          // read as one word, which is what turned النيجر and مالي into one
          if (!alwaysShown &&
              taken.any((Rect other) => _mostlyOver(box.inflate(4), other.inflate(4)))) {
            continue;
          }
          taken.add(box);
          canvas.save();
          canvas.translate(view.x, view.y);
          canvas.scale(scale);
          canvas.translate(label.centre.dx, label.centre.dy);
          canvas.scale(stretch);
          _paintFaded(canvas, painter, countryAlpha);
          canvas.restore();
        }
      }
    }

    // The water has names too, the way the reference map does: one flat sea with
    // its parts written on it. They fade out as the map is pulled in, where the
    // coast itself is the label.
    final double seaAlpha = 1.0 - _smooth(scale, from: 2.4, to: 5.0);
    if (seaAlpha > 0.01) {
      for (final SeaZone zone in SeaZones.all) {
        final Offset centre = isLand == null
            ? view.project(zone.lon, zone.lat, map)
            : cache.seaAnchor(zone, map, isLand!);
        if (centre.dx < left || centre.dx > right || centre.dy < top || centre.dy > bottom) continue;
        final TextPainter painter = cache.painter(zone.nameArabic, country: false, style: style, sea: true);
        final double target = 17.0 / scale;
        final double stretch = target / painter.height;
        final Rect box = Rect.fromCenter(
          center: Offset(centre.dx * scale + view.x, centre.dy * scale + view.y),
          width: painter.width * stretch * scale,
          height: painter.height * stretch * scale,
        );
        // two sea names on top of each other read as neither, and a sea name does
        // not go over a country's name
        if (taken.any((Rect other) => box.inflate(8).overlaps(other.inflate(4)))) continue;
        taken.add(box);
        canvas.save();
        canvas.translate(view.x, view.y);
        canvas.scale(scale);
        canvas.translate(centre.dx, centre.dy);
        canvas.scale(stretch);
        _paintFaded(canvas, painter, seaAlpha);
        canvas.restore();
      }
    }

    if (!style.provinceLabels) return;
    final double provinceAlpha = _smooth(scale,
        from: style.provinceFadeInAtScale, to: style.provinceFullAtScale);
    if (provinceAlpha <= 0.01) return;

    final double spanLon = map.maxLon - map.minLon;
    final double spanLat = map.maxLat - map.minLat;

    // The provinces worth naming, biggest on screen first, so the biggest visible
    // governorates always get their name and only the small ones are dropped. The
    // cap follows the space there is: a bigger window, or a closer zoom, holds more
    // names before they turn into noise.
    final List<_ProvinceLabel> candidates = <_ProvinceLabel>[];
    for (int i = 0; i < map.provinces.length; i++) {
      final ProvinceDefinition province = map.provinces[i];
      final String provinceName =
          style.latinNames ? province.name : province.nameArabic;
      if (provinceName.isEmpty) continue;
      final double px0 = (province.minLon - map.minLon) / spanLon * MapViewport.mapWidth;
      final double px1 = (province.maxLon - map.minLon) / spanLon * MapViewport.mapWidth;
      final double py0 = (map.maxLat - province.maxLat) / spanLat * MapViewport.mapHeight;
      final double py1 = (map.maxLat - province.minLat) / spanLat * MapViewport.mapHeight;
      if (px1 < left || px0 > right || py1 < top || py0 > bottom) continue;
      // a name only earns its place when the province is big enough on screen
      if ((px1 - px0) * scale < 34 || (py1 - py0) * scale < 18) continue;
      candidates.add(_ProvinceLabel(
        i,
        (px1 - px0) * scale * (py1 - py0) * scale,
        Rect.fromLTRB(
          px0 * scale + view.x,
          py0 * scale + view.y,
          px1 * scale + view.x,
          py1 * scale + view.y,
        ),
      ));
    }
    candidates.sort((_ProvinceLabel a, _ProvinceLabel b) => b.area.compareTo(a.area));
    final int cap = (size.width * size.height / 12000).clamp(8, 160).toInt();

    canvas.save();
    canvas.translate(view.x, view.y);
    canvas.scale(scale);
    int drawn = 0;
    final List<Rect> provinceTaken = List<Rect>.of(taken);
    for (final _ProvinceLabel candidate in candidates) {
      if (drawn >= cap) break;
      final int i = candidate.index;
      final ProvinceDefinition province = map.provinces[i];
      final String provinceName = style.latinNames ? province.name : province.nameArabic;
      final double px0 = (province.minLon - map.minLon) / spanLon * MapViewport.mapWidth;
      final double px1 = (province.maxLon - map.minLon) / spanLon * MapViewport.mapWidth;
      final Rect box = candidate.box;
      if (provinceTaken.any((Rect other) => _mostlyOver(box, other))) continue;
      final TextPainter painter = cache.painter(provinceName, country: false, style: style);
      // one screen size at every zoom: the label is drawn in map units scaled by
      // the zoom, so it stays the same size on the phone
      final double stretch = (style.provinceLabelSize / scale) / painter.height;
      if (painter.width * stretch > (px1 - px0) * 0.92) continue;
      final Offset centre = Offset(
        (province.centerLon - map.minLon) / spanLon * MapViewport.mapWidth,
        (map.maxLat - province.centerLat) / spanLat * MapViewport.mapHeight,
      );
      provinceTaken.add(box);
      canvas.save();
      canvas.translate(centre.dx, centre.dy);
      canvas.scale(stretch);
      _paintFaded(canvas, painter, provinceAlpha);
      canvas.restore();
      drawn++;
    }
    canvas.restore();
  }

  void _paintFaded(Canvas canvas, TextPainter painter, double alpha) {
    final Offset origin = Offset(-painter.width / 2, -painter.height / 2);
    if (alpha >= 0.999) {
      painter.paint(canvas, origin);
      return;
    }
    canvas.saveLayer(
      Rect.fromCenter(center: Offset.zero, width: painter.width, height: painter.height),
      Paint()..color = Color.fromRGBO(255, 255, 255, alpha),
    );
    painter.paint(canvas, origin);
    canvas.restore();
  }

  /// Two names only collide when one would sit on most of the other. A name that
  /// merely touches a bigger one is still readable, and dropping it loses a
  /// country the player is looking for.
  static bool _mostlyOver(Rect a, Rect b) {
    final Rect overlap = a.intersect(b);
    if (overlap.width <= 0 || overlap.height <= 0) return false;
    final double smaller =
        a.width * a.height < b.width * b.height ? a.width * a.height : b.width * b.height;
    return overlap.width * overlap.height > smaller * 0.22;
  }

  /// 0 at `from`, 1 at `to`, smooth in between.
  double _smooth(double scale, {required double from, required double to}) {
    if (scale <= from) return 0;
    if (scale >= to) return 1;
    final double t = (scale - from) / (to - from);
    return t * t * (3 - 2 * t);
  }

  @override
  bool shouldRepaint(covariant MapPainter oldDelegate) {
    return oldDelegate.style != style ||
        oldDelegate.view.scale != view.scale ||
        oldDelegate.view.x != view.x ||
        oldDelegate.view.y != view.y ||
        oldDelegate.selectedProvince != selectedProvince ||
        oldDelegate.highlightedArmy != highlightedArmy ||
        oldDelegate.marchTarget != marchTarget ||
        oldDelegate.constructionProvince != constructionProvince ||
        oldDelegate.highlightedFleet != highlightedFleet ||
        oldDelegate.seaFleets != seaFleets ||
        oldDelegate.mapMode != mapMode ||
        oldDelegate.supplyTiers != supplyTiers ||
        oldDelegate.populationTiers != populationTiers ||
        oldDelegate.armyTokens != armyTokens ||
        oldDelegate.rasterBase != rasterBase ||
        oldDelegate.owners != owners ||
        oldDelegate.controllers != controllers;
  }
}
