// Builds the hand-drawn-style map set: the real 4,558 provinces merged into
// large chunks inside each country, the way the reference map reads. The
// geometry stays ours - every outline is the union of the real provinces that
// make it up - and the source map is left untouched so it still loads.
//
//   dart run tool/merge_map.dart [source] [output]
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:imperium/src/map/map_format.dart';
import 'package:imperium/src/map/province_definition.dart';
import 'package:imperium/src/map/province_map.dart';

void main(List<String> args) {
  final String source = args.isNotEmpty ? args[0] : '../data/provinces/world-2026.gsmap';
  final String output = args.length > 1 ? args[1] : '../data/provinces/world-aoc.gsmap';
  final ProvinceMap map = MapFormat.read(File(source).readAsBytesSync());
  stdout.writeln('source: ${map.provinces.length} provinces, ${map.nations.length} nations');

  // ---- 1. group each nation's provinces into chunks ----------------------
  final Map<int, List<int>> byNation = <int, List<int>>{};
  for (final ProvinceDefinition p in map.provinces) {
    byNation.putIfAbsent(p.nationId, () => <int>[]).add(p.id);
  }

  final List<List<int>> groups = <List<int>>[];
  for (final MapEntry<int, List<int>> entry in byNation.entries) {
    final List<int> members = entry.value;
    final int n = members.length;
    if (n <= 1) {
      groups.add(members);
      continue;
    }
    final int k = math.max(1, math.sqrt(n).round());
    final int target = (n / k).ceil();
    final Set<int> left = members.toSet();
    while (left.isNotEmpty) {
      // start from the province with the most unclustered neighbours, so the
      // chunks come out compact instead of snake-shaped
      int seed = left.first;
      int best = -1;
      for (final int id in left) {
        int score = 0;
        for (final int nb in map.neighbors(id)) {
          if (left.contains(nb)) score++;
        }
        if (score > best) {
          best = score;
          seed = id;
        }
      }
      final List<int> chunk = <int>[seed];
      left.remove(seed);
      final List<int> frontier = <int>[seed];
      while (chunk.length < target && frontier.isNotEmpty) {
        final int current = frontier.removeAt(0);
        for (final int nb in map.neighbors(current)) {
          if (!left.contains(nb)) continue;
          if (chunk.length >= target) break;
          left.remove(nb);
          chunk.add(nb);
          frontier.add(nb);
        }
      }
      groups.add(chunk);
    }
  }

  // ---- 2. build one province out of each chunk ---------------------------
  final List<int> ownerOfOld = List<int>.filled(map.provinces.length, -1);
  final List<ProvinceDefinition> merged = <ProvinceDefinition>[];
  for (int g = 0; g < groups.length; g++) {
    final List<int> members = groups[g];
    final ProvinceDefinition lead = members
        .map((int id) => map.provinces[id])
        .reduce((ProvinceDefinition a, ProvinceDefinition b) => b.areaDeg2 > a.areaDeg2 ? b : a);
    int ringCount = 0;
    int pointCount = 0;
    for (final int id in members) {
      ringCount += map.provinces[id].ringStart.length;
      pointCount += map.provinces[id].points.length ~/ 2;
    }
    final Int32List ringStart = Int32List(ringCount);
    final Int32List ringLength = Int32List(ringCount);
    final Float32List points = Float32List(pointCount * 2);
    int ring = 0;
    int at = 0;
    double minLon = double.infinity, minLat = double.infinity;
    double maxLon = -double.infinity, maxLat = -double.infinity;
    double weight = 0, lonSum = 0, latSum = 0;
    int population = 0;
    int flags = 0;
    double area = 0;
    final List<double> religion = List<double>.filled(ReligionSlot.count, 0);
    for (final int id in members) {
      final ProvinceDefinition p = map.provinces[id];
      population += p.population;
      flags |= p.flags;
      area += p.areaDeg2;
      final double w = p.areaDeg2 > 0 ? p.areaDeg2 : 1;
      weight += w;
      lonSum += p.centerLon * w;
      latSum += p.centerLat * w;
      for (int s = 0; s < ReligionSlot.count; s++) {
        religion[s] += p.religion[s] * w;
      }
      minLon = math.min(minLon, p.minLon);
      minLat = math.min(minLat, p.minLat);
      maxLon = math.max(maxLon, p.maxLon);
      maxLat = math.max(maxLat, p.maxLat);
      for (int r = 0; r < p.ringStart.length; r++) {
        ringStart[ring] = at;
        ringLength[ring] = p.ringLength[r];
        final int start = p.ringStart[r] * 2;
        for (int k = 0; k < p.ringLength[r] * 2; k++) {
          points[(at * 2) + k] = p.points[start + k];
        }
        at += p.ringLength[r];
        ring++;
      }
    }
    final ProvinceDefinition out = ProvinceDefinition()
      ..id = merged.length
      ..nationId = lead.nationId
      ..adm1Code = lead.adm1Code
      ..name = lead.name
      ..nameArabic = lead.nameArabic.isNotEmpty ? lead.nameArabic : lead.name
      ..centerLon = weight > 0 ? lonSum / weight : lead.centerLon
      ..centerLat = weight > 0 ? latSum / weight : lead.centerLat
      ..minLon = minLon
      ..minLat = minLat
      ..maxLon = maxLon
      ..maxLat = maxLat
      ..ringStart = ringStart
      ..ringLength = ringLength
      ..points = points
      ..areaDeg2 = area
      ..flags = flags
      ..population = population
      ..religion = Uint8List(ReligionSlot.count);
    for (int s = 0; s < ReligionSlot.count; s++) {
      final double share = weight > 0 ? religion[s] / weight : 0;
      out.religion[s] = share.clamp(0, 100).round();
    }
    for (final int id in members) {
      ownerOfOld[id] = out.id;
    }
    merged.add(out);
  }

  // ---- 3. rebuild the adjacency between the merged provinces -------------
  final List<Set<int>> adjacent = List<Set<int>>.generate(merged.length, (_) => <int>{});
  for (int id = 0; id < map.provinces.length; id++) {
    final int a = ownerOfOld[id];
    for (final int nb in map.neighbors(id)) {
      final int b = ownerOfOld[nb];
      if (a == b) continue;
      adjacent[a].add(b);
      adjacent[b].add(a);
    }
  }
  final Int32List adjacencyStart = Int32List(merged.length + 1);
  int edges = 0;
  for (int i = 0; i < merged.length; i++) {
    adjacencyStart[i] = edges;
    edges += adjacent[i].length;
  }
  adjacencyStart[merged.length] = edges;
  final Int32List adjacencyIds = Int32List(edges);
  int at = 0;
  for (int i = 0; i < merged.length; i++) {
    final List<int> sorted = adjacent[i].toList()..sort();
    for (final int nb in sorted) {
      adjacencyIds[at++] = nb;
    }
  }

  // ---- 4. capitals follow their province into its chunk ------------------
  final ProvinceMap out = ProvinceMap()
    ..era = map.era
    ..version = map.version
    ..nations = map.nations
    ..provinces = merged
    ..minLon = map.minLon
    ..minLat = map.minLat
    ..maxLon = map.maxLon
    ..maxLat = map.maxLat
    ..sourceNote = 'Merged from world-2026.gsmap into large provinces';
  for (final NationDefinition nation in out.nations) {
    if (nation.capitalProvince >= 0 && nation.capitalProvince < ownerOfOld.length) {
      nation.capitalProvince = ownerOfOld[nation.capitalProvince];
    }
  }
  out.buildIndexes(adjacencyStart, adjacencyIds);

  File(output).writeAsBytesSync(MapFormat.write(out));
  stdout.writeln('wrote $output: ${out.provinces.length} provinces, ${edges ~/ 2} borders');
  final Map<int, int> counts = <int, int>{};
  for (final ProvinceDefinition p in out.provinces) {
    counts[p.nationId] = (counts[p.nationId] ?? 0) + 1;
  }
  final List<int> sizes = counts.values.toList()..sort();
  stdout.writeln('provinces per nation: median ${sizes[sizes.length ~/ 2]}, '
      'largest ${sizes.last}, nations with one province ${sizes.where((int s) => s == 1).length}');
}
