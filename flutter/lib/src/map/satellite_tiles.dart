import 'dart:async';
import 'dart:collection';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';

import 'map_layers.dart';

// Real satellite imagery over the whole world.
//
// The notes below describe the pipeline. The bundled NASA Blue Marble picture
///
/// The game map is equirectangular (longitude -180..180 across, latitude
/// 90..-90 down). Satellite imagery on the web is served as Web Mercator XYZ
/// tiles. This file converts between the two, fetches the tiles the camera can
/// see, decodes them once, keeps them in a memory LRU and on disk, and hands
/// the images to the painter, which places each tile strip by strip so the
/// Mercator stretch cancels out and coastlines land on the province borders.
///
/// Two licensed providers are wired in:
///  - Esri World Imagery (ArcGIS Online), used for close detail.
///  - Sentinel-2 cloudless (EOX, CC BY 4.0, modified Copernicus data), used as
///    the fallback and as the base at low zoom.
/// Esri World Hillshade is the terrain (relief) layer.
///
/// The bundled NASA Blue Marble picture (`assets/maps/terrain-satellite.jpg`)
/// stays underneath as the offline and first-frame fallback, so the map never

/// Web Mercator clamps latitude to this value (the square world).
const double kMercatorMaxLat = 85.0511287798066;

/// One map tile address.
@immutable
class TileKey {
  const TileKey(this.kind, this.z, this.x, this.y);

  final TileKind kind;
  final int z;
  final int x;
  final int y;

  @override
  bool operator ==(Object other) =>
      other is TileKey && other.kind == kind && other.z == z && other.x == x && other.y == y;

  @override
  int get hashCode => Object.hash(kind, z, x, y);

  @override
  String toString() => '${kind.name}/$z/$x/$y';
}

enum TileKind { imagery, hillshade }

/// One imagery or hillshade provider: a URL template, its top zoom and the
/// credit its licence requires.
class TileProvider {
  const TileProvider({
    required this.id,
    required this.name,
    required this.attribution,
    required this.template,
    required this.maxZoom,
    this.minZoom = 0,
    this.commercial = true,
  });

  final String id;
  final String name;
  final String attribution;

  /// URL template with `{z}`, `{x}` and `{y}`.
  final String template;
  final int maxZoom;
  final int minZoom;
  final bool commercial;

  String url(int z, int x, int y) => template
      .replaceAll('{z}', '$z')
      .replaceAll('{x}', '$x')
      .replaceAll('{y}', '$y');
}

class TileProviders {
  TileProviders._();

  /// EOX Sentinel-2 cloudless 2020, Web Mercator. CC BY 4.0: free to use,
  /// including commercially, with the credit below.
  static const TileProvider sentinel2 = TileProvider(
    id: 'sentinel2',
    name: 'Sentinel-2 cloudless',
    attribution: 'Sentinel-2 cloudless by EOX IT Services GmbH '
        '(modified Copernicus Sentinel data 2020, CC BY 4.0)',
    template: 'https://tiles.maps.eox.at/wmts/1.0.0/s2cloudless-2020_3857/default/g/{z}/{y}/{x}.jpg',
    maxZoom: 14,
  );

  /// Esri World Imagery. Free with attribution for non-commercial use; a
  /// commercial release needs an ArcGIS Online agreement (see docs/satellite-map.md).
  static const TileProvider esriImagery = TileProvider(
    id: 'esri_imagery',
    name: 'Esri World Imagery',
    attribution: 'Esri, Maxar, Earthstar Geographics, and the GIS User Community',
    template: 'https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}',
    maxZoom: 19,
    commercial: false,
  );

  /// Esri World Hillshade, derived from NASA SRTM and other elevation data:
  /// the terrain relief layer.
  static const TileProvider esriHillshade = TileProvider(
    id: 'esri_hillshade',
    name: 'Esri World Hillshade',
    attribution: 'Esri, NASA, NGA, USGS',
    template:
        'https://server.arcgisonline.com/ArcGIS/rest/services/Elevation/World_Hillshade/MapServer/tile/{z}/{y}/{x}',
    maxZoom: 16,
    commercial: false,
  );

