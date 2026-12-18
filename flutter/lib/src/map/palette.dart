import 'province_definition.dart';
import 'province_map.dart';

/// Port of MapRenderer palette building from web/map.js.
///
/// Every nation gets its own colour, derived from the map and the player
/// choice, and no two nations that share a border get colours the eye
/// confuses.
class MapPalette {
  static const List<List<int>> families = [
    [196, 110, 78], // terracotta
    [198, 152, 68], // ochre
    [140, 142, 78], // olive
    [88, 130, 122], // teal
    [104, 120, 134], // slate
    [210, 182, 136], // sand
    [168, 88, 74], // brick
    [112, 140, 166], // dusty blue
    [124, 134, 90], // moss
    [178, 126, 98], // clay
    [102, 144, 126], // sea green
    [156, 96, 62], // rust
    [214, 192, 150], // wheat
    [150, 146, 130], // stone
    [176, 112, 74], // copper
    [96, 124, 102], // pine
    [146, 106, 112], // plum
    [94, 106, 136], // indigo
    [186, 138, 88], // amber
    [118, 122, 108], // ash
  ];

  static const List<int> playerColor = [202, 86, 52];
  static const List<int> ink = [56, 52, 42];

  static const int seaColor = 0xFFC6D6D5;
  static const int unownedColor = 0xFFEDE4CE;
  static const int selectionColor = 0xFFD9A33C;
  static const int hairlineInk = 0x6B121820; // rgba(18,24,32,0.42)

  final ProvinceMap map;
  late List<int> nationColor; // ARGB
  late List<int> nationBorder; // ARGB

  MapPalette(this.map) {
    buildPalette(null);
  }

  static double colorDistance(List<int> a, List<int> b) {
    final double dr = (a[0] - b[0]).toDouble();
    final double dg = (a[1] - b[1]).toDouble();
    final double db = (a[2] - b[2]).toDouble();
    return _sqrt(2 * dr * dr + 4 * dg * dg + 3 * db * db);
  }

  static double _sqrt(double v) {
    // Newton's method keeps this file independent of dart:math's sqrt import
    // for exact parity with JS Math.sqrt on the same inputs.
    if (v <= 0) return 0;
    double x = v;
    for (int i = 0; i < 40; i++) {
      final double next = 0.5 * (x + v / x);
      if ((next - x).abs() < 1e-12) return next;
      x = next;
    }
    return x;
  }

  static double hueOf(List<int> color) {
    final double r = color[0] / 255, g = color[1] / 255, b = color[2] / 255;
    final double max = _max3(r, g, b);
    final double min = _min3(r, g, b);
    final double d = max - min;
    if (d < 1e-6) return 0;
    double h;
    if (max == r) {
      h = ((g - b) / d) % 6;
    } else if (max == g) {
      h = (b - r) / d + 2;
    } else {
      h = (r - g) / d + 4;
    }
    return (h * 60 + 360) % 360;
  }

  static double _max3(double a, double b, double c) => a > b ? (a > c ? a : c) : (b > c ? b : c);
  static double _min3(double a, double b, double c) => a < b ? (a < c ? a : c) : (b < c ? b : c);

  static List<int> mixInk(List<int> color, double amount) {
    return [
      _round(color[0] * (1 - amount) + ink[0] * amount),
      _round(color[1] * (1 - amount) + ink[1] * amount),
      _round(color[2] * (1 - amount) + ink[2] * amount),
    ];
  }

  static int _round(num v) => v.round();

  static int argb(List<int> rgb, [int alpha = 255]) => (alpha << 24) | (rgb[0] << 16) | (rgb[1] << 8) | rgb[2];

