// The water, named. The map draws land as provinces; the sea has no polygons of
// its own, so it is cut into named zones by the nearest name: a tap anywhere in
// the water belongs to the zone whose centre is closest. Fleets sail from one to
// the next and put in at a port on the coast of the zone they are in.
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui show Path;

import 'province_map.dart';

class SeaZone {
  const SeaZone(this.id, this.nameArabic, this.name, this.lon, this.lat, this.ocean);

  final int id;
  final String nameArabic;
  final String name;
  final double lon;
  final double lat;

  /// The ocean a zone belongs to: sailing across an ocean takes longer than
  /// crossing a gulf, and the card says which water you are in.
  final int ocean;
}

class SeaOceans {
  static const int atlantic = 0;
  static const int pacific = 1;
  static const int indian = 2;
  static const int arctic = 3;
  static const int inland = 4;

  static String nameArabic(int ocean) {
    switch (ocean) {
      case atlantic:
        return 'الأطلنطي';
      case pacific:
        return 'الهادي';
      case indian:
        return 'الهندي';
      case arctic:
        return 'المتجمد';
      default:
        return 'بحار داخلية';
    }
  }
}

class SeaZones {
  /// Every named water the map knows, west to east. The names are ours; the
  /// water is where it is.
  static const List<SeaZone> all = <SeaZone>[
    SeaZone(0, 'البحر المتوسط', 'Mediterranean', 18.0, 35.0, SeaOceans.atlantic),
    SeaZone(1, 'البحر الأسود', 'Black Sea', 34.0, 43.0, SeaOceans.inland),
    SeaZone(2, 'بحر قزوين', 'Caspian', 51.0, 42.0, SeaOceans.inland),
    SeaZone(3, 'البحر الأحمر', 'Red Sea', 38.5, 20.0, SeaOceans.indian),
    SeaZone(4, 'الخليج العربي', 'Persian Gulf', 51.0, 27.0, SeaOceans.indian),
    SeaZone(5, 'بحر العرب', 'Arabian Sea', 62.0, 15.0, SeaOceans.indian),
    SeaZone(6, 'خليج عدن', 'Gulf of Aden', 47.0, 12.5, SeaOceans.indian),
    SeaZone(7, 'بحر الشام', 'Levant Sea', 32.0, 33.5, SeaOceans.atlantic),
    SeaZone(8, 'بحر إيجة', 'Aegean', 25.0, 38.5, SeaOceans.atlantic),
    SeaZone(9, 'البحر الأدرياتيكي', 'Adriatic', 16.0, 43.0, SeaOceans.atlantic),
    SeaZone(10, 'خليج البنغال', 'Bay of Bengal', 88.0, 15.0, SeaOceans.indian),
    SeaZone(11, 'بحر الصين الجنوبي', 'South China Sea', 114.0, 14.0, SeaOceans.pacific),
    SeaZone(12, 'بحر الصين الشرقي', 'East China Sea', 124.0, 29.0, SeaOceans.pacific),
    SeaZone(13, 'بحر اليابان', 'Sea of Japan', 134.0, 40.0, SeaOceans.pacific),
    SeaZone(14, 'بحر أوخوتسك', 'Sea of Okhotsk', 150.0, 54.0, SeaOceans.pacific),
    SeaZone(15, 'بحر بيرنج', 'Bering Sea', -176.0, 56.0, SeaOceans.pacific),
    SeaZone(16, 'المحيط الأطلنطي الشمالي', 'North Atlantic', -35.0, 45.0, SeaOceans.atlantic),
    SeaZone(17, 'المحيط الأطلنطي الجنوبي', 'South Atlantic', -20.0, -20.0, SeaOceans.atlantic),
    SeaZone(18, 'بحر الشمال', 'North Sea', 3.0, 56.0, SeaOceans.atlantic),
    SeaZone(19, 'بحر البلطيق', 'Baltic', 18.0, 57.0, SeaOceans.inland),
    SeaZone(20, 'خليج بسكاية', 'Bay of Biscay', -6.0, 45.0, SeaOceans.atlantic),
    SeaZone(21, 'بحر الكاريبي', 'Caribbean', -75.0, 15.0, SeaOceans.atlantic),
    SeaZone(22, 'خليج المكسيك', 'Gulf of Mexico', -90.0, 25.0, SeaOceans.atlantic),
    SeaZone(23, 'المحيط الهادي الشمالي', 'North Pacific', -150.0, 40.0, SeaOceans.pacific),
    SeaZone(24, 'المحيط الهادي الجنوبي', 'South Pacific', -140.0, -20.0, SeaOceans.pacific),
    SeaZone(25, 'المحيط الهندي', 'Indian Ocean', 75.0, -20.0, SeaOceans.indian),
    SeaZone(26, 'المحيط المتجمد الشمالي', 'Arctic Ocean', 0.0, 78.0, SeaOceans.arctic),
    SeaZone(27, 'بحر النرويج', 'Norwegian Sea', 5.0, 66.0, SeaOceans.atlantic),
    SeaZone(28, 'بحر جرينلاند', 'Greenland Sea', -10.0, 72.0, SeaOceans.arctic),
    SeaZone(29, 'خليج غينيا', 'Gulf of Guinea', 2.0, 0.0, SeaOceans.atlantic),
    SeaZone(30, 'بحر كورال', 'Coral Sea', 155.0, -20.0, SeaOceans.pacific),
    SeaZone(31, 'بحر تاسمان', 'Tasman Sea', 160.0, -40.0, SeaOceans.pacific),
    SeaZone(32, 'خليج تايلاند', 'Gulf of Thailand', 102.0, 8.0, SeaOceans.pacific),
    SeaZone(33, 'بحر جاوة', 'Java Sea', 112.0, -5.0, SeaOceans.pacific),
    SeaZone(34, 'البحر الأبيض المتوسط الغربي', 'West Mediterranean', 4.0, 38.0, SeaOceans.atlantic),
  ];