  /// Selected with `--dart-define=SATELLITE_SOURCE=eox|esri|auto`.
  static const String sourceSetting = String.fromEnvironment('SATELLITE_SOURCE', defaultValue: 'auto');

  /// The providers to try, in order, for one imagery tile at zoom [z].
  static List<TileProvider> imageryFor(int z) {
    switch (sourceSetting) {
      case 'eox':
        return z <= sentinel2.maxZoom ? const <TileProvider>[sentinel2] : const <TileProvider>[];
      case 'esri':
        return z <= esriImagery.maxZoom ? const <TileProvider>[esriImagery] : const <TileProvider>[];
      default:
        return <TileProvider>[
          if (z <= esriImagery.maxZoom) esriImagery,
          if (z <= sentinel2.maxZoom) sentinel2,
        ];
    }
  }

  static List<TileProvider> hillshadeFor(int z) =>
      z <= esriHillshade.maxZoom ? const <TileProvider>[esriHillshade] : const <TileProvider>[];

  static const String fullAttribution = 'Imagery: Esri, Maxar, Earthstar Geographics, and the GIS '
      'User Community · Sentinel-2 cloudless by EOX IT Services GmbH '
      '(modified Copernicus Sentinel data 2020, CC BY 4.0) · Relief: Esri, NASA, NGA, USGS';
}

/// Web Mercator tile math.
class TileMath {
  TileMath._();

  static double lonToTileX(double lon, int z) => (lon + 180.0) / 360.0 * (1 << z);

  static double tileXToLon(double x, int z) => x / (1 << z) * 360.0 - 180.0;

  static double latToTileY(double lat, int z) {
    final double clamped = lat.clamp(-kMercatorMaxLat, kMercatorMaxLat);
    final double rad = clamped * math.pi / 180.0;
    final double merc = math.log(math.tan(math.pi / 4.0 + rad / 2.0));
    return (1.0 - merc / math.pi) / 2.0 * (1 << z);
  }

  static double tileYToLat(double y, int z) {
    final double n = math.pi - 2.0 * math.pi * y / (1 << z);
    return 180.0 / math.pi * math.atan(0.5 * (math.exp(n) - math.exp(-n)));
  }

  /// Zoom whose tiles have about one image pixel per screen pixel at [scale]
  /// (screen pixels per map pixel; the 2048-pixel world is 8 tiles at z3).
  static int zoomForScale(double scale, MapQuality quality) {
    if (scale <= 0) return 2;
    final double raw = math.log(8.0 * scale) / math.ln2;
    int z = raw.floor() + quality.zoomOffset;
    if (z < 2) z = 2;
    return z;
  }
}

/// The tiles that cover a geographic rectangle at zoom [z].
class TileRange {
  const TileRange(this.z, this.x0, this.x1, this.y0, this.y1);

  final int z;
  final int x0, x1, y0, y1;

  int get columns => x1 - x0 + 1;
  int get rows => y1 - y0 + 1;
  int get count => columns * rows;

  static TileRange forBounds({
    required int z,
    required double minLon,
    required double maxLon,
    required double minLat,
    required double maxLat,
    int margin = 0,
  }) {
    final int n = 1 << z;
    final double xa = TileMath.lonToTileX(minLon, z);
    final double xb = TileMath.lonToTileX(maxLon, z);
    final double ya = TileMath.latToTileY(maxLat, z);
    final double yb = TileMath.latToTileY(minLat, z);
    int x0 = xa.floor() - margin, x1 = xb.floor() + margin;
    int y0 = ya.floor() - margin, y1 = yb.floor() + margin;
    if (x0 < 0) x0 = 0;
    if (y0 < 0) y0 = 0;
    if (x1 > n - 1) x1 = n - 1;
    if (y1 > n - 1) y1 = n - 1;
    if (x1 < x0) x1 = x0;
    if (y1 < y0) y1 = y0;
    return TileRange(z, x0, x1, y0, y1);
  }
}

/// A decoded tile ready for the painter.
class MapTileDraw {
  const MapTileDraw(this.key, this.image);

  final TileKey key;
  final ui.Image image;
}

