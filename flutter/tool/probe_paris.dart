import 'dart:io';
import 'package:imperium/src/map/map_format.dart';
import 'package:imperium/src/map/province_definition.dart';
import 'package:imperium/src/map/province_map.dart';

void main() {
  final m = MapFormat.read(File('assets/maps/world-aoc.gsmap').readAsBytesSync());
  const double lon = 2.35, lat = 48.86;
  int near = 0;
  for (final ProvinceDefinition p in m.provinces) {
    if (lon >= p.minLon && lon <= p.maxLon && lat >= p.minLat && lat <= p.maxLat) {
      near++;
      bool inside = false;
      for (int r = 0; r < p.ringStart.length; r++) {
        final int start = p.ringStart[r] * 2;
        final int count = p.ringLength[r];
        bool ins = false;
        for (int i = 0, j = count - 1; i < count; j = i++) {
          final double xi = p.points[start + i * 2], yi = p.points[start + i * 2 + 1];
          final double xj = p.points[start + j * 2], yj = p.points[start + j * 2 + 1];
          if ((yi > lat) != (yj > lat) && lon < xi + (lat - yi) * (xj - xi) / (yj - yi)) ins = !ins;
        }
        if (ins) inside = true;
      }
      if (inside) print('bbox+rings hit: ${p.name} (${p.id}) rings=${p.ringStart.length}');
    }
  }
  print('provinces whose bbox holds Paris: $near of ${m.provinces.length}');
  print('map bounds ${m.minLon} ${m.maxLon} ${m.minLat} ${m.maxLat}');

}
