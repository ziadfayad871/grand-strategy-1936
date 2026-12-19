import 'dart:io';
import 'package:imperium/src/map/map_format.dart';
void main() {
  for (final f in ['../data/provinces/world-2026.gsmap', 'assets/maps/world-aoc.gsmap']) {
    final map = MapFormat.read(File(f).readAsBytesSync());
    final n = map.nations.firstWhere((x) => x.tag == 'EGY');
    final ps = map.provinces.where((p) => p.nationId == n.id).toList();
    print('$f: EGY ${ps.length} provinces, ${map.provinces.length} total, ${map.nations.length} nations');
    print('   ' + ps.map((p) => p.name).join(', '));
  }
}
