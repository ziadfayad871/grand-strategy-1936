// Builds the play map set from our own geodata at the level the reference uses:
// one province per real first-level division (Iraq's eighteen governorates,
// Egypt's twenty-seven, and so on). Nothing is invented and no other map is
// copied - the outlines are our provinces with the coastline simplified, and the
// specks that make the map noisy are folded into the neighbour they touch.
//
//   dart run tool/build_map.dart [source] [output] [toleranceDegrees] [density]
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:imperium/src/map/map_format.dart';
import 'package:imperium/src/map/province_definition.dart';
import 'package:imperium/src/map/province_map.dart';

void main(List<String> args) {
  final String source = args.isNotEmpty ? args[0] : '../data/provinces/world-2026.gsmap';
  final String output = args.length > 1 ? args[1] : '../data/provinces/world-aoc.gsmap';
  final double tolerance = args.length > 2 ? double.parse(args[2]) : 0.03;
  // How many provinces a country of n first-level divisions ends up with:
  // sqrt(n) * density, which is the density the reference map shows.
  final double density = args.length > 3 ? double.parse(args[3]) : 1.6;
  final ProvinceMap map = MapFormat.read(File(source).readAsBytesSync());
  stdout.writeln('source: ${map.provinces.length} provinces, ${map.nations.length} nations');

  // ---- 1. fold the specks into a neighbour ------------------------------
  // A province under this area is a rock or a scrap of a city: it keeps its
  // ground by joining the neighbour it shares the longest border with. Islands
  // with no land neighbour keep their own province, because they are places.
  final List<int> into = List<int>.generate(map.provinces.length, (int i) => i);

  // ---- 0. group each country's first-level divisions into map provinces ----
  final Map<int, List<int>> byNation = <int, List<int>>{};
  for (final ProvinceDefinition p in map.provinces) {
    byNation.putIfAbsent(p.nationId, () => <int>[]).add(p.id);
  }
  for (final List<int> members in byNation.values) {
    final int n = members.length;
    if (n <= 2) continue;
    final int k = math.max(1, math.min(n, (math.sqrt(n) * density).round()));
    final int target = (n / k).ceil();
    final Set<int> left = members.toSet();
    while (left.isNotEmpty) {
      // seed from the biggest division left, so the province carries a real
      // name from the principal governorate instead of a frontier scrap
      int seed = left.first;
      double bestArea = -1;
      for (final int id in left) {
        final double area = map.provinces[id].areaDeg2;
        if (area > bestArea) {
          bestArea = area;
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
      for (int i = 1; i < chunk.length; i++) {
        final int a = chunk[i];
        final int b = seed;
        if (a != b) into[a] = b;
      }
    }
  }

  int find(int a) {
    while (into[a] != a) {
      into[a] = into[into[a]];
      a = into[a];
    }
    return a;
  }

  // after grouping, the specks are already inside a province; this catches the
  // ones that survived on their own
  const double speckArea = 0.02;
  for (final ProvinceDefinition p in map.provinces) {
    if (p.areaDeg2 >= speckArea) continue;
    int best = -1;
    double bestArea = 0;
    for (final int nb in map.neighbors(p.id)) {
      final ProvinceDefinition other = map.provinces[nb];
      if (other.nationId != p.nationId) continue;
      if (other.areaDeg2 > bestArea) {
        bestArea = other.areaDeg2;
        best = nb;
      }
    }
    if (best < 0) continue; // an island on its own: keep it
    final int a = find(p.id);
    final int b = find(best);
    if (a != b) into[a] = b;
  }

  final Map<int, List<int>> groups = <int, List<int>>{};
  for (final ProvinceDefinition p in map.provinces) {
    groups.putIfAbsent(find(p.id), () => <int>[]).add(p.id);
  }
  final List<int> rootOfOld = List<int>.filled(map.provinces.length, -1);
  final List<ProvinceDefinition> merged = <ProvinceDefinition>[];
  final List<int> roots = groups.keys.toList()..sort();

  // ---- 2. simplify every ring and build the merged provinces ------------
  List<double> simplify(List<double> pts) {
    if (pts.length < 8) return pts;
    final int n = pts.length ~/ 2;
    final List<bool> keep = List<bool>.filled(n, false);
    keep[0] = true;
    keep[n - 1] = true;
    final List<List<int>> stack = <List<int>>[
      <int>[0, n - 1]
    ];
    while (stack.isNotEmpty) {
      final List<int> range = stack.removeLast();
      final int first = range[0];
      final int last = range[1];
      double worst = 0;
      int index = -1;
      final double ax = pts[first * 2], ay = pts[first * 2 + 1];
      final double bx = pts[last * 2], by = pts[last * 2 + 1];
      final double dx = bx - ax, dy = by - ay;
      final double length = math.sqrt(dx * dx + dy * dy);
      for (int i = first + 1; i < last; i++) {
        final double px = pts[i * 2], py = pts[i * 2 + 1];
        double distance;
        if (length < 1e-12) {
          distance = math.sqrt((px - ax) * (px - ax) + (py - ay) * (py - ay));
        } else {
          distance = ((px - ax) * dy - (py - ay) * dx).abs() / length;
        }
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

  for (final int root in roots) {
    final List<int> members = groups[root]!;
    final List<ProvinceDefinition> sorted = members
        .map((int id) => map.provinces[id])
        .toList()
      ..sort((ProvinceDefinition a, ProvinceDefinition b) => b.areaDeg2.compareTo(a.areaDeg2));
    final NationDefinition? country =
        map.provinces[members.first].nationId < map.nations.length
            ? map.nations[map.provinces[members.first].nationId]
            : null;
    // A province named after its own country reads as a mistake on the map, so
    // the name comes from the biggest division that is not the country's name.
    const List<String> generic = <String>[
      'northern', 'southern', 'eastern', 'western', 'central', 'north', 'south',
      'east', 'west', 'upper', 'lower', 'interior', 'coastal', 'border',
      'borders', 'region', 'province', 'district', 'department', 'state',
    ];
    bool isFragment(String name) {
      final List<String> words = name
          .toLowerCase()
          .replaceAll(RegExp(r'[^a-z ]'), ' ')
          .split(' ')
          .where((String w) => w.isNotEmpty)
          .toList();
      if (words.isEmpty) return true;
      return words.every(generic.contains);
    }

    bool sameCountry(ProvinceDefinition p) =>
        country != null &&
        (p.name.toLowerCase() == country.name.toLowerCase() ||
            (country.nameArabic.isNotEmpty && p.nameArabic == country.nameArabic));

    ProvinceDefinition lead = sorted.first;
    for (final ProvinceDefinition candidate in sorted) {
      if (sameCountry(candidate) || isFragment(candidate.name)) continue;
      lead = candidate;
      break;
    }
    final bool nameless = sameCountry(lead) || isFragment(lead.name);
    final List<List<double>> rings = <List<double>>[];
    double minLon = double.infinity, minLat = double.infinity;
    double maxLon = -double.infinity, maxLat = -double.infinity;
    int population = 0;
    int flags = 0;
    double area = 0;
    double weight = 0, lonSum = 0, latSum = 0;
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
      for (int r = 0; r < p.ringStart.length; r++) {
        final int start = p.ringStart[r] * 2;
        final List<double> ring = <double>[];
        for (int k = 0; k < p.ringLength[r] * 2; k++) {
          ring.add(p.points[start + k]);
        }
        final List<double> simple = simplify(ring);
        if (simple.length < 6) continue;
        rings.add(simple);
        for (int k = 0; k < simple.length; k += 2) {
          minLon = math.min(minLon, simple[k]);
          maxLon = math.max(maxLon, simple[k]);
          minLat = math.min(minLat, simple[k + 1]);
          maxLat = math.max(maxLat, simple[k + 1]);
        }
      }
    }
    if (rings.isEmpty) {
      for (final int id in members) {
        rootOfOld[id] = -1;
      }
      continue;
    }
    int ringCount = rings.length;
    int pointCount = 0;
    for (final List<double> ring in rings) {
      pointCount += ring.length ~/ 2;
    }
    final Int32List ringStart = Int32List(ringCount);
    final Int32List ringLength = Int32List(ringCount);
    final Float32List points = Float32List(pointCount * 2);
    int at = 0;
    int ringIndex = 0;
    for (final List<double> ring in rings) {
      ringStart[ringIndex] = at;
      ringLength[ringIndex] = ring.length ~/ 2;
      for (int k = 0; k < ring.length; k++) {
        points[at * 2 + k] = ring[k];
      }
      at += ring.length ~/ 2;
      ringIndex++;
    }
    final ProvinceDefinition out = ProvinceDefinition()
      ..id = merged.length
      ..nationId = lead.nationId
      ..adm1Code = lead.adm1Code
      ..name = nameless ? '' : lead.name
      ..nameArabic = nameless ? '' : (lead.nameArabic.isNotEmpty ? lead.nameArabic : lead.name)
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
      rootOfOld[id] = out.id;
    }
    merged.add(out);
  }

  // ---- 2b. drop the rocks ----------------------------------------------
  // A province that is a small island with no land neighbour and almost no
  // ground is a speck on the map, not a place to fight over.
  final Set<int> drop = <int>{};
  for (final ProvinceDefinition p in merged) {
    if (p.areaDeg2 >= 0.012) continue;
    bool hasLandNeighbour = false;
    for (int old = 0; old < rootOfOld.length; old++) {
      if (rootOfOld[old] != p.id) continue;
      if (map.neighborCount(old) > 0) {
        hasLandNeighbour = true;
        break;
      }
    }
    if (!hasLandNeighbour) drop.add(p.id);
  }
  if (drop.isNotEmpty) {
    final Map<int, int> renumber = <int, int>{};
    final List<ProvinceDefinition> kept = <ProvinceDefinition>[];
    for (final ProvinceDefinition p in merged) {
      if (drop.contains(p.id)) continue;
      renumber[p.id] = kept.length;
      p.id = kept.length;
      kept.add(p);
    }
    merged
      ..clear()
      ..addAll(kept);
    for (int i = 0; i < rootOfOld.length; i++) {
      final int r = rootOfOld[i];
      if (r < 0) continue;
      rootOfOld[i] = renumber[r] ?? -1;
    }
    stdout.writeln('dropped ${drop.length} island specks');
  }

  // ---- 3. adjacency between the surviving provinces ---------------------
  final List<Set<int>> adjacent = List<Set<int>>.generate(merged.length, (_) => <int>{});
  for (int id = 0; id < map.provinces.length; id++) {
    final int a = rootOfOld[id];
    if (a < 0) continue;
    for (final int nb in map.neighbors(id)) {
      final int b = rootOfOld[nb];
      if (b < 0 || a == b) continue;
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

  final ProvinceMap out = ProvinceMap()
    ..era = map.era
    ..version = map.version
    ..nations = map.nations
    ..provinces = merged
    ..minLon = map.minLon
    ..minLat = map.minLat
    ..maxLon = map.maxLon
    ..maxLat = map.maxLat
    ..sourceNote = 'First-level divisions of world-2026 with simplified coastlines';
  final Map<int, int> fallbackCapital = <int, int>{};
  for (final ProvinceDefinition p in merged) {
    fallbackCapital.putIfAbsent(p.nationId, () => p.id);
  }
  for (final NationDefinition nation in out.nations) {
    final int old = nation.capitalProvince;
    final int moved = (old >= 0 && old < rootOfOld.length) ? rootOfOld[old] : -1;
    nation.capitalProvince = moved >= 0 ? moved : (fallbackCapital[nation.id] ?? 0);
  }
  out.buildIndexes(adjacencyStart, adjacencyIds);
  File(output).writeAsBytesSync(MapFormat.write(out));

  int pointsAfter = 0;
  int pointsBefore = 0;
  for (final ProvinceDefinition p in map.provinces) {
    pointsBefore += p.points.length ~/ 2;
  }
  for (final ProvinceDefinition p in out.provinces) {
    pointsAfter += p.points.length ~/ 2;
  }
  stdout.writeln('wrote $output: ${out.provinces.length} provinces, '
      '$pointsAfter outline points (was $pointsBefore), ${edges ~/ 2} borders');
  final Map<int, int> counts = <int, int>{};
  for (final ProvinceDefinition p in out.provinces) {
    counts[p.nationId] = (counts[p.nationId] ?? 0) + 1;
  }
  final List<int> sizes = counts.values.toList()..sort();
  stdout.writeln('provinces per nation: median ${sizes[sizes.length ~/ 2]}, '
      'largest ${sizes.last}, nations with one province ${sizes.where((int s) => s == 1).length}');
}