  void buildPalette(int? playerNation) {
    final List<ProvinceDefinition> provinces = map.provinces;
    const int columns = 96, rows = 48;
    final double spanLon = _max2(1e-6, map.maxLon - map.minLon);
    final double spanLat = _max2(1e-6, map.maxLat - map.minLat);
    final List<List<int>?> cells = List<List<int>?>.filled(columns * rows, null);

    int cellOf(ProvinceDefinition province) {
      final double lon = (province.minLon + province.maxLon) / 2;
      final double lat = (province.minLat + province.maxLat) / 2;
      final int column = _minInt(columns - 1, _maxInt(0, ((lon - map.minLon) / spanLon * columns).floor()));
      final int row = _minInt(rows - 1, _maxInt(0, ((lat - map.minLat) / spanLat * rows).floor()));
      return row * columns + column;
    }

    for (int i = 0; i < provinces.length; i++) {
      final int cell = cellOf(provinces[i]);
      (cells[cell] ??= <int>[]).add(i);
    }

    final List<Set<int>?> neighbours = List<Set<int>?>.filled(map.nations.length, null);

    bool touches(ProvinceDefinition a, ProvinceDefinition b) {
      const double pad = 0.15;
      return a.minLon - pad <= b.maxLon &&
          b.minLon - pad <= a.maxLon &&
          a.minLat - pad <= b.maxLat &&
          b.minLat - pad <= a.maxLat;
    }

    for (int i = 0; i < provinces.length; i++) {
      final ProvinceDefinition province = provinces[i];
      if (province.nationId == 0) continue;
      final int base = cellOf(province);
      final int row = base ~/ columns;
      final int column = base % columns;
      for (int dr = -2; dr <= 2; dr++) {
        for (int dc = -2; dc <= 2; dc++) {
          final int r = row + dr;
          final int c = column + dc;
          if (r < 0 || c < 0 || r >= rows || c >= columns) continue;
          final List<int>? bucket = cells[r * columns + c];
          if (bucket == null) continue;
          for (int j = 0; j < bucket.length; j++) {
            final ProvinceDefinition other = provinces[bucket[j]];
            if (other.nationId == 0 || other.nationId == province.nationId) continue;
            if (!touches(province, other)) continue;
            (neighbours[province.nationId] ??= <int>{}).add(other.nationId);
          }
        }
      }
    }

    final List<List<int>> palette = <List<int>>[];
    for (final List<int> family in families) {
      palette.add(family);
      palette.add([
        _minInt(255, _round(family[0] * 1.12)),
        _minInt(255, _round(family[1] * 1.10)),
        _minInt(255, _round(family[2] * 1.06)),
      ]);
      palette.add([
        _round(family[0] * 0.84),
        _round(family[1] * 0.84),
        _round(family[2] * 0.86),
      ]);
    }

    final List<List<int>?> chosen = List<List<int>?>.filled(map.nations.length, null);
    final List<bool> taken = List<bool>.filled(map.nations.length, false);

    double gapTo(int id, List<int> color, List<int>? extra) {
      double gap = 1e9;
      final Set<int>? against = neighbours[id];
      if (against != null) {
        for (final int otherId in against) {
          if (!taken[otherId]) continue;
          final double d = colorDistance(color, chosen[otherId]!);
          if (d < gap) gap = d;
        }
      }
      if (extra != null) {
        final double d = colorDistance(color, extra);
        if (d < gap) gap = d;
      }
      return gap;
    }

    for (int i = 0; i < map.nations.length; i++) {
      final int start = (i * 11) % palette.length;
      List<int> best = palette[start];
      double bestScore = -1e9;
      for (int attempt = 0; attempt < palette.length; attempt++) {
        final int index = (start + attempt) % palette.length;
        final double score = gapTo(i, palette[index], null) - attempt * 0.6;
        if (score > bestScore) {
          bestScore = score;
          best = palette[index];
        }
      }
      chosen[i] = best;
      taken[i] = true;
    }

    if (playerNation != null && playerNation > 0 && playerNation < map.nations.length) {
      chosen[playerNation] = playerColor;
      final Set<int>? around = neighbours[playerNation];
      if (around != null) {
        for (final int nearId in around) {
          if (!taken[nearId]) continue;
          if (colorDistance(chosen[nearId]!, playerColor) < 130) {
            List<int>? replacement;
            double replacementScore = -1;
            for (int q = 0; q < palette.length; q++) {
              final double hueQ = hueOf(palette[q]);
              if (hueQ < 55 || hueQ > 235) continue;
              final double score = gapTo(nearId, palette[q], playerColor);
              if (score > replacementScore) {
                replacementScore = score;
                replacement = palette[q];
              }
            }
            if (replacement != null &&
                colorDistance(replacement, playerColor) > colorDistance(chosen[nearId]!, playerColor)) {
              chosen[nearId] = replacement;
            }
          }
        }
      }
    }

    nationColor = List<int>.generate(map.nations.length, (int i) {
      final List<int> fill = chosen[i] ?? palette[0];
      return argb(_deepenIfPale(fill));
    });
    nationBorder = List<int>.generate(map.nations.length, (int i) {
      final List<int> fill = chosen[i] ?? palette[0];
      return argb(mixInk(fill, 0.45));
    });
  }

  /// The palette is chosen against the same families the web build uses, so a
  /// nation keeps the family it always had; but the sand, wheat, stone and ash
  /// families are so light that on a phone at world zoom a country wearing one
  /// reads as unfilled paper. Pull those down to a mid tone and leave every other
  /// nation exactly as it was.
  static List<int> _deepenIfPale(List<int> color) {
    final double lum = (0.299 * color[0] + 0.587 * color[1] + 0.114 * color[2]) / 255.0;
    const double ceiling = 0.60;
    if (lum <= ceiling) return color;
    final double k = ceiling / lum;
    return <int>[
      (color[0] * k).round(),
      (color[1] * k).round(),
      (color[2] * k).round(),
    ];
  }

  int colorForOwner(int owner) => owner == 0 ? unownedColor : nationColor[owner];

  static double _max2(double a, double b) => a > b ? a : b;
  static int _maxInt(int a, int b) => a > b ? a : b;
  static int _minInt(int a, int b) => a < b ? a : b;
}