/// Loads, decodes, caches and evicts imagery and hillshade tiles.
///
/// Everything is asynchronous and failure is silent by design: a missing tile
/// returns null, leaves the bundled satellite picture showing underneath, and
/// is not retried for a minute so a dead connection does not flood the network.
class SatelliteTileManager extends ChangeNotifier {
  SatelliteTileManager._();

  static final SatelliteTileManager instance = SatelliteTileManager._();

  /// Widget tests run without network by default; a test that wants real
  /// tiles sets this to true.
  bool allowNetwork = Platform.environment['FLUTTER_TEST'] != 'true';

  /// Injected for tests: replaces the HTTP fetch.
  @visibleForTesting
  Future<Uint8List?> Function(String url)? fetchOverride;

  int _maxImages = 56;
  int _maxConcurrent = 5;
  int _retryAfter = 60; // seconds

  final LinkedHashMap<TileKey, ui.Image> _memory = LinkedHashMap<TileKey, ui.Image>();
  final Map<TileKey, Future<ui.Image?>> _inflight = <TileKey, Future<ui.Image?>>{};
  final Map<TileKey, DateTime> _failedAt = <TileKey, DateTime>{};
  final Queue<TileKey> _queue = Queue<TileKey>();
  final Set<TileKey> _queued = <TileKey>{};
  int _active = 0;
  HttpClient? _client;
  Directory? _cacheDir;

  /// Counters for the performance panel and tests.
  int memoryHits = 0;
  int diskHits = 0;
  int networkLoads = 0;
  int failures = 0;
  int evictions = 0;

  int get memoryCount => _memory.length;
  int get pendingCount => _queue.length + _active;

  /// Tells the painter that a new image arrived.
  int generation = 0;

  int get maxImages => _maxImages;

  void configureQuality(MapQuality quality) {
    switch (quality) {
      case MapQuality.low:
        _maxImages = 30; // 7.5 MB of decoded tiles at 256 x 256 RGBA
        _maxConcurrent = 3;
      case MapQuality.medium:
        _maxImages = 80; // 20 MB: holds a full z3 world (64 tiles) plus a ring
        _maxConcurrent = 5;
      case MapQuality.high:
        _maxImages = 128; // 32 MB
        _maxConcurrent = 6;
    }
    _trim();
  }

  ui.Image? cached(TileKey key) {
    final ui.Image? image = _memory.remove(key);
    if (image == null) return null;
    _memory[key] = image; // most recently used goes last
    memoryHits++;
    return image;
  }

  /// Asks for a tile if it is not held or already coming. Never throws.
  void request(TileKey key) {
    if (_memory.containsKey(key) || _inflight.containsKey(key) || _queued.contains(key)) return;
    if (!allowNetwork) return;
    final DateTime? failed = _failedAt[key];
    if (failed != null && DateTime.now().difference(failed).inSeconds < _retryAfter) return;
    _queue.add(key);
    _queued.add(key);
    _pump();
  }

  void _pump() {
    while (_active < _maxConcurrent && _queue.isNotEmpty) {
      final TileKey key = _queue.removeFirst();
      _queued.remove(key);
      if (_memory.containsKey(key) || _inflight.containsKey(key)) continue;
      _active++;
      _load(key).whenComplete(() {
        _active--;
        _pump();
      });
    }
  }

  Future<ui.Image?> _load(TileKey key) {
    final Future<ui.Image?>? existing = _inflight[key];
    if (existing != null) return existing;
    final Future<ui.Image?> job = _loadUncached(key);
    _inflight[key] = job;
    job.whenComplete(() => _inflight.remove(key));
    return job;
  }

