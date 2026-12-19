import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/map/satellite_terrain.dart';

/// Decodes the bundled satellite ground once before any test runs, so every
/// widget test and golden sees the same map the phone shows.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  await SatelliteTerrain.ensureLoaded();
  await testMain();
}