  static SeaZone byId(int id) => all[id];

  static int get count => all.length;

  /// Degrees between two points on the sphere, roughly: longitude is squeezed by
  /// the latitude, which is all the precision a map this size needs.
  static double degreesBetween(double lonA, double latA, double lonB, double latB) {
    double dLon = (lonA - lonB).abs();
    if (dLon > 180) dLon = 360 - dLon;
    final double scale = math.cos((latA + latB) * 0.5 * math.pi / 180).abs().clamp(0.08, 1.0);
    final double dx = dLon * scale;
    final double dy = latA - latB;
    return math.sqrt(dx * dx + dy * dy);
  }

  /// The zone a point of water belongs to: the nearest name.
  static int nearest(double lon, double lat) {
    int best = 0;
    double bestDistance = double.infinity;
    for (final SeaZone zone in all) {
      final double d = degreesBetween(lon, lat, zone.lon, zone.lat);
      if (d < bestDistance) {
        bestDistance = d;
        best = zone.id;
      }
    }
    return best;
  }

  /// How far a fleet can sail in one order: a gulf hop is short, an ocean
  /// crossing is not, and the two are not the same order.
  static double reach(int zoneId) {
    switch (byId(zoneId).ocean) {
      case SeaOceans.inland:
        return 14;
      case SeaOceans.atlantic:
      case SeaOceans.indian:
        return 34;
      default:
        return 40;
    }
  }

  /// Two seas are next to each other when either of them can be reached from
  /// the other: the longer-legged of the two decides, so the answer does not
  /// depend on which way round the question is asked.
  static bool adjacent(int from, int to) {
    if (from == to) return false;
    final SeaZone a = byId(from);
    final SeaZone b = byId(to);
    final double reachable = math.max(reach(from), reach(to));
    return degreesBetween(a.lon, a.lat, b.lon, b.lat) <= reachable;
  }

  /// The zones a port opens onto: the water nearest it, and the water nearest
  /// that. A ship in Alexandria can put to sea in the Mediterranean at once.
  static List<int> zonesOfPort(double lon, double lat) {
    final int first = nearest(lon, lat);
    final List<int> result = <int>[first];
    for (final SeaZone zone in all) {
      if (zone.id == first) continue;
      if (degreesBetween(lon, lat, zone.lon, zone.lat) <= reach(first)) {
        result.add(zone.id);
      }
    }
    result.sort();
    return result;
  }

  /// The ports a fleet in [zoneId] can put in at: coastal provinces whose water
  /// includes this zone, nearest first.
  static List<int> portsOfZone(ProvinceMap map, int zoneId) {
    final List<int> result = <int>[];
    for (int i = 0; i < map.provinceCount; i++) {
      final definition = map.provinces[i];
      if (!definition.isCoastal) continue;
      if (zonesOfPort(definition.centerLon, definition.centerLat).contains(zoneId)) {
        result.add(i);
      }
    }
    return result;
  }
}

/// The water as polygons. Each named sea is a closed outline traced from the
/// cells of the world grid that no province covers, so a tap can be tested
/// against the water itself instead of guessing by nearest centre.
class SeaZoneShapes {
  SeaZoneShapes._(this._rings, this._bounds, this._water, this._names,
      this._namesArabic);

