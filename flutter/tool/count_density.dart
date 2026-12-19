import 'dart:io';
import 'package:imperium/src/map/map_format.dart';
void main(List<String> args) {
  final map = MapFormat.read(File(args[0]).readAsBytesSync());
  final egy = map.nations.firstWhere((n) => n.tag == 'EGY');
  final egyCount = map.provinces.where((p) => p.nationId == egy.id).length;
  final counts = <String, int>{};
  for (final p in map.provinces) {
    final tag = map.nations[p.nationId].tag;
    counts[tag] = (counts[tag] ?? 0) + 1;
  }
  final sizes = counts.values.toList()..sort();
  print('${args[0]}: provinces=${map.provinces.length} EGY=$egyCount median=${sizes[sizes.length ~/ 2]} max=${sizes.last}');
}
