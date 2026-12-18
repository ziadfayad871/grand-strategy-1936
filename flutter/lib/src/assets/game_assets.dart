import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;

import '../map/map_format.dart';
import '../map/province_map.dart';

/// One asset root for the whole app. Every asset resolves from here, and a
/// missing asset fails loudly with its name instead of showing a blank page.
class GameAssets {
  static const String mapRoot = 'assets/maps/';

  static String mapAssetPath(String era) => '${mapRoot}world-$era.gsmap';

  static Future<Uint8List> loadBytes(String assetPath) async {
    try {
      final ByteData data = await rootBundle.load(assetPath);
      return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    } catch (error) {
      throw StateError('missing or unreadable asset: $assetPath ($error)');
    }
  }

  static Future<ProvinceMap> loadMap(String era) async {
    final Uint8List bytes = await loadBytes(mapAssetPath(era));
    return MapFormat.read(bytes);
  }
}
