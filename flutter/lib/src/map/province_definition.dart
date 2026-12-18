import 'dart:typed_data';

/// The religions a province can be counted in. The order is part of the map format.
class ReligionSlot {
  static const int muslim = 0;
  static const int christian = 1;
  static const int jewish = 2;
  static const int hindu = 3;
  static const int buddhist = 4;
  static const int folk = 5;
  static const int none = 6;
  static const int other = 7;
  static const int count = 8;

  static const List<String> nameArabic = [
    'Muslims', 'Christians', 'Jews', 'Hindus', 'Buddhists', 'Folk religions', 'No religion', 'Others'
  ];

  static int slotOf(String? bucket) {
    switch ((bucket ?? '').trim().toLowerCase()) {
      case 'muslim':
        return muslim;
      case 'christian':
        return christian;
      case 'jewish':
        return jewish;
      case 'hindu':
        return hindu;
      case 'buddhist':
        return buddhist;
      case 'folk':
        return folk;
      case 'none':
        return none;
      default:
        return other;
    }
  }
}

/// One province: its owner, its real name from the source data, and its rings
/// in degrees. Port of ProvinceDefinition.cs.
class ProvinceDefinition {
  static const int flagCoastal = 1;

  int id = 0;
  int nationId = 0;
  String adm1Code = '';
  String name = '';
  String nameArabic = '';
  double centerLon = 0;
  double centerLat = 0;
  double minLon = 0;
  double minLat = 0;
  double maxLon = 0;
  double maxLat = 0;

  /// Index into Points where each ring begins (in point pairs).
  Int32List ringStart = Int32List(0);

  /// Number of points in each ring.
  Int32List ringLength = Int32List(0);

  /// Flat lon/lat pairs.
  Float32List points = Float32List(0);
  double areaDeg2 = 0;
  int flags = 0;
  int population = 0;
  Uint8List religion = Uint8List(ReligionSlot.count);

  bool get hasReligion {
    int total = 0;
    for (int i = 0; i < religion.length; i++) {
      total += religion[i];
    }
    return total > 0;
  }

  bool get isCoastal => (flags & flagCoastal) != 0;

  bool containsPoint(double lon, double lat) {
    if (lon < minLon || lon > maxLon || lat < minLat || lat > maxLat) return false;
    bool inside = false;
    for (int r = 0; r < ringStart.length; r++) {
      final int start = ringStart[r] * 2;
      final int count = ringLength[r];
      if (count < 3) continue;
      for (int i = 0, j = count - 1; i < count; j = i++) {
        final double xi = points[start + i * 2];
        final double yi = points[start + i * 2 + 1];
        final double xj = points[start + j * 2];
        final double yj = points[start + j * 2 + 1];
        if (((yi > lat) != (yj > lat)) && (lon < (xj - xi) * (lat - yi) / (yj - yi) + xi)) {
          inside = !inside;
        }
      }
    }
    return inside;
  }

  double distanceSquaredToCenter(double lon, double lat) {
    final double dx = lon - centerLon;
    final double dy = lat - centerLat;
    return dx * dx + dy * dy;
  }
}

/// A nation as it exists in the map file for one era.
/// Nation id 0 is the unowned/neutral slot.
class NationDefinition {
  int id = 0;
  String tag = '';
  String name = '';
  String nameArabic = '';
  int red = 0;
  int green = 0;
  int blue = 0;
  int capitalProvince = 0;
}
