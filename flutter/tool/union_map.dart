// Cleans the play map's outlines: each province is rebuilt from its own ground
// so the seams of the divisions that were merged into it disappear, leaving one
// outline per province the way the reference map draws them.
//
//   dart run tool/union_map.dart [map] [cellDegrees]
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:imperium/src/map/map_format.dart';
import 'package:imperium/src/map/province_definition.dart';
import 'package:imperium/src/map/province_map.dart';

void main(List<String> args) {
  final String path = args.isNotEmpty ? args[0] : '../data/provinces/world-aoc.gsmap';
  final double cell = args.length > 1 ? double.parse(args[1]) : 0.06;
  final ProvinceMap map = MapFormat.read(File(path).readAsBytesSync());
  stdout.writeln('rebuilding ${map.provinces.length} outlines at ${cell}deg');

  for (final ProvinceDefinition p in map.provinces) {
    final List<List<double>> rings = _trace(p, cell);
    if (rings.isEmpty) continue;
    int points = 0;
    for (final List<double> r in rings) {
      points += r.length ~/ 2;
    }
    final Int32List ringStart = Int32List(rings.length);
    final Int32List ringLength = Int32List(rings.length);
    final Float32List flat = Float32List(points * 2);
    int at = 0;
    for (int i = 0; i < rings.length; i++) {
      ringStart[i] = at;
      ringLength[i] = rings[i].length ~/ 2;
      for (int k = 0; k < rings[i].length; k++) {
        flat[at * 2 + k] = rings[i][k];
      }
      at += rings[i].length ~/ 2;
    }
    p.ringStart = ringStart;
    p.ringLength = ringLength;
    p.points = flat;
  }
  File(path).writeAsBytesSync(MapFormat.write(map));
  int points = 0;
  for (final ProvinceDefinition p in map.provinces) {
    points += p.points.length ~/ 2;
  }
  stdout.writeln('wrote $path with $points outline points');
}

List<List<double>> _trace(ProvinceDefinition p, double cell) {
  final double w = p.maxLon - p.minLon;
  final double h = p.maxLat - p.minLat;
  final int cols = math.max(1, (w / cell).ceil() + 2);
  final int rows = math.max(1, (h / cell).ceil() + 2);
  if (cols.toDouble() * rows > 4000000) return _simplifiedRings(p);
  final double lon0 = p.minLon - cell;
  final double lat0 = p.minLat - cell;
  final Uint8List grid = Uint8List(cols * rows);

  // scanline fill of every ring, even-odd
  for (int r = 0; r < rows; r++) {
    final double lat = lat0 + (r + 0.5) * cell;
    final List<double> crossings = <double>[];
    for (int ring = 0; ring < p.ringStart.length; ring++) {
      final int start = p.ringStart[ring] * 2;
      final int count = p.ringLength[ring];
      if (count < 3) continue;
      for (int i = 0, j = count - 1; i < count; j = i++) {
        final double yi = p.points[start + i * 2 + 1];
        final double yj = p.points[start + j * 2 + 1];
        if ((yi > lat) == (yj > lat)) continue;
        final double xi = p.points[start + i * 2];
        final double xj = p.points[start + j * 2];
        crossings.add(xi + (lat - yi) * (xj - xi) / (yj - yi));
      }
    }
    if (crossings.isEmpty) continue;
    crossings.sort();
    for (int k = 0; k + 1 < crossings.length; k += 2) {
      final int from = ((crossings[k] - lon0) / cell).floor();
      final int to = ((crossings[k + 1] - lon0) / cell).ceil();
      for (int c = math.max(0, from); c < math.min(cols, to); c++) {
        grid[r * cols + c] = 1;
      }
    }
  }

  bool inside(int c, int r) {
    if (c < 0 || r < 0 || c >= cols || r >= rows) return false;
    return grid[r * cols + c] != 0;
  }

  // boundary edges, then stitch them into rings
  final Map<int, List<int>> next = <int, List<int>>{};
  int key(int x, int y) => y * (cols + 1) + x;
  void edge(int x1, int y1, int x2, int y2) {
    next.putIfAbsent(key(x1, y1), () => <int>[]).add(key(x2, y2));
  }

  for (int r = 0; r < rows; r++) {
    for (int c = 0; c < cols; c++) {
      if (!inside(c, r)) continue;
      if (!inside(c - 1, r)) edge(c, r, c, r + 1);
      if (!inside(c + 1, r)) edge(c + 1, r + 1, c + 1, r);
      if (!inside(c, r - 1)) edge(c + 1, r, c, r);
      if (!inside(c, r + 1)) edge(c, r + 1, c + 1, r + 1);
    }
  }
  final List<List<double>> rings = <List<double>>[];
  List<double>? largestSpeck;
  double largestSpeckArea = 0;
  while (next.isNotEmpty) {
    final int startKey = next.keys.first;
    final List<double> ring = <double>[];
    int current = startKey;
    int guard = 0;
    while (guard++ < 200000) {
      final int x = current % (cols + 1);
      final int y = current ~/ (cols + 1);
      ring.add(lon0 + x * cell);
      ring.add(lat0 + y * cell);
      final List<int>? outs = next[current];
      if (outs == null || outs.isEmpty) {
        next.remove(current);
        break;
      }
      final int to = outs.removeLast();
      if (outs.isEmpty) next.remove(current);
      if (to == startKey) break;
      current = to;
    }
    List<double> simple = ring.length >= 8 ? _simplify(ring, cell * 1.4) : ring;
    // the grid leaves a staircase along every coast; cutting the corners twice
    // turns it into the soft line the reference map draws
    if (simple.length >= 8) {
      simple = _simplify(_chaikin(_chaikin(simple)), cell * 0.45);
    }
    // drop the specks the tracing leaves along a broken coast and around the
    // small islands, which read as black dots on the map at play zoom
    final double ringArea = _ringArea(simple);
    if (ringArea < cell * cell * 5.5) {
      if (ringArea > largestSpeckArea) {
        largestSpeckArea = ringArea;
        largestSpeck = simple;
      }
      continue;
    }
    rings.add(simple);
  }
  // a province that is nothing but specks keeps its biggest one, so it still
  // has an outline of its own instead of the untouched source geometry
  if (rings.isEmpty && largestSpeck != null) rings.add(largestSpeck);
  return rings;
}