  final Map<int, List<List<double>>> _rings;
  final Map<int, List<double>> _bounds;

  /// The named water each sea province belongs to, so the panel can still be
  /// asked for a water id while the map selects the province itself.
  final Map<int, int> _water;

  /// What each sea province is called, so the panel can name the water the
  /// player actually opened rather than the ocean it sits in.
  final Map<int, String> _names;
  final Map<int, String> _namesArabic;

  String? nameOf(int zone) => _names[zone];

  String? nameArabicOf(int zone) => _namesArabic[zone];

  static SeaZoneShapes? _loaded;

  /// Null until the asset is read, in which case the nearest-centre rule stands.
  static SeaZoneShapes? get loaded => _loaded;

  static void loadFromJson(String source) {
    final Map<String, dynamic> data =
        jsonDecode(source) as Map<String, dynamic>;
    final Map<int, int> waters = <int, int>{};
    final Map<int, String> names = <int, String>{};
    final Map<int, String> namesArabic = <int, String>{};
    final Map<int, List<List<double>>> rings = <int, List<List<double>>>{};
    final Map<int, List<double>> bounds = <int, List<double>>{};
    for (final dynamic raw in (data['zones'] as List<dynamic>? ?? <dynamic>[])) {
      final Map<String, dynamic> zone = raw as Map<String, dynamic>;
      final int id = zone['id'] as int;
      final List<List<double>> rs = <List<double>>[];
      double minLon = double.infinity, minLat = double.infinity;
      double maxLon = -double.infinity, maxLat = -double.infinity;
      for (final dynamic r in (zone['rings'] as List<dynamic>? ?? <dynamic>[])) {
        final List<double> flat = (r as List<dynamic>)
            .map((dynamic e) => (e as num).toDouble())
            .toList();
        if (flat.length < 6) continue;
        rs.add(flat);
        for (int i = 0; i < flat.length; i += 2) {
          if (flat[i] < minLon) minLon = flat[i];
          if (flat[i] > maxLon) maxLon = flat[i];
          if (flat[i + 1] < minLat) minLat = flat[i + 1];
          if (flat[i + 1] > maxLat) maxLat = flat[i + 1];
        }
      }
      if (rs.isEmpty) continue;
      rings[id] = rs;
      bounds[id] = <double>[minLon, minLat, maxLon, maxLat];
      final dynamic water = zone['water'];
      if (water is int) waters[id] = water;
      final dynamic name = zone['name'];
      if (name is String && name.trim().isNotEmpty) names[id] = name.trim();
      final dynamic nameArabic = zone['nameArabic'];
      if (nameArabic is String && nameArabic.trim().isNotEmpty) {
        namesArabic[id] = nameArabic.trim();
      }
    }
    _loaded = SeaZoneShapes._(rings, bounds, waters, names, namesArabic);
  }

  /// Every ring of every zone (or of one zone), in degrees.
  void forEachRing(int? only, void Function(List<double> ring) visit) {
    _rings.forEach((int id, List<List<double>> rings) {
      if (only != null && id != only) return;
      for (final List<double> ring in rings) {
        visit(ring);
      }
    });
  }

  /// Every sea province the trace drew, so the map can give each its own
  /// shade and paint them all in one cached pass.
  void forEachZone(void Function(int zone) visit) {
    for (final int id in _rings.keys) {
      visit(id);
    }
  }

  /// The named water a sea province belongs to.
  int waterOf(int zone) => _water[zone] ?? zone;

  /// How many sea provinces the map has.
  int get count => _rings.length;

  /// The sea whose outline holds this point, or null if the point is on land or
  /// in water the trace left out.
  int? zoneAt(double lon, double lat) {
    for (final int id in _rings.keys) {
      final List<double> box = _bounds[id]!;
      if (lon < box[0] || lon > box[2] || lat < box[1] || lat > box[3]) continue;
      for (final List<double> ring in _rings[id]!) {
        if (_inside(ring, lon, lat)) return id;
      }
    }
    return null;
  }

  static bool _inside(List<double> ring, double x, double y) {
    bool inside = false;
    final int n = ring.length ~/ 2;
    for (int i = 0, j = n - 1; i < n; j = i++) {
      final double xi = ring[i * 2], yi = ring[i * 2 + 1];
      final double xj = ring[j * 2], yj = ring[j * 2 + 1];
      if ((yi > y) != (yj > y) &&
          x < xi + (y - yi) * (xj - xi) / (yj - yi)) {
        inside = !inside;
      }
    }
    return inside;
  }
}
