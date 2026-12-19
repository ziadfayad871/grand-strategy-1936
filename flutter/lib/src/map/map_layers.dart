import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import 'map_view.dart';

/// Rendering quality. Controls tile zoom, cache size and network concurrency.
enum MapQuality { low, medium, high }

/// One immutable snapshot of the map layers and quality. The painter takes a
/// snapshot so a repaint compares values, not a mutated shared object.
@immutable
class MapLayerSettings {
  const MapLayerSettings({
    this.satellite = true,
    this.terrain = false,
    this.political = true,
    this.provinceBorders = true,
    this.countryBorders = true,
    this.labels = true,
    this.units = true,
    this.dayNight = false,
    this.quality = MapQuality.medium,
    this.revision = 0,
  });

  /// Online satellite tiles over the bundled satellite picture.
  final bool satellite;

  /// Hillshade relief from the elevation (DEM) service.
  final bool terrain;

  /// Transparent political ownership colour over the imagery.
  final bool political;

  final bool provinceBorders;
  final bool countryBorders;
  final bool labels;
  final bool units;

  /// Real solar terminator for the game clock.
  final bool dayNight;

  final MapQuality quality;

  /// Bumped on every change so the painter repaints.
  final int revision;

  MapLayerSettings copyWith({
    bool? satellite,
    bool? terrain,
    bool? political,
    bool? provinceBorders,
    bool? countryBorders,
    bool? labels,
    bool? units,
    bool? dayNight,
    MapQuality? quality,
  }) =>
      MapLayerSettings(
        satellite: satellite ?? this.satellite,
        terrain: terrain ?? this.terrain,
        political: political ?? this.political,
        provinceBorders: provinceBorders ?? this.provinceBorders,
        countryBorders: countryBorders ?? this.countryBorders,
        labels: labels ?? this.labels,
        units: units ?? this.units,
        dayNight: dayNight ?? this.dayNight,
        quality: quality ?? this.quality,
        revision: revision + 1,
      );

  @override
  bool operator ==(Object other) => other is MapLayerSettings && other.revision == revision;

  @override
  int get hashCode => revision;
}

extension MapQualityTuning on MapQuality {
  /// Tile zoom adjustment: low saves bandwidth and memory, high is sharper.
  int get zoomOffset => switch (this) {
        MapQuality.low => -1,
        MapQuality.medium => 0,
        MapQuality.high => 1,
      };

  /// How many tiles beyond the visible edge are fetched in advance.
  int get prefetchMargin => switch (this) {
        MapQuality.low => 0,
        MapQuality.medium => 1,
        MapQuality.high => 1,
      };

  String get labelEn => switch (this) {
        MapQuality.low => 'Low',
        MapQuality.medium => 'Medium',
        MapQuality.high => 'High',
      };

  String get labelAr => switch (this) {
        MapQuality.low => 'منخفضة',
        MapQuality.medium => 'متوسطة',
        MapQuality.high => 'عالية',
      };
}

/// The live settings, shared by the map screen and the canvas.
class MapLayers extends ChangeNotifier {
  MapLayers._();

  static final MapLayers instance = MapLayers._();

  MapLayerSettings value = const MapLayerSettings();

  void update(MapLayerSettings next) {
    final MapLayerSettings cur = value;
    final bool same = next.satellite == cur.satellite &&
        next.terrain == cur.terrain &&
        next.political == cur.political &&
        next.provinceBorders == cur.provinceBorders &&
        next.countryBorders == cur.countryBorders &&
        next.labels == cur.labels &&
        next.units == cur.units &&
        next.dayNight == cur.dayNight &&
        next.quality == cur.quality;
    if (same) return;
    // A caller may hand in a fresh `const MapLayerSettings(...)` with revision
    // 0; the shared snapshot always carries a strictly rising revision so the
    // painter and the cached ground see the change.
    value = MapLayerSettings(
      satellite: next.satellite,
      terrain: next.terrain,
      political: next.political,
      provinceBorders: next.provinceBorders,
      countryBorders: next.countryBorders,
      labels: next.labels,
      units: next.units,
      dayNight: next.dayNight,
      quality: next.quality,
      revision: cur.revision + 1,
    );
    notifyListeners();
  }

  void resetForTest() {
    value = const MapLayerSettings();
    notifyListeners();
  }

  void toggleSatellite() => update(value.copyWith(satellite: !value.satellite));
  void toggleTerrain() => update(value.copyWith(terrain: !value.terrain));
  void togglePolitical() => update(value.copyWith(political: !value.political));
  void toggleProvinceBorders() => update(value.copyWith(provinceBorders: !value.provinceBorders));
  void toggleCountryBorders() => update(value.copyWith(countryBorders: !value.countryBorders));
  void toggleLabels() => update(value.copyWith(labels: !value.labels));
  void toggleUnits() => update(value.copyWith(units: !value.units));
  void toggleDayNight() => update(value.copyWith(dayNight: !value.dayNight));
  void setQuality(MapQuality quality) {
    if (quality == value.quality) return;
    update(value.copyWith(quality: quality));
  }
}

/// The six named zoom levels of the satellite map, from the whole planet down
/// to a city block. The thresholds are screen pixels per map pixel.
class ZoomLevels {
  ZoomLevels._();

  static const List<double> starts = <double>[0.0, 2.2, 6.0, 18.0, 70.0, 320.0];

  static const List<String> namesEn = <String>[
    'Global',
    'Continent',
    'Country',
    'Province',
    'City',
    'Close-up',
  ];

  static const List<String> namesAr = <String>[
    'العالم',
    'القارة',
    'الدولة',
    'المقاطعة',
    'المدينة',
    'قريب جداً',
  ];

  /// 0-based level for a map scale.
  static int indexFor(double scale) {
    int index = 0;
    for (int i = 0; i < starts.length; i++) {
      if (scale >= starts[i]) index = i;
    }
    return index;
  }

  static String nameFor(double scale, {required bool arabic}) {
    final int i = indexFor(scale);
    return arabic ? namesAr[i] : namesEn[i];
  }
}

/// A round scale-bar length in kilometres that fits in [maxPixels].
///
/// At the equator one degree of longitude is 111.32 km and the 360 degrees of
/// the world are [MapViewport.mapWidth] map pixels, so the kilometres per
/// screen pixel grow when the camera pulls back. Latitude is corrected by
/// cos(lat) for a scale bar read at a given latitude.
double scaleBarKm({
  required double scale,
  required double latDeg,
  double maxPixels = 84,
}) {
  if (scale <= 0) return 0;
  final double kmPerMapPixel = 111.32 * 360 / MapViewport.mapWidth; // at the equator
  final double cosLat = math.cos(latDeg.clamp(-85.0, 85.0) * math.pi / 180.0).abs().clamp(0.05, 1.0);
  final double kmPerScreenPixel = kmPerMapPixel * cosLat / scale;
  final double maxKm = kmPerScreenPixel * maxPixels;
  const List<double> nice = <double>[
    10000, 5000, 2000, 1000, 500, 200, 100, 50, 20, 10, 5, 2, 1, 0.5, 0.2, 0.1, 0.05, 0.02, 0.01,
  ];
  for (final double value in nice) {
    if (value <= maxKm) return value;
  }
  return nice.last;
}

/// Formats a scale-bar length without a trailing ".0".
String formatKm(double km) {
  if (km >= 1) return '${km.round()} km';
  final int metres = (km * 1000).round();
  return '$metres m';
}
