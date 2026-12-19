import 'dart:io';
import 'package:imperium/src/map/map_format.dart';
void main() {
  final map = MapFormat.read(File('assets/maps/world-2026.gsmap').readAsBytesSync());
  final iq = map.nations.firstWhere((n) => n.tag == 'IRQ');
  final list = map.provinces.where((p) => p.nationId == iq.id).toList()
    ..sort((a, b) => b.areaDeg2.compareTo(a.areaDeg2));
  print('Iraq provinces: ${list.length}');
  for (final p in list.take(20)) {
    print('  ${p.name} | ${p.nameArabic} | area ${p.areaDeg2.toStringAsFixed(3)} | rings ${p.ringStart.length}');
  }
  final eg = map.nations.firstWhere((n) => n.tag == 'EGY');
  final egList = map.provinces.where((p) => p.nationId == eg.id).toList();
  print('Egypt provinces: ${egList.length}');
  final areas = map.provinces.map((p) => p.areaDeg2).toList()..sort();
  print('area median ${areas[areas.length ~/ 2].toStringAsFixed(4)} p10 ${areas[areas.length ~/ 10].toStringAsFixed(5)} min ${areas.first.toStringAsFixed(6)}');
  print('provinces under 0.01 deg2: ${map.provinces.where((p) => p.areaDeg2 < 0.01).length}');
  print('provinces under 0.05 deg2: ${map.provinces.where((p) => p.areaDeg2 < 0.05).length}');
  print('total points: ${map.provinces.fold<int>(0, (a, p) => a + p.points.length ~/ 2)}');
}
