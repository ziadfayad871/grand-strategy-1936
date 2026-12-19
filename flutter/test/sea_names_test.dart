import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// A sea province is called after the real water it lies in, and no two of them
/// share a label, so the card can name the water the player opened.
void main() {
  test('every sea province has its own name, in both languages', () {
    final Map<String, dynamic> doc =
        jsonDecode(File('assets/maps/sea-zones.json').readAsStringSync())
            as Map<String, dynamic>;
    final List<dynamic> zones = doc['zones'] as List<dynamic>;
    expect(zones.length, greaterThan(400));
    final Set<String> latin = <String>{};
    final Set<String> arabic = <String>{};
    for (final dynamic zone in zones) {
      final Map<String, dynamic> row = zone as Map<String, dynamic>;
      final String name = '${row['name']}'.trim();
      final String nameArabic = '${row['nameArabic']}'.trim();
      expect(name, isNotEmpty);
      expect(nameArabic, isNotEmpty);
      expect(latin.add(name), isTrue, reason: 'two zones named $name');
      expect(arabic.add(nameArabic), isTrue, reason: 'two zones named $nameArabic');
    }
  });
}