  Future<ui.Image?> _loadUncached(TileKey key) async {
    // disk first: an offline phone still plays with the tiles it has seen
    try {
      final File file = _fileFor(key);
      if (file.existsSync()) {
        final Uint8List bytes = await file.readAsBytes();
        ui.Image? image = await decodeTile(bytes);
        if (image != null) {
          diskHits++;
          _put(key, image);
          return image;
        }
        // a corrupted cache entry is removed and fetched again
        try {
          file.deleteSync();
        } catch (_) {}
      }
    } catch (_) {}

    final List<TileProvider> providers =
        key.kind == TileKind.hillshade ? TileProviders.hillshadeFor(key.z) : TileProviders.imageryFor(key.z);
    for (final TileProvider provider in providers) {
      final String url = provider.url(key.z, key.x, key.y);
      for (int attempt = 0; attempt < 2; attempt++) {
        final Uint8List? bytes = await _fetch(url);
        if (bytes == null) continue;
        final ui.Image? image = await decodeTile(bytes);
        if (image == null) break;
        networkLoads++;
        _put(key, image);
        _writeCache(key, bytes);
        return image;
      }
    }
    failures++;
    _failedAt[key] = DateTime.now();
    return null;
  }

  Future<Uint8List?> _fetch(String url) async {
    final Future<Uint8List?> Function(String url)? override = fetchOverride;
    if (override != null) {
      try {
        return await override(url);
      } catch (_) {
        return null;
      }
    }
    // Runs in the root zone so socket timers and connect timeouts are real
    // wall-clock timers even when a widget test calls from a fake-async zone.
    return Zone.root.run(() => _fetchNow(url));
  }

  Future<Uint8List?> _fetchNow(String url) async {
    try {
      final HttpClient client = _client ??= (HttpClient()
        ..connectionTimeout = const Duration(seconds: 8)
        ..userAgent = 'IMPERIUM/1.0 (Flutter; strategy game)'
        ..autoUncompress = true);
      final HttpClientRequest request =
          await client.getUrl(Uri.parse(url)).timeout(const Duration(seconds: 10));
      final HttpClientResponse response =
          await request.close().timeout(const Duration(seconds: 15));
      if (response.statusCode != 200) {
        await response.drain<void>();
        return null;
      }
      final BytesBuilder builder = BytesBuilder(copy: false);
      await for (final List<int> chunk in response.timeout(const Duration(seconds: 15))) {
        builder.add(chunk);
        if (builder.length > 2 * 1024 * 1024) return null; // never trust a huge body
      }
      final Uint8List bytes = builder.takeBytes();
      return bytes.isEmpty ? null : bytes;
    } catch (_) {
      return null;
    }
  }

  static Future<ui.Image?> decodeTile(Uint8List bytes) async {
    try {
      final ui.Codec codec = await ui.instantiateImageCodec(bytes, targetWidth: 256, targetHeight: 256);
      final ui.FrameInfo frame = await codec.getNextFrame();
      codec.dispose();
      return frame.image;
    } catch (_) {
      return null;
    }
  }

  void _put(TileKey key, ui.Image image) {
    _failedAt.remove(key);
    final ui.Image? old = _memory.remove(key);
    if (old != null && !identical(old, image)) old.dispose();
    _memory[key] = image;
    _trim();
    generation++;
    notifyListeners();
  }

  void _trim() {
    while (_memory.length > _maxImages) {
      final TileKey oldest = _memory.keys.first;
      final ui.Image? image = _memory.remove(oldest);
      image?.dispose();
      evictions++;
    }
  }

  /// Used by tests to fill the cache without a network.
  @visibleForTesting
  void putForTest(TileKey key, ui.Image image) => _put(key, image);

  @visibleForTesting
  void setLimitsForTest({int? maxImages, int? maxConcurrent, int? retryAfter}) {
    if (maxImages != null) _maxImages = maxImages;
    if (maxConcurrent != null) _maxConcurrent = maxConcurrent;
    if (retryAfter != null) _retryAfter = retryAfter;
  }

  @visibleForTesting
  void clearMemoryForTest() {
    for (final ui.Image image in _memory.values) {
      image.dispose();
    }
    _memory.clear();
    _inflight.clear();
    _failedAt.clear();
    _queue.clear();
    _queued.clear();
  }

  File _fileFor(TileKey key) {
    final Directory dir = _cacheDir ??= Directory('${Directory.systemTemp.path}/imperium_sat_cache');
    return File('${dir.path}/${key.kind.name}/${key.z}/${key.x}/${key.y}.img');
  }

