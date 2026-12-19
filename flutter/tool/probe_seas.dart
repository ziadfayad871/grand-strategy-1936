import 'dart:io';
import 'package:imperium/src/map/map_format.dart';
import 'package:imperium/src/map/province_map.dart';

void main() {
  final m = MapFormat.read(File('assets/maps/world-aoc.gsmap').readAsBytesSync());
  void probe(String what, double lon, double lat) {
    final hits = <String>[];
    for (final p in m.provinces) {
      if (lon < p.minLon || lon > p.maxLon || lat < p.minLat || lat > p.maxLat) continue;
      for (int r = 0; r < p.ringStart.length; r++) {
        final int start = p.ringStart[r] * 2;
        final int count = p.ringLength[r];
        bool inside = false;
        for (int i = 0, j = count - 1; i < count; j = i++) {
          final double xi = p.points[start + i * 2], yi = p.points[start + i * 2 + 1];
          final double xj = p.points[start + j * 2], yj = p.points[start + j * 2 + 1];
          if ((yi > lat) != (yj > lat) && lon < xi + (lat - yi) * (xj - xi) / (yj - yi)) {
            inside = !inside;
          }
        }
        if (inside) hits.add('${p.name}(${p.id})');
      }
    }
    print('$what -> ${hits.isEmpty ? "water" : hits.take(4).join(", ")}');
  }
  probe('Med centre 18E 35N', 18, 35);
  probe('Black Sea 34E 43N', 34, 43);
  probe('Baltic 19E 57N', 19, 57);
  probe('Caspian 51E 42N', 51, 42);
  probe('Red Sea 38E 20N', 38, 20);
}
