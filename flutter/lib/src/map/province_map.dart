import 'dart:typed_data';

import 'province_definition.dart';

/// The loaded world map. Pure data: no engine, no graphics.
/// Port of src/GrandStrategy.Sim/Map/ProvinceMap.cs.
class ProvinceMap {
  static const int formatVersion = 3;
  static const int neutralNation = 0;

  static const double _cellSize = 4.0; // degrees; 90 x 45 cells over the world
  static const int _cellCountX = 90;
  static const int _cellCountY = 45;

  String era = '';
  /// The format version the map was loaded as (2 for the 1936 map, 3 for 2026).
  int version = ProvinceMap.formatVersion;
  List<NationDefinition> nations = [];
  List<ProvinceDefinition> provinces = [];
  double minLon = 0;
  double minLat = 0;
  double maxLon = 0;
  double maxLat = 0;
  int checksum = 0;
  String? sourceNote;

  late Int32List _adjacencyStart;
  late Int32List _adjacencyIds;
  late Int32List _cellStart;
  late Int32List _cellProvinceIds;

  int get provinceCount => provinces.length;
  int get nationCount => nations.length;

  void buildIndexes(Int32List adjacencyStart, Int32List adjacencyIds) {
    _adjacencyStart = adjacencyStart;
    _adjacencyIds = adjacencyIds;
    _buildSpatialIndex();
  }

  void _buildSpatialIndex() {
    const int cells = _cellCountX * _cellCountY;
    final Int32List counts = Int32List(cells + 1);
    for (int i = 0; i < provinces.length; i++) {
      final ProvinceDefinition p = provinces[i];
      _cellRange(p);
      for (int y = _cY0; y <= _cY1; y++) {
        for (int x = _cX0; x <= _cX1; x++) {
          counts[y * _cellCountX + x + 1]++;
        }
      }
    }
    for (int i = 0; i < cells; i++) {
      counts[i + 1] += counts[i];
    }
    _cellStart = counts;
    _cellProvinceIds = Int32List(counts[cells]);
    final Int32List cursor = Int32List(cells);
    for (int i = 0; i < provinces.length; i++) {
      final ProvinceDefinition p = provinces[i];
      _cellRange(p);
      for (int y = _cY0; y <= _cY1; y++) {
        for (int x = _cX0; x <= _cX1; x++) {
          final int cell = y * _cellCountX + x;
          _cellProvinceIds[_cellStart[cell] + cursor[cell]++] = i;
        }
      }
    }
  }

  // The last cell range computed by _cellRange; avoids allocating a record per province.
  int _cX0 = 0, _cY0 = 0, _cX1 = 0, _cY1 = 0;

  void _cellRange(ProvinceDefinition p) {
    _cX0 = _clampCellX(((p.minLon + 180.0) / _cellSize).floor());
    _cX1 = _clampCellX(((p.maxLon + 180.0) / _cellSize).floor());
    _cY0 = _clampCellY(((p.minLat + 90.0) / _cellSize).floor());
    _cY1 = _clampCellY(((p.maxLat + 90.0) / _cellSize).floor());
  }

  static int _clampCellX(int v) => v < 0 ? 0 : (v >= _cellCountX ? _cellCountX - 1 : v);
  static int _clampCellY(int v) => v < 0 ? 0 : (v >= _cellCountY ? _cellCountY - 1 : v);

  /// Exact polygon hit first; if the tap fell just off a coast and a tolerance
  /// is given, the nearest province centre within that tolerance wins.
  /// Returns -1 for open water.
  int findProvinceAt(double lon, double lat, [double toleranceDegrees = 0.0]) {
    if (lon < minLon - toleranceDegrees ||
        lon > maxLon + toleranceDegrees ||
        lat < minLat - toleranceDegrees ||
        lat > maxLat + toleranceDegrees) {
      return -1;
    }
    final int cx = _clampCellX(((lon + 180.0) / _cellSize).floor());
    final int cy = _clampCellY(((lat + 90.0) / _cellSize).floor());
    final int cell = cy * _cellCountX + cx;
    final int start = _cellStart[cell];
    final int end = _cellStart[cell + 1];
    for (int i = start; i < end; i++) {
      final int id = _cellProvinceIds[i];
      if (provinces[id].containsPoint(lon, lat)) return id;
    }

    if (toleranceDegrees <= 0) return -1;

    double best = toleranceDegrees * toleranceDegrees;
    int bestId = -1;
    for (int i = start; i < end; i++) {
      final int id = _cellProvinceIds[i];
      final double d = provinces[id].distanceSquaredToCenter(lon, lat);
      if (d <= best) {
        best = d;
        bestId = id;
      }
    }
    return bestId;
  }