  void _writeCache(TileKey key, Uint8List bytes) {
    try {
      final File file = _fileFor(key);
      file.parent.createSync(recursive: true);
      file.writeAsBytesSync(bytes, flush: false);
    } catch (_) {
      // storage full or read-only: the memory cache still works
    }
  }

  /// Removes cached tiles from disk. Returns how many files were removed.
  int clearDiskCache() {
    try {
      final Directory dir = _cacheDir ??= Directory('${Directory.systemTemp.path}/imperium_sat_cache');
      if (!dir.existsSync()) return 0;
      int removed = 0;
      for (final FileSystemEntity entity in dir.listSync(recursive: true)) {
        if (entity is File) {
          try {
            entity.deleteSync();
            removed++;
          } catch (_) {}
        }
      }
      return removed;
    } catch (_) {
      return 0;
    }
  }

  int get diskCacheBytes {
    try {
      final Directory dir = _cacheDir ??= Directory('${Directory.systemTemp.path}/imperium_sat_cache');
      if (!dir.existsSync()) return 0;
      int bytes = 0;
      for (final FileSystemEntity entity in dir.listSync(recursive: true)) {
        if (entity is File) bytes += entity.lengthSync();
      }
      return bytes;
    } catch (_) {
      return 0;
    }
  }

  /// Collects the tiles of [range] that are already decoded, requests the
  /// others nearest the view centre first, and returns the draw list.
  List<MapTileDraw> drawListFor(
    TileRange range, {
    required TileKind kind,
    required int centreX,
    required int centreY,
    bool requestMissing = true,
  }) {
    final List<MapTileDraw> draws = <MapTileDraw>[];
    final List<List<int>> missing = <List<int>>[];
    for (int y = range.y0; y <= range.y1; y++) {
      for (int x = range.x0; x <= range.x1; x++) {
        final TileKey key = TileKey(kind, range.z, x, y);
        final ui.Image? image = cached(key);
        if (image != null) {
          draws.add(MapTileDraw(key, image));
        } else {
          missing.add(<int>[x, y]);
        }
      }
    }
    if (requestMissing && allowNetwork) {
      // centre first: the middle of the screen becomes sharp before the edges
      missing.sort((List<int> a, List<int> b) {
        final int da = (a[0] - centreX).abs() + (a[1] - centreY).abs();
        final int db = (b[0] - centreX).abs() + (b[1] - centreY).abs();
        return da.compareTo(db);
      });
      for (final List<int> cell in missing) {
        request(TileKey(kind, range.z, cell[0], cell[1]));
      }
    }
    return draws;
  }
}

/// Tiles of one kind that cover the visible map rectangle, in world map
/// coordinates (2048 x 1024, linear longitude and latitude).
List<MapTileDraw> visibleTiles({
  required SatelliteTileManager manager,
  required TileKind kind,
  required int zoom,
  required double minLon,
  required double maxLon,
  required double minLat,
  required double maxLat,
  int margin = 1,
  bool requestMissing = true,
}) {
  if (zoom > 19) return const <MapTileDraw>[];
  final TileRange range = TileRange.forBounds(
    z: zoom,
    minLon: minLon.clamp(-180.0, 180.0),
    maxLon: maxLon.clamp(-180.0, 180.0),
    minLat: minLat.clamp(-kMercatorMaxLat, kMercatorMaxLat),
    maxLat: maxLat.clamp(-kMercatorMaxLat, kMercatorMaxLat),
    margin: margin,
  );
  if (kind == TileKind.imagery) {
    // the imagery providers differ in top zoom: the caller clamps, but keep
    // the check here so a quality setting can never ask for a 404 zoom
    final int top = TileProviders.imageryFor(zoom).fold<int>(0, (int m, TileProvider p) => p.maxZoom > m ? p.maxZoom : m);
    if (top == 0) return const <MapTileDraw>[];
  } else {
    if (TileProviders.hillshadeFor(zoom).isEmpty) return const <MapTileDraw>[];
  }
  return manager.drawListFor(
    range,
    kind: kind,
    centreX: (range.x0 + range.x1) ~/ 2,
    centreY: (range.y0 + range.y1) ~/ 2,
    requestMissing: requestMissing,
  );
}
