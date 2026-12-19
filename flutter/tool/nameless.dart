import 'dart:io';
import 'package:imperium/src/map/map_format.dart';
void main() {
  final map = MapFormat.read(File('assets/maps/world-aoc.gsmap').readAsBytesSync());
  final nameless = map.provinces.where((p) => p.name.trim().isEmpty).toList();
  print('nameless: ${nameless.length}');
  for (final p in nameless) {
    final n = map.nations.firstWhere((x) => x.id == p.nationId, orElse: () => map.nations.first);
    print('  ${n.tag} id=${p.id} area=${p.areaDeg2.toStringAsFixed(3)} nb=${map.neighbors(p.id).length}');
  }
}
