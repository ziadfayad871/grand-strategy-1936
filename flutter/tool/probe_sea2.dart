import 'dart:convert';
import 'dart:io';
import 'package:imperium/src/map/map_format.dart';
import 'package:imperium/src/map/province_definition.dart';
import 'package:imperium/src/map/province_map.dart';
import 'package:imperium/src/map/sea_zones.dart';

void main() {
  final m = MapFormat.read(File('assets/maps/world-aoc.gsmap').readAsBytesSync());
  bool inside(ProvinceDefinition p, double lon, double lat) {
    if (lon < p.minLon || lon > p.maxLon || lat < p.minLat || lat > p.maxLat) return false;
    for (int r = 0; r < p.ringStart.length; r++) {
      final int start = p.ringStart[r] * 2;
      final int count = p.ringLength[r];
      bool ins = false;
      for (int i = 0, j = count - 1; i < count; j = i++) {
        final double xi = p.points[start + i * 2], yi = p.points[start + i * 2 + 1];
        final double xj = p.points[start + j * 2], yj = p.points[start + j * 2 + 1];
        if ((yi > lat) != (yj > lat) && lon < xi + (lat - yi) * (xj - xi) / (yj - yi)) ins = !ins;
      }
      if (ins) return true;
    }
    return false;
  }
  void probe(String what, double lon, double lat) {
    String holder = 'water';
    for (final p in m.provinces) {
      if (inside(p, lon, lat)) { holder = '${p.name}(${p.id})'; break; }
    }
    final int water = SeaZones.nearest(lon, lat);
    print('$what: mask=$holder nearestWater=${SeaZones.byId(water).name}');
  }
  probe('Med west 5E 37N', 5, 37);
  probe('Med centre 18E 35N', 18, 35);
  probe('Med east 30E 33N', 30, 33);
  probe('Black Sea 34E 43N', 34, 43);
  probe('Red Sea 38E 20N', 38, 20);
  // what the JSON says about those points
  final Map<String, dynamic> d = jsonDecode(File('../data/provinces/sea-zones.json').readAsStringSync()) as Map<String, dynamic>;
  final zones = (d['zones'] as List<dynamic>).cast<Map<String, dynamic>>();
  print('zones ${zones.length}');
  final med = zones.where((z) => '${z['nameArabic']}'.contains('المتوسط')).toList();
  print('med zones ${med.length} cells ${med.map((z) => z['cells']).toList()}');
}
