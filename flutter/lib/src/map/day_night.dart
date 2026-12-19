import 'dart:math' as math;
import 'dart:ui' show Path;

import '../core/game_time.dart';
import 'province_map.dart';

/// The sun over the game world, computed from the simulation clock.
///
/// The game clock is one tick per hour, 30 days per month, 12 months per
/// year. The formulas are the usual low-precision solar ones: the subsolar
/// point moves 15 degrees west per hour, and the sun's declination follows the
/// game date's day of year, so December lights the south and June lights the
/// north. This is the same date the top bar shows; there is no separate clock.
class SolarPosition {
  const SolarPosition(this.declination, this.subsolarLon);

  /// Sun declination in radians (+ north, - south).
  final double declination;

  /// Longitude of the point where the sun is overhead, in degrees (-180..180).
  final double subsolarLon;

  @override
  bool operator ==(Object other) =>
      other is SolarPosition &&
      other.declination == declination &&
      other.subsolarLon == subsolarLon;

  @override
  int get hashCode => Object.hash(declination, subsolarLon);
}

/// The sun at a game [tick].
SolarPosition solarPositionAtTick(int tick) => solarPositionAt(GameTime.dateAt(tick));

/// The sun at a game date and hour.
SolarPosition solarPositionAt(GameDate date) {
  final int dayOfYear = (date.month - 1) * GameTime.daysPerMonth + date.day;
  // day 355 in the north is the December solstice, day 172 the June solstice
  final double declination = -23.44 * math.pi / 180.0 *
      math.cos(2.0 * math.pi * (dayOfYear + 10) / GameTime.daysPerYear);
  // the middle of the hour is the hour + 0.5, and the subsolar meridian runs
  // west 15 degrees each hour from 180 at 00:00 UTC
  final double hours = date.hour + 0.5;
  double subsolar = 180.0 - hours * 15.0;
  subsolar = ((subsolar + 180.0) % 360.0 + 360.0) % 360.0 - 180.0;
  return SolarPosition(declination, subsolar);
}

/// Sine of the sun's elevation above the horizon at a place: positive by day,
/// negative by night.
double solarElevationSin(double latDeg, double lonDeg, SolarPosition sun) {
  final double lat = latDeg * math.pi / 180.0;
  final double dLon = (lonDeg - sun.subsolarLon) * math.pi / 180.0;
  return math.sin(lat) * math.sin(sun.declination) +
      math.cos(lat) * math.cos(sun.declination) * math.cos(dLon);
}

/// Latitude of the terminator (sun on the horizon) at a given longitude.
double terminatorLatitude(double lonDeg, SolarPosition sun) {
  double dec = sun.declination;
  double h = (lonDeg - sun.subsolarLon) * math.pi / 180.0;
  // cos(h) and tan(dec) can both go to zero at the poles and at an equinox;
  // clamp the terms so the line stays finite all the way round
  final double tanDec = math.tan(dec);
  if (tanDec.abs() < 1e-5) {
    // equinox: the terminator is a meridian at 90 degrees from the sun
    return math.cos(h) >= 0 ? -89.0 : 89.0;
  }
  final double value = (-math.cos(h) / tanDec).clamp(-1e4, 1e4);
  return math.atan(value) * 180.0 / math.pi;
}

/// True when the point is in night right now.
bool isNightAt(double latDeg, double lonDeg, SolarPosition sun) =>
    solarElevationSin(latDeg, lonDeg, sun) < 0;

/// The night side of the planet as a path in the map's 2048 x 1024 world.
///
/// The terminator is traced from the west edge of the map to the east edge at
/// every longitude, and the night side is closed through the pole that is away
/// from the sun: the north pole in the northern winter, the south pole in the
/// northern summer. Nothing is random and nothing is mirrored: Cairo is in
/// daylight at noon Cairo time and in darkness at midnight.
Path nightPath(ProvinceMap map, SolarPosition sun, {double mapWidth = 2048, double mapHeight = 1024}) {
  final Path path = Path();
  final double spanLon = map.maxLon - map.minLon;
  final double spanLat = map.maxLat - map.minLat;
  if (spanLon <= 0 || spanLat <= 0) return path;
  final bool nightNorth = sun.declination < 0;
  final int steps = 180;

  double xOf(double lon) => (lon - map.minLon) / spanLon * mapWidth;
  double yOf(double lat) => (map.maxLat - lat) / spanLat * mapHeight;

  // start at the north-west corner, walk the terminator, close through the pole
  if (nightNorth) {
    path.moveTo(xOf(map.minLon), 0);
    for (int i = 0; i <= steps; i++) {
      final double lon = map.minLon + spanLon * i / steps;
      final double lat = terminatorLatitude(lon, sun);
      path.lineTo(xOf(lon), yOf(lat).clamp(0.0, mapHeight));
    }
    path.lineTo(xOf(map.maxLon), 0);
  } else {
    path.moveTo(xOf(map.minLon), mapHeight);
    for (int i = 0; i <= steps; i++) {
      final double lon = map.minLon + spanLon * i / steps;
      final double lat = terminatorLatitude(lon, sun);
      path.lineTo(xOf(lon), yOf(lat).clamp(0.0, mapHeight));
    }
    path.lineTo(xOf(map.maxLon), mapHeight);
  }
  path.close();
  return path;
}
