import 'dart:io';
import 'package:imperium/src/map/map_format.dart';
void main() {
  final map = MapFormat.read(File('assets/maps/world-aoc.gsmap').readAsBytesSync());
  for (final tag in ['IRQ', 'SYR', 'GRC']) {
    final n = map.nations.firstWhere((x) => x.tag == tag);
    print('$tag country name="${n.name}" arabic="${n.nameArabic}"');
    for (final p in map.provinces.where((p) => p.nationId == n.id)) {
      print('   "${p.name}" / "${p.nameArabic}" area=${p.areaDeg2.toStringAsFixed(3)}');
    }
  }
  final tiny = map.provinces.where((p) => p.areaDeg2 < 0.01).length;
  print('provinces under 0.01 deg2: $tiny of ${map.provinces.length}');
}
