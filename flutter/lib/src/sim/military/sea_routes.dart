// Port of src/GrandStrategy.Sim/Military/SeaRoutes.cs.
import '../../map/province_map.dart';

class SeaRoutes {
  late List<int> _start;
  late List<int> _links;

  SeaRoutes(ProvinceMap map, int maxDegrees, int maxLinks) {
    final int count = map.provinceCount;
    final List<List<int>> lists = List<List<int>>.generate(count, (_) => []);
    final double maxSquared = maxDegrees.toDouble() * maxDegrees;
    for (int i = 0; i < count; i++) {
      final from = map.provinces[i];
      if (!from.isCoastal) continue;
      final List<List<num>> candidates = [];
      for (int j = 0; j < count; j++) {
        if (i == j) continue;
        final to = map.provinces[j];
        if (!to.isCoastal) continue;
        final double dx = from.centerLon - to.centerLon;
        final double dy = from.centerLat - to.centerLat;
        final double d = dx * dx + dy * dy;
        if (d > maxSquared) continue;
        candidates.add([d, j]);
      }
      candidates.sort((List<num> a, List<num> b) {
        final int c = (a[0] as double).compareTo(b[0] as double);
        return c != 0 ? c : (a[1] as int).compareTo(b[1] as int);
      });
      for (int k = 0; k < candidates.length && k < maxLinks; k++) {
        lists[i].add(candidates[k][1] as int);
      }
    }
    _start = List<int>.filled(count + 1, 0);
    final List<int> flat = [];
    for (int i = 0; i < count; i++) {
      _start[i] = flat.length;
      flat.addAll(lists[i]);
    }
    _start[count] = flat.length;
    _links = flat;
  }

  int count(int provinceId) => _start[provinceId + 1] - _start[provinceId];

  int at(int provinceId, int index) => _links[_start[provinceId] + index];
}
