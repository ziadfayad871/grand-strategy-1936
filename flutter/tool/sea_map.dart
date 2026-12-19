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

  // ---- 3. trace each zone's cells into rings ----
  final List<Map<String, Object>> zones = <Map<String, Object>>[];
  int totalPoints = 0;
  for (final SeaZone zone in SeaZones.all) {
    bool has(int c, int r) {
      if (c < 0 || r < 0 || c >= cols || r >= rows) return false;
      return owner[r * cols + c] == zone.id;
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
    zones.add(<String, Object>{
      'id': zone.id,
      'name': zone.name,
      'nameArabic': zone.nameArabic,
      'rings': rings,
    });
  }
  final File file = File(out);
  file.writeAsStringSync(jsonEncode(<String, Object>{'cell': cell, 'zones': zones}));
  stdout.writeln('wrote $out: ${zones.length} zones, $totalPoints points, '
      '${(file.lengthSync() / 1024).round()} KB');
}
