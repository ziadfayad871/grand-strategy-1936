import 'dart:io';
import 'package:imperium/src/map/map_format.dart';
void main() {
  final map = MapFormat.read(File('assets/maps/world-aoc.gsmap').readAsBytesSync());
  final b = StringBuffer();
  for (final p in map.provinces) {
    final n = map.nations.firstWhere((x) => x.id == p.nationId, orElse: () => map.nations.first);
    b.writeln('${n.tag}\t${p.name}\t${p.nameArabic}');
  }
  File('/tmp/names.tsv').writeAsStringSync(b.toString());
  print('wrote ${map.provinces.length}');
}
