import 'package:flutter/material.dart';

import 'map_view.dart';
import 'palette.dart';
import 'province_map.dart';

/// Everything about the map a player actually sees, in one place: the fill of a
/// country, the weight of the two border pens, and the size and weight of the
/// two names. Four presets live here - the one the game ships and the three
/// designs that were shown next to it - so the same renderer draws all of them
/// and they are comparable frame for frame.
class MapStyle {
  const MapStyle({
    required this.name,
    required this.seaColor,
    this.fillOverride,
    required this.countryWidth,
    required this.provinceWidth,
    required this.countryBorderColor,
    required this.provinceBorderColor,
    required this.countryWeight,
    required this.countryMaxHeight,
    required this.countrySmallHeight,
    required this.countryNameColor,
    required this.provinceLabels,
    required this.provinceLabelSize,
    required this.provinceLabelColor,
    this.countryFullAtScale = MapViewport.countryLabelFullAtScale,
    this.countryFadeOutAtScale = MapViewport.countryLabelFadeOutAtScale,
    this.provinceFadeInAtScale = MapViewport.provinceLabelFadeInAtScale,
    this.provinceFullAtScale = MapViewport.provinceLabelFullAtScale,
    this.latinNames = false,
    this.provinceShading = false,
    this.terrainFillAlpha = 1.0,
  });

  final String name;
  final int seaColor;

  /// Per-nation fill, when a design wants its own colours. Null uses the
  /// palette the map file carries.
  final List<int>? fillOverride;
  final double countryWidth;
  final double provinceWidth;
  final int countryBorderColor;
  final int provinceBorderColor;
  final FontWeight countryWeight;
  final double countryMaxHeight;
  final double countrySmallHeight;
  final int countryNameColor;
  final bool provinceLabels;
  final double provinceLabelSize;
  final int provinceLabelColor;
  final double countryFullAtScale;
  final double countryFadeOutAtScale;
  final double provinceFadeInAtScale;
  final double provinceFullAtScale;

  /// Which script the names are written in: Arabic from our data, or the Latin
  /// names the map file also carries. AoC ships Latin names; ours is Arabic
  /// first, so this is the one place the choice is made.
  final bool latinNames;

  /// Age of Civilizations shades every province a little, so a country reads as
  /// one colour made of many; Age of History paints the whole country flat. Both
  /// are the same renderer with this one switch.
  final bool provinceShading;

  /// How opaque a country's political colour is when the satellite ground is
  /// underneath it: at 1 the ground is hidden, below 1 the terrain shows
  /// through the colour. Heat maps have their own weight in the painter.
  final double terrainFillAlpha;

  int fillFor(MapPalette palette, int owner, [int province = -1]) {
    final int base = (fillOverride != null && owner >= 0 && owner < fillOverride!.length)
        ? fillOverride![owner]
        : palette.colorForOwner(owner);
    if (!provinceShading || province < 0) return base;
    return _shade(base, province);
  }

  /// A few percent either way, from the province id: the same province is always
  /// the same shade, so the map does not shimmer between frames.
  static int _shade(int color, int province) {
    final int hash = (province * 2654435761) & 0x7fffffff;
    final double amount = ((hash % 100) / 100.0 - 0.5) * 0.16;
    int channel(int value) {
      final int next = (value + (value * amount)).round();
      return next < 0 ? 0 : (next > 255 ? 255 : next);
    }

    final int a = (color >> 24) & 0xFF;
    return (a << 24) |
        (channel((color >> 16) & 0xFF) << 16) |
        (channel((color >> 8) & 0xFF) << 8) |
        channel(color & 0xFF);
  }

  /// The pen the map ships with: heavier between countries than inside them,
  /// both thinning as the map is pulled back.
  static MapStyle aoc() => const MapStyle(
        name: 'aoc',
        seaColor: MapPalette.seaColor,
        countryWidth: 1.6,
        provinceWidth: 0.7,
        countryBorderColor: 0xCC12181F,
        provinceBorderColor: 0x33121820,
        countryWeight: FontWeight.w700,
        countryMaxHeight: 20,
        countrySmallHeight: 13,
        countryNameColor: 0xFFFFFFFF,
        provinceLabels: true,
        provinceLabelSize: MapViewport.provinceLabelScreenSize,
        provinceLabelColor: 0xFFFFFFFF,
      );