  List<int> neighbors(int provinceId) {
    if (provinceId < 0 || provinceId >= provinceCount) return const [];
    final int start = _adjacencyStart[provinceId];
    final int end = _adjacencyStart[provinceId + 1];
    return _adjacencyIds.sublist(start, end);
  }

  int neighborAt(int provinceId, int index) => _adjacencyIds[_adjacencyStart[provinceId] + index];

  int neighborCount(int provinceId) => _adjacencyStart[provinceId + 1] - _adjacencyStart[provinceId];

  bool areAdjacent(int a, int b) {
    if (a < 0 || b < 0 || a >= provinceCount || b >= provinceCount) return false;
    for (int i = _adjacencyStart[a]; i < _adjacencyStart[a + 1]; i++) {
      if (_adjacencyIds[i] == b) return true;
    }
    return false;
  }

  NationDefinition nation(int nationId) => nationId < nations.length ? nations[nationId] : nations[0];

  int findNationByTag(String tag) {
    for (int i = 0; i < nations.length; i++) {
      if (nations[i].tag.toLowerCase() == tag.toLowerCase()) return i;
    }
    return -1;
  }

  int findProvinceByAdm1(String adm1Code) {
    for (int i = 0; i < provinces.length; i++) {
      if (provinces[i].adm1Code.toLowerCase() == adm1Code.toLowerCase()) return i;
    }
    return -1;
  }

  List<int> countProvincesPerNation() {
    final List<int> counts = List<int>.filled(nations.length, 0);
    for (int i = 0; i < provinces.length; i++) {
      counts[provinces[i].nationId]++;
    }
    return counts;
  }

  /// Structural self-check. The map test fails loudly if a committed map
  /// file is malformed.
  List<String> validate() {
    final List<String> problems = [];
    if (provinces.isEmpty) {
      problems.add('map has no provinces');
      return problems;
    }
    if (nations.isEmpty) {
      problems.add('map has no nations');
      return problems;
    }
    if (_adjacencyStart.length != provinces.length + 1) problems.add('adjacency index missing');

    for (int i = 0; i < provinces.length; i++) {
      final ProvinceDefinition p = provinces[i];
      if (p.id != i) problems.add('province $i has id ${p.id}');
      if (p.nationId >= nations.length) problems.add('province $i (${p.name}) points at nation ${p.nationId}');
      if (p.ringStart.isEmpty) problems.add('province $i has no rings');
      if (p.points.length < 6) problems.add('province $i has too few points');
      if (p.centerLon < -180.5 || p.centerLon > 180.5) problems.add('province $i centre lon out of range');
      if (p.centerLat < -90.5 || p.centerLat > 90.5) problems.add('province $i centre lat out of range');
      if (p.minLon > p.maxLon || p.minLat > p.maxLat) problems.add('province $i has an inverted bbox');
      if (problems.length > 40) {
        problems.add('... stopping after 40 problems');
        break;
      }
    }
    final List<int> owned = countProvincesPerNation();
    for (int i = 0; i < nations.length; i++) {
      if (nations[i].tag.isEmpty) problems.add('nation $i has no tag');
      if (i == 0) continue;
      if (owned[i] == 0) {
        problems.add('nation ${nations[i].tag} owns no province');
        continue;
      }
      if (nations[i].capitalProvince < 0 || nations[i].capitalProvince >= provinces.length) {
        problems.add('nation ${nations[i].tag} has no valid capital');
      }
    }
    return problems;
  }

  int approximatePointCount() {
    int total = 0;
    for (int i = 0; i < provinces.length; i++) {
      total += provinces[i].points.length ~/ 2;
    }
    return total;
  }
}
