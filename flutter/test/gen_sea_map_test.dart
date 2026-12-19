import 'package:flutter_test/flutter_test.dart';

import '../tool/sea_map.dart' as generator;

/// Regenerates data/provinces/sea-zones.json from the play map. It runs in the
/// test runner because the generator reads the sea names through the same
/// library the app draws with, which needs the Flutter binding.
void main() {
  test('regenerate the sea provinces', () {
    generator.main(<String>[
      'assets/maps/world-2026.gsmap',
      '../data/provinces/sea-zones.json',
      '0.5',
      '190',
      '40',
    ]);
  });
}