  /// Design 1: the classic. Fully saturated flat fills, a thick dark country
  /// line, thin province lines, and only the country names - large.
  static MapStyle aocClassic(ProvinceMap map, {bool latin = false}) => MapStyle(
        latinNames: latin,
        name: 'aoc_classic',
        seaColor: 0xFF2A6499,
        fillOverride: saturatedFills(map, 1.45),
        countryWidth: 1.8,
        provinceWidth: 0.6,
        countryBorderColor: 0xFF0B1014,
        provinceBorderColor: 0x55101820,
        countryWeight: FontWeight.w800,
        countryMaxHeight: 30,
        countrySmallHeight: 18,
        countryNameColor: 0xFFFFFFFF,
        provinceLabels: false,
        provinceLabelSize: 11,
        provinceLabelColor: 0xFFFFFFFF,
        countryFullAtScale: 2.2,
        countryFadeOutAtScale: 3.6,
      );

  /// Design 2: the classic with province names appearing from mid zoom.
  static MapStyle aocWithProvinces(ProvinceMap map, {bool latin = false}) => MapStyle(
        latinNames: latin,
        name: 'aoc_province_names',
        seaColor: 0xFF2A6499,
        fillOverride: saturatedFills(map, 1.45),
        countryWidth: 1.8,
        provinceWidth: 0.6,
        countryBorderColor: 0xFF0B1014,
        provinceBorderColor: 0x55101820,
        countryWeight: FontWeight.w800,
        countryMaxHeight: 30,
        countrySmallHeight: 18,
        countryNameColor: 0xFFFFFFFF,
        provinceLabels: true,
        provinceLabelSize: 12,
        provinceLabelColor: 0xFFFFFFFF,
        provinceFadeInAtScale: 1.6,
        provinceFullAtScale: 2.1,
        countryFullAtScale: 2.2,
        countryFadeOutAtScale: 3.6,
      );

  /// Design 3: crisp paper. Lighter fills, one dark line that holds the shape,
  /// a flat sea, and country names in a heavier weight - a calmer read.
  static MapStyle crispPaper(ProvinceMap map, {bool latin = false}) => MapStyle(
        latinNames: latin,
        name: 'crisp_paper',
        seaColor: 0xFF4C86BC,
        fillOverride: paperFills(map),
        countryWidth: 1.5,
        provinceWidth: 0.5,
        countryBorderColor: 0xFF1B2228,
        provinceBorderColor: 0x441B2228,
        countryWeight: FontWeight.w900,
        countryMaxHeight: 24,
        countrySmallHeight: 15,
        countryNameColor: 0xFF14202A,
        provinceLabels: true,
        provinceLabelSize: 11,
        provinceLabelColor: 0xFF2A3540,
        countryFullAtScale: 2.2,
        countryFadeOutAtScale: 3.6,
      );

  /// Design 4: high contrast. A handful of bold colours dealt out so that no two
  /// neighbours share one, wide gaps, and names that cannot be missed.
  static MapStyle highContrast(ProvinceMap map,
          {bool latin = false, bool provinceShading = false}) =>
      MapStyle(
        latinNames: latin,
        provinceShading: provinceShading,
        name: 'high_contrast',
        seaColor: 0xFF2A6499,
        fillOverride: highContrastFills(map),
        // Bold enough to survive a phone screen: the country line holds the
        // border, the province line reads as a dotted seam inside a country.
        countryWidth: 1.35,
        provinceWidth: 0.55,
        countryBorderColor: 0xFF0D1F2E,
        provinceBorderColor: 0x66101010,
        countryWeight: FontWeight.w800,
        // AoC's country name labels the country, it does not shout: about half
        // the size it was, and it sits inside the ground it names
        countryMaxHeight: 13,
        countrySmallHeight: 9,
        countryNameColor: 0xFFFFFFFF,
        provinceLabels: true,
        provinceLabelSize: 11,
        provinceLabelColor: 0xFFFFFFFF,
        countryFullAtScale: 2.2,
        countryFadeOutAtScale: 3.6,
        // Subtle ownership colour: the satellite ground stays the dominant
        // layer, the country tint only says who holds the ground.
        terrainFillAlpha: 0.28,
      );

