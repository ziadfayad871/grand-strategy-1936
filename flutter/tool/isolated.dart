import 'dart:io';
import 'package:imperium/src/map/map_format.dart';
void main() {
  final map = MapFormat.read(File('assets/maps/world-aoc.gsmap').readAsBytesSync());
  for (int i = 0; i < map.provinceCount; i++) {
    if (map.neighborCount(i) == 0 && !map.provinces[i].isCoastal) {
      final p = map.provinces[i];
      print('${p.id} ${p.name} nation=${map.nations[p.nationId].tag} area=${p.areaDeg2.toStringAsFixed(4)} rings=${p.ringStart.length}');
    }
  }
}
