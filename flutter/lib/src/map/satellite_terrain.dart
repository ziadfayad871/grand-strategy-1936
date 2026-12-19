import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart' show rootBundle;

/// The world's ground as a satellite picture, in an equirectangular
/// projection: longitude -180..180 across the width, latitude 90..-90 down
/// the height. The map projects degrees straight onto its 2048 x 1024 world,
/// so the painter cuts the same rectangle out of this picture as the bounds
/// of the map file and the coastlines, deserts and mountain ranges line up
/// with the provinces underneath.
///
/// The picture is public-domain NASA Blue Marble land and oceans, blended with
/// Natural Earth II shaded relief and ocean bathymetry so the water has a
/// floor and the mountains have a shadow. It is loaded once for the whole app
/// and shared by every map screen; if it is missing the map still draws the
/// flat political colours, so nothing breaks when the asset cannot be read.
class SatelliteTerrain {
  SatelliteTerrain._();

  static const String asset = 'assets/maps/terrain-satellite.jpg';

  static ui.Image? _image;
  static Future<ui.Image?>? _pending;

  /// The decoded picture, or null while it is still loading or when the asset
  /// is not available.
  static ui.Image? get image => _image;

  static bool get isReady => _image != null;

  /// Loads the picture once. Every caller shares the same future and a failure
  /// is remembered as "no picture" rather than thrown into the map.
  static Future<ui.Image?> ensureLoaded() {
    if (_image != null) return Future<ui.Image?>.value(_image);
    final Future<ui.Image?>? pending = _pending;
    if (pending != null) return pending;
    final Future<ui.Image?> loading = _load();
    _pending = loading;
    return loading;
  }

  static Future<ui.Image?> _load() async {
    try {
      final ByteData data = await rootBundle.load(asset);
      final Uint8List bytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
      final ui.Codec codec = await ui.instantiateImageCodec(bytes);
      final ui.FrameInfo frame = await codec.getNextFrame();
      codec.dispose();
      _image = frame.image;
      return _image;
    } catch (_) {
      _pending = null;
      return null;
    }
  }
}
