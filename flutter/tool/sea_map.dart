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

void main(List<String> args) {
  final String path = args.isNotEmpty ? args[0] : 'assets/maps/world-aoc.gsmap';
  final String out = args.length > 1 ? args[1] : '../data/provinces/sea-zones.json';
  final double cell = args.length > 2 ? double.parse(args[2]) : 0.5;
  final ProvinceMap map = MapFormat.read(File(path).readAsBytesSync());

  const double west = -180, south = -85, north = 85;
  final double east = 180;
  final int cols = ((east - west) / cell).ceil();
  final int rows = ((north - south) / cell).ceil();
  final Uint8List land = Uint8List(cols * rows);
  stdout.writeln('grid ${cols}x$rows at ${cell}deg');

  // ---- 1. the land, scanline filled from every province ring ----
  for (final ProvinceDefinition p in map.provinces) {
    final int r0 = math.max(0, ((p.minLat - south) / cell).floor());
    final int r1 = math.min(rows - 1, ((p.maxLat - south) / cell).ceil());
    for (int r = r0; r <= r1; r++) {
      final double lat = south + (r + 0.5) * cell;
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
        final int from = math.max(0, ((crossings[k] - west) / cell).floor());
        final int to = math.min(cols - 1, ((crossings[k + 1] - west) / cell).ceil());
        for (int c = from; c <= to; c++) {
          land[r * cols + c] = 1;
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
  final double targetDeg2 = args.length > 3 ? double.parse(args[3]) : 60.0;
  final double spacing = math.sqrt(targetDeg2);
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
      '(target $targetDeg2 deg2, spacing ${spacing.toStringAsFixed(2)}deg)');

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

  // ---- 3c. a name from the water and the zone's place in it ----
  final Map<int, List<double>> waterBox = <int, List<double>>{};
  for (int z = 0; z < zoneWater.length; z++) {
    final List<double> box = waterBox.putIfAbsent(
        zoneWater[z], () => <double>[double.infinity, double.infinity, -double.infinity, -double.infinity]);
    box[0] = math.min(box[0], zoneLon[z]);
    box[1] = math.min(box[1], zoneLat[z]);
    box[2] = math.max(box[2], zoneLon[z]);
    box[3] = math.max(box[3], zoneLat[z]);
  }
  String partOf(int z) {
    final List<double> box = waterBox[zoneWater[z]]!;
    final double fx = box[2] - box[0] < 1e-6 ? 0.5 : (zoneLon[z] - box[0]) / (box[2] - box[0]);
    final double fy = box[3] - box[1] < 1e-6 ? 0.5 : (zoneLat[z] - box[1]) / (box[3] - box[1]);
    final String ns = fy < 0.34 ? 'الشمالي' : (fy > 0.66 ? 'الجنوبي' : 'الأوسط');
    final String we = fx < 0.34 ? 'الغربي' : (fx > 0.66 ? 'الشرقي' : '');
    return we.isEmpty ? ns : '$ns $we';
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
    int points = 0;
    for (final List<double> r in rings) {
      points += r.length ~/ 2;
    }
    totalPoints += points;
    final SeaZone water = SeaZones.byId(zoneWater[zoneId]);
    final String part = partOf(zoneId);
    zones.add(<String, Object>{
      'id': zoneId,
      'water': water.id,
      'name': '${water.name} $part'.trim(),
      'nameArabic': '${water.nameArabic} $part'.trim(),
      'cells': zoneCells[zoneId],
      'neighbours': neighbours[zoneId].toList()..sort(),
      'rings': rings,
    });
  }
  final File file = File(out);
  file.writeAsStringSync(jsonEncode(<String, Object>{'cell': cell, 'zones': zones}));
  stdout.writeln('wrote $out: ${zones.length} zones, $totalPoints points, '
      '${(file.lengthSync() / 1024).round()} KB');
}