  /// The map's own colours, pushed towards full saturation: flat, no shading,
  /// the way the old game looks.
  static List<int> saturatedFills(ProvinceMap map, double boost) {
    final MapPalette palette = MapPalette(map);
    final List<int> fills = <int>[];
    for (int i = 0; i < map.nations.length; i++) {
      fills.add(_saturate(palette.colorForOwner(i), boost));
    }
    return fills;
  }

  /// The map's own colours washed towards white, so the dark border and the dark
  /// names do the work.
  static List<int> paperFills(ProvinceMap map) {
    final MapPalette palette = MapPalette(map);
    final List<int> fills = <int>[];
    for (int i = 0; i < map.nations.length; i++) {
      fills.add(_mix(palette.colorForOwner(i), 0xFFFFFFFF, 0.42));
    }
    return fills;
  }

  /// Six bold colours dealt out greedily: a nation never takes a colour one of
  /// its neighbours already holds, so two countries that touch cannot read as one.
  static List<int> highContrastFills(ProvinceMap map) {
    const List<int> bold = <int>[
      0xFFD9403A, // red
      0xFF2F6FB5, // blue
      0xFFE0A32E, // amber
      0xFF3E8E5A, // green
      0xFF7B4FA8, // violet
      0xFFE07B39, // orange
      0xFF2E8C93, // teal
      0xFFB03A6B, // magenta
    ];
    final List<int> fills = List<int>.filled(map.nations.length, bold.first);
    final List<Set<int>> neighbours =
        List<Set<int>>.generate(map.nations.length, (int _) => <int>{});
    for (int p = 0; p < map.provinces.length; p++) {
      final int a = map.provinces[p].nationId;
      for (int k = 0; k < map.neighborCount(p); k++) {
        final int other = map.provinces[map.neighborAt(p, k)].nationId;
        if (other == a) continue;
        neighbours[a].add(other);
        neighbours[other].add(a);
      }
    }
    for (int n = 1; n < map.nations.length; n++) {
      final Set<int> taken = <int>{};
      for (final int other in neighbours[n]) {
        if (other > 0 && other < n) taken.add(fills[other]);
      }
      int pick = bold.first;
      for (final int colour in bold) {
        if (!taken.contains(colour)) {
          pick = colour;
          break;
        }
      }
      fills[n] = pick;
    }
    return fills;
  }

  static int _saturate(int argb, double boost) {
    final int a = (argb >> 24) & 0xFF;
    final int r = (argb >> 16) & 0xFF;
    final int g = (argb >> 8) & 0xFF;
    final int b = argb & 0xFF;
    final int grey = ((r * 30 + g * 59 + b * 11) / 100).round();
    int channel(int c) => (grey + (c - grey) * boost).round().clamp(0, 255);
    return (a << 24) | (channel(r) << 16) | (channel(g) << 8) | channel(b);
  }

  static int _mix(int from, int to, double t) {
    final int a1 = (from >> 24) & 0xFF, a2 = (to >> 24) & 0xFF;
    final int r1 = (from >> 16) & 0xFF, r2 = (to >> 16) & 0xFF;
    final int g1 = (from >> 8) & 0xFF, g2 = (to >> 8) & 0xFF;
    final int b1 = from & 0xFF, b2 = to & 0xFF;
    int mix(int x, int y) => (x + (y - x) * t).round().clamp(0, 255);
    return (mix(a1, a2) << 24) | (mix(r1, r2) << 16) | (mix(g1, g2) << 8) | mix(b1, b2);
  }
}
