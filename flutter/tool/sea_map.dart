// Cuts the water into real polygon zones: one closed outline per named sea, so
// the sea can be selected, crossed and fought over the way land provinces are.
// Every cell of a coarse grid that no province covers belongs to the named
// water whose centre is nearest; each zone's cells are then traced into rings.
//
//   dart run tool/sea_map.dart [map] [out] [cellDegrees]
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:imperium/src/map/map_format.dart';
import 'package:imperium/src/map/province_definition.dart';
import 'package:imperium/src/map/province_map.dart';
import 'package:imperium/src/map/sea_zones.dart';

/// Corner cutting: every corner of the traced cell lattice is replaced by two
/// points a quarter along each of its edges, twice over. The result is a closed
/// polygon inside the traced one - it never grows over land - with the stair
/// steps of the half-degree grid gone and the coast left where it was.
List<double> smooth(List<double> ring, int passes) {
  List<double> current = ring;
  for (int pass = 0; pass < passes; pass++) {
    final int n = current.length ~/ 2;
    if (n < 4) return current;
    final List<double> out = <double>[];
    for (int i = 0; i < n; i++) {
      final int j = (i + 1) % n;
      final double x0 = current[i * 2], y0 = current[i * 2 + 1];
      final double x1 = current[j * 2], y1 = current[j * 2 + 1];
      out
        ..add(x0 * 0.75 + x1 * 0.25)
        ..add(y0 * 0.75 + y1 * 0.25)
        ..add(x0 * 0.25 + x1 * 0.75)
        ..add(y0 * 0.25 + y1 * 0.75);
    }
    current = out;
  }
  return current;
}

/// Douglas-Peucker on a closed ring, so a smoothed outline keeps its shape with
/// a fraction of the points.
List<double> simplify(List<double> ring, double tolerance) {
  final int n = ring.length ~/ 2;
  if (n < 5) return ring;
  final List<double> closed = <double>[...ring, ring[0], ring[1]];
  final List<bool> keep = List<bool>.filled(closed.length ~/ 2, false);
  keep[0] = true;
  keep[keep.length - 1] = true;
  final List<List<int>> stack = <List<int>>[
    <int>[0, keep.length - 1]
  ];
  double distance(int at, int a, int b) {
    final double px = closed[at * 2], py = closed[at * 2 + 1];
    final double ax = closed[a * 2], ay = closed[a * 2 + 1];
    final double bx = closed[b * 2], by = closed[b * 2 + 1];
    final double dx = bx - ax, dy = by - ay;
    final double length = dx * dx + dy * dy;
    if (length < 1e-12) {
      final double ex = px - ax, ey = py - ay;
      return ex * ex + ey * ey;
    }
    double t = ((px - ax) * dx + (py - ay) * dy) / length;
    t = t < 0 ? 0 : (t > 1 ? 1 : t);
    final double ex = px - (ax + dx * t), ey = py - (ay + dy * t);
    return ex * ex + ey * ey;
  }

  while (stack.isNotEmpty) {
    final List<int> span = stack.removeLast();
    final int a = span[0], b = span[1];
    double worst = 0;
    int at = -1;
    for (int i = a + 1; i < b; i++) {
      final double d = distance(i, a, b);
      if (d > worst) {
        worst = d;
        at = i;
      }
    }
    if (at >= 0 && worst > tolerance * tolerance) {
      keep[at] = true;
      stack.add(<int>[a, at]);
      stack.add(<int>[at, b]);
    }
  }
  final List<double> out = <double>[];
  for (int i = 0; i < keep.length - 1; i++) {
    if (!keep[i]) continue;
    out
      ..add(closed[i * 2])
      ..add(closed[i * 2 + 1]);
  }
  return out;
}

