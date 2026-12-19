// The province-name pass: every province on the play map ends up with the name
// of the ground it actually covers, in both languages.
//
// Two jobs, run after build_map.dart has grouped the first-level divisions:
//
//   1. a province the grouping left nameless (its lead division had no name)
//      takes the name of the biggest real division that falls inside it;
//   2. the corrections in data/mappings/province-names-ar.json are applied -
//      the source data carries a real Arabic name for most divisions, but a
//      few came through as another place, a truncated name, a leftover
//      administrative phrase, or a string in the wrong language.
//
//   dart run tool/fix_names.dart [playMap] [sourceMap] [mapping] [copyTo]
import 'dart:convert';
import 'dart:io';

import 'package:imperium/src/map/map_format.dart';
import 'package:imperium/src/map/province_definition.dart';
import 'package:imperium/src/map/province_map.dart';

bool inside(ProvinceDefinition p, double lon, double lat) {
  if (lon < p.minLon || lon > p.maxLon || lat < p.minLat || lat > p.maxLat) {
    return false;
  }
  for (int r = 0; r < p.ringStart.length; r++) {
    final int start = p.ringStart[r] * 2;
    final int count = p.ringLength[r];
    bool within = false;
    for (int i = 0, j = count - 1; i < count; j = i++) {
      final double xi = p.points[start + i * 2], yi = p.points[start + i * 2 + 1];
      final double xj = p.points[start + j * 2], yj = p.points[start + j * 2 + 1];
      if ((yi > lat) != (yj > lat) &&
          lon < xi + (lat - yi) * (xj - xi) / (yj - yi)) {
        within = !within;
      }
    }
    if (within) return true;
  }
  return false;
}

void main(List<String> args) {
  final String playPath =
      args.isNotEmpty ? args[0] : '../data/provinces/world-aoc.gsmap';
  final String sourcePath =
      args.length > 1 ? args[1] : '../data/provinces/world-2026.gsmap';
  final String mappingPath = args.length > 2
      ? args[2]
      : '../data/mappings/province-names-ar.json';
  final String copyTo = args.length > 3 ? args[3] : 'assets/maps/world-aoc.gsmap';

  final ProvinceMap play = MapFormat.read(File(playPath).readAsBytesSync());
  final ProvinceMap source = MapFormat.read(File(sourcePath).readAsBytesSync());

  // ---- 1. the provinces the grouping left without a name ----
  int recovered = 0;
  final List<String> recoveredNames = <String>[];
  for (final ProvinceDefinition p in play.provinces) {
    if (p.name.trim().isNotEmpty) continue;
    ProvinceDefinition? best;
    for (final ProvinceDefinition s in source.provinces) {
      if (s.nationId != p.nationId) continue;
      if (s.name.trim().isEmpty) continue;
      if (!inside(p, s.centerLon, s.centerLat)) continue;
      if (best == null || s.areaDeg2 > best.areaDeg2) best = s;
    }
    if (best != null) {
      p.name = best.name;
      p.nameArabic = best.nameArabic.isNotEmpty ? best.nameArabic : best.name;
      recovered++;
      recoveredNames.add('${best.name} / ${p.nameArabic}');
    } else {
      // an island or a scrap with no division of its own inside it: it is the
      // country, so it carries the country's name
      final nation = play.nations[p.nationId];
      p.name = nation.name;
      p.nameArabic = nation.nameArabic.isNotEmpty ? nation.nameArabic : nation.name;
      recovered++;
      recoveredNames.add('${p.name} / ${p.nameArabic} (country)');
    }
  }
  stdout.writeln('recovered $recovered nameless provinces');
  for (final String n in recoveredNames) {
    stdout.writeln('   $n');
  }

  // ---- 2. the corrections ----
  final Map<String, dynamic> mapping =
      jsonDecode(File(mappingPath).readAsStringSync()) as Map<String, dynamic>;
  int corrected = 0;
  final Set<String> used = <String>{};
  for (final ProvinceDefinition p in play.provinces) {
    final String tag = play.nations[p.nationId].tag;
    final String key = '$tag|${p.name}';
    final Object? fix = mapping[key];
    if (fix is! Map) continue;
    used.add(key);
    if (fix['name'] is String) p.name = fix['name'] as String;
    if (fix['nameArabic'] is String) p.nameArabic = fix['nameArabic'] as String;
    corrected++;
  }
  stdout.writeln('corrected $corrected provinces');
  for (final String key in mapping.keys) {
    if (key.startsWith('_')) continue;
    if (!used.contains(key)) stdout.writeln('   not found on the map: $key');
  }

  final List<int> out = MapFormat.write(play);
  File(playPath).writeAsBytesSync(out);
  File(copyTo).writeAsBytesSync(out);
  stdout.writeln('wrote $playPath and $copyTo (${out.length} bytes)');
}
