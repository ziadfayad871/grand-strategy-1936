import 'dart:io';
import 'package:imperium/src/map/map_format.dart';
void main() {
  final map = MapFormat.read(File('assets/maps/world-2026.gsmap').readAsBytesSync());
  final Set<String> adm1 = <String>{};
  for (final p in map.provinces) {
    adm1.add('${p.nationId}/${p.adm1Code}');
  }
  print('provinces=${map.provinces.length} adm1=${adm1.length}');
  final Map<int,int> perNation = <int,int>{};
  for (final p in map.provinces) {
    perNation[p.nationId] = perNation[p.nationId] ?? 0;
  }
  final Map<int,Set<String>> nationAdm1 = <int,Set<String>>{};
  for (final p in map.provinces) {
    nationAdm1.putIfAbsent(p.nationId, () => <String>{}).add(p.adm1Code);
  }
  final sizes = nationAdm1.values.map((s) => s.length).toList()..sort();
  print('adm1 per nation: median ${sizes[sizes.length ~/ 2]} max ${sizes.last} min ${sizes.first}');
  print('sample EGY: ${nationAdm1.entries.where((e) => e.value.length > 10).take(3).map((e) => e.key.toString() + ":" + e.value.length.toString()).join(", ")}');
  // how many provinces per adm1
  final Map<String,int> provPerAdm1 = <String,int>{};
  for (final p in map.provinces) { final k='${p.nationId}/${p.adm1Code}'; provPerAdm1[k]=(provPerAdm1[k]??0)+1; }
  final counts = provPerAdm1.values.toList()..sort();
  print('provinces per adm1: median ${counts[counts.length~/2]} max ${counts.last}');
}