void main(List<String> args) {
  final String path = args.isNotEmpty ? args[0] : 'assets/maps/world-aoc.gsmap';
  final String out = args.length > 1 ? args[1] : '../data/provinces/sea-zones.json';
  final double cell = args.length > 2 ? double.parse(args[2]) : 0.5;
  final ProvinceMap map = MapFormat.read(File(path).readAsBytesSync());

  const double west = -180, south = -85, north = 85;
  final double east = 180;
  final int cols = ((east - west) / cell).ceil();
  final int rows = ((north - south) / cell).ceil();
  stdout.writeln('grid ${cols}x$rows at ${cell}deg');

  // ---- 1. the land: a cell is land when a province's outline holds its centre ----
  // A scanline across every ring flooded the enclosed seas (the Mediterranean,
  // the Black Sea, the Baltic, the Caspian), so each cell is tested against the
  // outlines themselves, with a coarse tile index to keep it cheap.
  const double tile = 5.0;
  final int tileCols = ((east - west) / tile).ceil();
  final int tileRows = ((north - south) / tile).ceil();
  final List<List<ProvinceDefinition>> byTile =
      List<List<ProvinceDefinition>>.generate(tileCols * tileRows, (_) => <ProvinceDefinition>[]);
  for (final ProvinceDefinition p in map.provinces) {
    final int c0 = math.max(0, ((p.minLon - west) / tile).floor());
    final int c1 = math.min(tileCols - 1, ((p.maxLon - west) / tile).floor());
    final int r0 = math.max(0, ((p.minLat - south) / tile).floor());
    final int r1 = math.min(tileRows - 1, ((p.maxLat - south) / tile).floor());
    for (int r = r0; r <= r1; r++) {
      for (int c = c0; c <= c1; c++) {
        byTile[r * tileCols + c].add(p);
      }
    }
  }
  bool insideProvince(ProvinceDefinition p, double lon, double lat) {
    if (lon < p.minLon || lon > p.maxLon || lat < p.minLat || lat > p.maxLat) return false;
    for (int r = 0; r < p.ringStart.length; r++) {
      final int start = p.ringStart[r] * 2;
      final int count = p.ringLength[r];
      bool inside = false;
      for (int i = 0, j = count - 1; i < count; j = i++) {
        final double xi = p.points[start + i * 2], yi = p.points[start + i * 2 + 1];
        final double xj = p.points[start + j * 2], yj = p.points[start + j * 2 + 1];
        if ((yi > lat) != (yj > lat) && lon < xi + (lat - yi) * (xj - xi) / (yj - yi)) {
          inside = !inside;
        }
      }
      if (inside) return true;
    }
    return false;
  }
  final Uint8List land = Uint8List(cols * rows);
  for (int r = 0; r < rows; r++) {
    final double lat = south + (r + 0.5) * cell;
    final int tr = ((lat - south) / tile).floor().clamp(0, tileRows - 1);
    for (int c = 0; c < cols; c++) {
      final double lon = west + (c + 0.5) * cell;
      final int tc = ((lon - west) / tile).floor().clamp(0, tileCols - 1);
      for (final ProvinceDefinition p in byTile[tr * tileCols + tc]) {
        if (insideProvince(p, lon, lat)) {
          land[r * cols + c] = 1;
          break;
        }
      }
    }
  }
  int landCells = 0;
  for (int i = 0; i < land.length; i++) {
    landCells += land[i];
  }
  stdout.writeln('land cells $landCells of ${land.length}');

  // ---- 1b. drop the inland puddles ----
  // A cell centre can fall in the sliver between two traced outlines, which
  // leaves one-cell "water" inland; those puddles are not sea, so every water
  // component smaller than a handful of cells is put back to land.
  {
    final Uint8List seen = Uint8List(cols * rows);
    final List<int> stack = <int>[];
    for (int i = 0; i < cols * rows; i++) {
      if (land[i] != 0 || seen[i] != 0) continue;
      stack..clear()..add(i);
      seen[i] = 1;
      final List<int> component = <int>[];
      while (stack.isNotEmpty) {
        final int at = stack.removeLast();
        component.add(at);
        final int r = at ~/ cols, c = at % cols;
        for (final List<int> step in <List<int>>[
          <int>[1, 0], <int>[-1, 0], <int>[0, 1], <int>[0, -1]
        ]) {
          final int nc = c + step[0], nr = r + step[1];
          if (nc < 0 || nr < 0 || nc >= cols || nr >= rows) continue;
          final int nAt = nr * cols + nc;
          if (land[nAt] != 0 || seen[nAt] != 0) continue;
          seen[nAt] = 1;
          stack.add(nAt);
        }
      }
      if (component.length < 8) {
        for (final int at in component) {
          land[at] = 1;
        }
      }
    }
  }

  // ---- 2. every water cell belongs to the nearest named water ----
  final Int16List owner = Int16List(cols * rows)..fillRange(0, cols * rows, -1);
  for (int r = 0; r < rows; r++) {
    final double lat = south + (r + 0.5) * cell;
    for (int c = 0; c < cols; c++) {
      if (land[r * cols + c] != 0) continue;
      final double lon = west + (c + 0.5) * cell;
      int best = -1;
      double bestDistance = double.infinity;
      for (final SeaZone z in SeaZones.all) {
        final double dLon = (z.lon - lon) * math.cos(lat * math.pi / 180);
        final double dLat = z.lat - lat;
        final double d = dLon * dLon + dLat * dLat;
        if (d < bestDistance) {
          bestDistance = d;
          best = z.id;
        }
      }
      owner[r * cols + c] = best;
    }
  }

  // ---- 3. cut each named water into zones of bounded size ----
  // One ocean is not a province a player crosses in turns. Each water gets a
  // lattice of seeds spaced so a zone covers about the ground a big land
  // province does, jittered so the borders read as a chart and not as a grid,
  // and every cell goes to its nearest seed of the same water: the borders
  // between zones are the midlines between seeds.
  final double targetDeg2 = args.length > 3 ? double.parse(args[3]) : 90.0;
  final double inlandDeg2 = args.length > 4 ? double.parse(args[4]) : 25.0;
  final Int32List zoneOf = Int32List(cols * rows)..fillRange(0, cols * rows, -1);
  final List<int> zoneWater = <int>[];
  final List<double> zoneLon = <double>[], zoneLat = <double>[];
  final List<int> zoneCells = <int>[];
  final math.Random random = math.Random(1936);
  final Map<int, List<int>> cellsOfWater = <int, List<int>>{};
  for (int i = 0; i < cols * rows; i++) {
    final int w = owner[i];
    if (w < 0) continue;
    cellsOfWater.putIfAbsent(w, () => <int>[]).add(i);
  }
  cellsOfWater.forEach((int water, List<int> cells) {
    final SeaZone waterZone = SeaZones.byId(water);
    final bool enclosed = waterZone.ocean == SeaOceans.inland ||
        waterZone.name == 'Mediterranean';
    final double spacing = math.sqrt(enclosed ? inlandDeg2 : targetDeg2);
    double minLon = double.infinity, minLat = double.infinity;
    double maxLon = -double.infinity, maxLat = -double.infinity;
    for (final int at in cells) {
      final double lon = west + (at % cols + 0.5) * cell;
      final double lat = south + (at ~/ cols + 0.5) * cell;
      minLon = math.min(minLon, lon);
      maxLon = math.max(maxLon, lon);
      minLat = math.min(minLat, lat);
      maxLat = math.max(maxLat, lat);
    }
    final List<List<double>> seeds = <List<double>>[];
    for (double lat = minLat; lat <= maxLat + spacing; lat += spacing) {
      for (double lon = minLon; lon <= maxLon + spacing; lon += spacing) {
        seeds.add(<double>[
          lon + (random.nextDouble() - 0.5) * spacing * 0.7,
          lat + (random.nextDouble() - 0.5) * spacing * 0.7,
        ]);
      }
    }
    final List<int> first = List<int>.filled(seeds.length, 0);
    final List<int> count = List<int>.filled(seeds.length, 0);
    final List<double> lonSum = List<double>.filled(seeds.length, 0);
    final List<double> latSum = List<double>.filled(seeds.length, 0);
    for (int i = 0; i < seeds.length; i++) {
      first[i] = zoneWater.length + i;
    }
    for (final int at in cells) {
      final double lon = west + (at % cols + 0.5) * cell;
      final double lat = south + (at ~/ cols + 0.5) * cell;
      int best = 0;
      double bestDistance = double.infinity;
      for (int i = 0; i < seeds.length; i++) {
        final double dLon = (seeds[i][0] - lon) * math.cos(lat * math.pi / 180);
        final double dLat = seeds[i][1] - lat;
        final double d = dLon * dLon + dLat * dLat;
        if (d < bestDistance) {
          bestDistance = d;
          best = i;
        }
      }
      zoneOf[at] = first[best];
      count[best]++;
      lonSum[best] += lon;
      latSum[best] += lat;
    }
    for (int i = 0; i < seeds.length; i++) {
      // a seed that took no cell (land swallowed it) is not a province
      zoneWater.add(water);
      zoneLon.add(count[i] == 0 ? seeds[i][0] : lonSum[i] / count[i]);
      zoneLat.add(count[i] == 0 ? seeds[i][1] : latSum[i] / count[i]);
      zoneCells.add(count[i]);
    }
  });
  // drop the empty seeds and renumber
  final List<int> keep = <int>[];
  for (int z = 0; z < zoneWater.length; z++) {
    if (zoneCells[z] > 0) keep.add(z);
  }
  final Map<int, int> renumber = <int, int>{};
  for (int i = 0; i < keep.length; i++) {
    renumber[keep[i]] = i;
  }
  for (int i = 0; i < cols * rows; i++) {
    final int z = zoneOf[i];
    if (z < 0) continue;
    zoneOf[i] = renumber[z] ?? -1;
  }
  final List<int> keptWater = <int>[], keptCells = <int>[];
  final List<double> keptLon = <double>[], keptLat = <double>[];
  for (final int z in keep) {
    keptWater.add(zoneWater[z]);
    keptCells.add(zoneCells[z]);
    keptLon.add(zoneLon[z]);
    keptLat.add(zoneLat[z]);
  }
  zoneWater
    ..clear()
    ..addAll(keptWater);
  zoneCells
    ..clear()
    ..addAll(keptCells);
  zoneLon
    ..clear()
    ..addAll(keptLon);
  zoneLat
    ..clear()
    ..addAll(keptLat);
  stdout.writeln('subdivided into ${zoneWater.length} sea provinces '
      '(open water $targetDeg2 deg2, enclosed $inlandDeg2 deg2)');

  // ---- 3b. adjacency from shared edges ----
  final List<Set<int>> neighbours =
      List<Set<int>>.generate(zoneWater.length, (_) => <int>{});
  for (int r = 0; r < rows; r++) {
    for (int c = 0; c < cols; c++) {
      final int a = zoneOf[r * cols + c];
      if (a < 0) continue;
      if (c + 1 < cols) {
        final int b = zoneOf[r * cols + c + 1];
        if (b >= 0 && b != a) {
          neighbours[a].add(b);
          neighbours[b].add(a);
        }
      }
      if (r + 1 < rows) {
        final int b = zoneOf[(r + 1) * cols + c];
        if (b >= 0 && b != a) {
          neighbours[a].add(b);
          neighbours[b].add(a);
        }
      }
    }
  }

  // ---- 3c. a name from the nearest real water ----
  // A sea province is called what a sailor would call that water: the nearest
  // named sea, gulf, bay, strait or basin in data/mappings/sea-features.json.
  // Two zones of the same water can fall to the same feature, so the second one
  // takes the compass word that says which side of it the zone lies on, and if
  // that is taken too it counts up. No two zones ever share a label.
  final String featurePath =
      args.length > 5 ? args[5] : '../data/mappings/sea-features.json';
  final List<Map<String, dynamic>> features = <Map<String, dynamic>>[];
  if (File(featurePath).existsSync()) {
    final Map<String, dynamic> doc =
        jsonDecode(File(featurePath).readAsStringSync()) as Map<String, dynamic>;
    for (final dynamic f in (doc['features'] as List<dynamic>)) {
      features.add((f as Map).cast<String, dynamic>());
    }
  }
  stdout.writeln('features: ${features.length} from $featurePath');
  if (features.isEmpty) {
    stderr.writeln('no sea features: the zones would have no names');
  }
  // A feature point can land on a cell the mask calls dry: a strait is narrower
  // than half a degree, a bay is a notch in the coast. Each feature is moved to
  // the nearest water cell so the name still points at water, and a feature
  // that had to travel a long way is reported, because that one is a mistake in
  // the list rather than a narrow channel.
  final List<double> featureLon = <double>[];
  final List<double> featureLat = <double>[];
  final List<double> featureReach = <double>[];
  for (final Map<String, dynamic> f in features) {
    double lon = (f['lon'] as num).toDouble();
    double lat = (f['lat'] as num).toDouble();
    final int c0 = ((lon - west) / cell).floor();
    final int r0 = ((lat - south) / cell).floor();
    bool wet(int c, int r) =>
        c >= 0 && r >= 0 && c < cols && r < rows && land[r * cols + c] == 0;
    if (!wet(c0, r0)) {
      int bestC = c0, bestR = r0, bestStep = 1 << 30;
      for (int radius = 1; radius <= 40 && bestStep == 1 << 30; radius++) {
        for (int dr = -radius; dr <= radius; dr++) {
          for (int dc = -radius; dc <= radius; dc++) {
            if (dr.abs() != radius && dc.abs() != radius) continue;
            if (!wet(c0 + dc, r0 + dr)) continue;
            final int step = dc.abs() + dr.abs();
            if (step < bestStep) {
              bestStep = step;
              bestC = c0 + dc;
              bestR = r0 + dr;
            }
          }
        }
      }
      if (bestStep != 1 << 30) {
        lon = west + (bestC + 0.5) * cell;
        lat = south + (bestR + 0.5) * cell;
        if (bestStep > 3) {
          stdout.writeln('   moved ${f['latin']} $bestStep cells to water');
        }
      } else {
        stdout.writeln('   no water near ${f['latin']}');
      }
    }
    featureLon.add(lon);
    featureLat.add(lat);
    // How far a feature's name carries. A strait is a few miles of water and
    // names only what is next to it; a sea names a whole stretch of ocean. A
    // zone goes to the feature it lies deepest inside, not the one merely
    // nearest, so the middle of the Mediterranean is not called after Messina.
    final String kind = '${f['latin']}';
    final double reach;
    if (kind.contains('Strait') ||
        kind.contains('Channel') ||
        kind.contains('Sound') ||
        kind.contains('Belt') ||
        kind.contains('Passage') ||
        kind.contains('Bosporus') ||
        kind.contains('Firth')) {
      reach = 0.7;
    } else if (kind.contains('Gulf') ||
        kind.contains('Bay') ||
        kind.contains('Bight')) {
      reach = 2.2;
    } else if (kind.contains('Basin') ||
        kind.contains('Plain') ||
        kind.contains('Ridge') ||
        kind.contains('Deep') ||
        kind.contains('Rise') ||
        kind.contains('Trench') ||
        kind.contains('Abyssal')) {
      reach = 9.0;
    } else {
      reach = 5.0;
    }
    featureReach.add(reach);
  }

  final List<String> zoneNameLatin = List<String>.filled(zoneWater.length, '');
  final List<String> zoneNameArabic = List<String>.filled(zoneWater.length, '');
  if (features.isNotEmpty) {
    const List<List<String>> compass = <List<String>>[
      <String>['Northern', 'الشمالي'],
      <String>['Southern', 'الجنوبي'],
      <String>['Eastern', 'الشرقي'],
      <String>['Western', 'الغربي'],
      <String>['North Eastern', 'الشمالي الشرقي'],
      <String>['North Western', 'الشمالي الغربي'],
      <String>['South Eastern', 'الجنوبي الشرقي'],
      <String>['South Western', 'الجنوبي الغربي'],
      <String>['Central', 'الأوسط'],
    ];
    final Set<String> usedLatin = <String>{};
    final Set<String> usedArabic = <String>{};
    for (int z = 0; z < zoneWater.length; z++) {
      final List<int> order = List<int>.generate(features.length, (int i) => i);
      double distanceTo(int i) {
        final double dLon =
            (featureLon[i] - zoneLon[z]) * math.cos(zoneLat[z] * math.pi / 180);
        final double dLat = featureLat[i] - zoneLat[z];
        return (dLon * dLon + dLat * dLat) / (featureReach[i] * featureReach[i]);
      }
      order.sort((int a, int b) => distanceTo(a).compareTo(distanceTo(b)));
      final Map<String, dynamic> near = features[order.first];
      final double dLon = zoneLon[z] - featureLon[order.first];
      final double dLat = zoneLat[z] - featureLat[order.first];
      final List<int> sides = <int>[];
      if (dLat.abs() > 0.5) sides.add(dLat > 0 ? 0 : 1);
      if (dLon.abs() > 0.5) sides.add(dLon > 0 ? 2 : 3);
      if (sides.length == 2) {
        sides.add(dLat > 0 ? (dLon > 0 ? 4 : 5) : (dLon > 0 ? 6 : 7));
      }
      final List<int> tryOrder = <int>[...sides, for (int i = 0; i < 9; i++) i];
      String latin = '';
      String arabic = '';
      for (int attempt = 0; attempt < 60; attempt++) {
        final String suffixLatin;
        final String suffixArabic;
        if (attempt == 0) {
          suffixLatin = '';
          suffixArabic = '';
        } else {
          final int pick = tryOrder[(attempt - 1) % tryOrder.length];
          final int round = (attempt - 1) ~/ tryOrder.length;
          final String base = round == 0 ? '' : ' ${round + 1}';
          suffixLatin = ' ${compass[pick][0]}$base';
          suffixArabic = ' ${compass[pick][1]}$base';
        }
        final String candidateLatin = '${near['latin']}$suffixLatin';
        final String candidateArabic = '${near['arabic']}$suffixArabic';
        if (!usedLatin.contains(candidateLatin) &&
            !usedArabic.contains(candidateArabic)) {
          latin = candidateLatin;
          arabic = candidateArabic;
          break;
        }
      }
      usedLatin.add(latin);
      usedArabic.add(arabic);
      zoneNameLatin[z] = latin;
      zoneNameArabic[z] = arabic;
    }
    stdout.writeln(
        'names: ${usedLatin.length} distinct labels for ${zoneWater.length} zones');
  }

  // ---- 4. trace each zone's cells into rings ----
  final List<Map<String, Object>> zones = <Map<String, Object>>[];
  int totalPoints = 0;
  for (int zoneId = 0; zoneId < zoneWater.length; zoneId++) {
    bool has(int c, int r) {
      if (c < 0 || r < 0 || c >= cols || r >= rows) return false;
      return zoneOf[r * cols + c] == zoneId;
    }

    final Map<int, List<int>> next = <int, List<int>>{};
    int key(int x, int y) => y * (cols + 1) + x;
    void edge(int x1, int y1, int x2, int y2) =>
        next.putIfAbsent(key(x1, y1), () => <int>[]).add(key(x2, y2));
    for (int r = 0; r < rows; r++) {
      for (int c = 0; c < cols; c++) {
        if (!has(c, r)) continue;
        if (!has(c - 1, r)) edge(c, r, c, r + 1);
        if (!has(c + 1, r)) edge(c + 1, r + 1, c + 1, r);
        if (!has(c, r - 1)) edge(c + 1, r, c, r);
        if (!has(c, r + 1)) edge(c, r + 1, c + 1, r + 1);
      }
    }
    final List<List<double>> rings = <List<double>>[];
    while (next.isNotEmpty) {
      final int startKey = next.keys.first;
      final List<double> ring = <double>[];
      int current = startKey;
      int guard = 0;
      while (guard++ < 400000) {
        final int x = current % (cols + 1);
        final int y = current ~/ (cols + 1);
        ring.add(double.parse((west + x * cell).toStringAsFixed(3)));
        ring.add(double.parse((south + y * cell).toStringAsFixed(3)));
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
      if (ring.length >= 8) rings.add(ring);
    }
    final List<List<double>> shaped = <List<double>>[];
    for (final List<double> r in rings) {
      shaped.add(simplify(smooth(r, 2), 0.04));
    }
    int points = 0;
    for (final List<double> r in shaped) {
      points += r.length ~/ 2;
    }
    totalPoints += points;
    final SeaZone water = SeaZones.byId(zoneWater[zoneId]);
    zones.add(<String, Object>{
      'id': zoneId,
      'water': water.id,
      'name': zoneNameLatin[zoneId],
      'nameArabic': zoneNameArabic[zoneId],
      'cells': zoneCells[zoneId],
      'neighbours': neighbours[zoneId].toList()..sort(),
      'rings': shaped,
    });
  }
  // the cell grid itself, run-length encoded: the exact answer to "which sea is
  // this point in", with no polygon parity involved
  final List<List<int>> runs = <List<int>>[];
  for (int r = 0; r < rows; r++) {
    int c = 0;
    while (c < cols) {
      final int v = zoneOf[r * cols + c];
      int n = 1;
      while (c + n < cols && zoneOf[r * cols + c + n] == v) {
        n++;
      }
      runs.add(<int>[v, n]);
      c += n;
    }
  }
  final File file = File(out);
  file.writeAsStringSync(jsonEncode(<String, Object>{
    'cell': cell,
    'west': west,
    'south': south,
    'cols': cols,
    'rows': rows,
    'runs': runs,
    'zones': zones,
  }));
  stdout.writeln('wrote $out: ${zones.length} zones, $totalPoints points, '
      '${(file.lengthSync() / 1024).round()} KB');
}