/// Corner cutting on a closed ring: every edge gives two points a quarter of
/// the way in from each end, which rounds a staircase into a curve.
List<double> _chaikin(List<double> pts) {
  final int n = pts.length ~/ 2;
  if (n < 4) return pts;
  final List<double> out = <double>[];
  for (int i = 0; i < n; i++) {
    final int j = (i + 1) % n;
    final double ax = pts[i * 2], ay = pts[i * 2 + 1];
    final double bx = pts[j * 2], by = pts[j * 2 + 1];
    out
      ..add(ax * 0.75 + bx * 0.25)
      ..add(ay * 0.75 + by * 0.25)
      ..add(ax * 0.25 + bx * 0.75)
      ..add(ay * 0.25 + by * 0.75);
  }
  out
    ..add(out[0])
    ..add(out[1]);
  return out;
}

List<double> _simplify(List<double> pts, double tolerance) {
  final int n = pts.length ~/ 2;
  if (n < 4) return pts;
  final List<bool> keep = List<bool>.filled(n, false);
  keep[0] = true;
  keep[n - 1] = true;
  final List<List<int>> stack = <List<int>>[
    <int>[0, n - 1]
  ];
  while (stack.isNotEmpty) {
    final List<int> range = stack.removeLast();
    final int first = range[0], last = range[1];
    final double ax = pts[first * 2], ay = pts[first * 2 + 1];
    final double bx = pts[last * 2], by = pts[last * 2 + 1];
    final double dx = bx - ax, dy = by - ay;
    final double length = math.sqrt(dx * dx + dy * dy);
    double worst = 0;
    int index = -1;
    for (int i = first + 1; i < last; i++) {
      final double px = pts[i * 2], py = pts[i * 2 + 1];
      final double distance = length < 1e-12
          ? math.sqrt((px - ax) * (px - ax) + (py - ay) * (py - ay))
          : ((px - ax) * dy - (py - ay) * dx).abs() / length;
      if (distance > worst) {
        worst = distance;
        index = i;
      }
    }
    if (index >= 0 && worst > tolerance) {
      keep[index] = true;
      stack.add(<int>[first, index]);
      stack.add(<int>[index, last]);
    }
  }
  final List<double> out = <double>[];
  for (int i = 0; i < n; i++) {
    if (!keep[i]) continue;
    out.add(pts[i * 2]);
    out.add(pts[i * 2 + 1]);
  }
  return out;
}

double _ringArea(List<double> ring) {
  double area = 0;
  final int n = ring.length ~/ 2;
  for (int i = 0, j = n - 1; i < n; j = i++) {
    area += ring[j * 2] * ring[i * 2 + 1] - ring[i * 2] * ring[j * 2 + 1];
  }
  return (area / 2).abs();
}

List<List<double>> _simplifiedRings(ProvinceDefinition p) {
  final List<List<double>> rings = <List<double>>[];
  for (int r = 0; r < p.ringStart.length; r++) {
    final int start = p.ringStart[r] * 2;
    final List<double> ring = <double>[];
    for (int k = 0; k < p.ringLength[r] * 2; k++) {
      ring.add(p.points[start + k]);
    }
    if (ring.length >= 6) rings.add(ring);
  }
  return rings;
}
