import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/map/map_format.dart';
import 'package:imperium/src/map/province_definition.dart';
import 'package:imperium/src/map/province_map.dart';

/// Port of src/GrandStrategy.Sim.Tests/M1_WorldMapTests.cs (map-only tests).
/// The simulation-level tests are added with the simulation port.
///
/// Tests read the committed repo data (../../data/provinces) and check it
/// against the app's single canonical asset copy (assets/maps).
void main() {
  late ProvinceMap map;
  late List<int> bytes;

  final File mapFile = File('../data/provinces/world-1936.gsmap');
  final File manifestFile = File('../data/provinces/world-1936.manifest.json');

  setUpAll(() {
    bytes = mapFile.readAsBytesSync();
    map = MapFormat.read(Uint8List.fromList(bytes));
  });

  test('MapFile_Exists_AndIsTheCommittedOne', () {
    expect(mapFile.existsSync(), isTrue, reason: 'map file missing: run tools/GrandStrategy.MapPipeline');
    final String sha = sha256.convert(bytes).toString().toLowerCase();
    expect(manifestFile.readAsStringSync(), contains(sha));
    expect(bytes.length, greaterThan(1000000));
  });

  test('AssetCopy_IsTheCommittedMap_AndMatchesItsManifest', () {
    final File asset = File('assets/maps/world-1936.gsmap');
    expect(asset.existsSync(), isTrue, reason: 'the app asset copy of the map is missing');
    expect(sha256.convert(asset.readAsBytesSync()).toString().toLowerCase(), sha256.convert(bytes).toString().toLowerCase());
    final Map<String, dynamic> manifest =
        jsonDecode(File('assets/maps/world-1936.manifest.json').readAsStringSync()) as Map<String, dynamic>;
    expect(manifest['provinceCount'], map.provinceCount);
    expect(manifest['sha256'], sha256.convert(bytes).toString().toLowerCase());
  });

  test('EveryProvinceCarriesTheArabicNameFromTheSource', () {
    int withArabic = 0;
    int differs = 0;
    for (int i = 0; i < map.provinces.length; i++) {
      final String arabic = map.provinces[i].nameArabic;
      if (arabic.isEmpty) continue;
      withArabic++;
      if (arabic != map.provinces[i].name) differs++;
      if (differs == 1) {
        expect(arabic.runes.any((int c) => c >= 0x0600 && c <= 0x06FF), isTrue);
      }
    }
    expect(withArabic, map.provinces.length);
    expect(differs, greaterThan(1000), reason: 'expected real Arabic names from Natural Earth name_ar');
  });

  test('Map_Loads_RoughlyFiveThousandRealProvinces', () {
    expect(map.provinceCount, inInclusiveRange(4000, 6000));
    expect(map.nationCount, inInclusiveRange(60, 255));
    expect(map.era, '1936');
    expect(map.approximatePointCount(), greaterThan(200000), reason: 'province outlines are missing detail');
  });

  test('Map_PassesStructuralValidation', () {
    expect(map.validate(), isEmpty);
  });

  test('Map_HasRealProvinceNames_AndEveryNationHasACapital', () {
    expect(map.provinces.any((ProvinceDefinition p) => p.name == 'Al Qahirah' || p.name == 'Cairo'), isTrue);
    expect(
      map.provinces.any((ProvinceDefinition p) =>
          p.name == 'Ile-de-France' || p.name == 'Île-de-France' || p.name == 'Paris'),
      isTrue,
    );
    final List<int> owned = map.countProvincesPerNation();
    for (int i = 1; i < map.nationCount; i++) {
      expect(owned[i], greaterThan(0), reason: 'nation ${map.nations[i].tag} owns nothing');
      expect(map.nations[i].capitalProvince, inInclusiveRange(0, map.provinceCount - 1));
    }
  });

  test('Map_HasSymmetricalAdjacency_AndMostProvincesHaveNeighbours', () {
    int isolated = 0;
    for (int i = 0; i < map.provinceCount; i++) {
      final List<int> neighbours = map.neighbors(i);
      if (neighbours.isEmpty) isolated++;
      for (int k = 0; k < neighbours.length; k++) {
        expect(map.areAdjacent(neighbours[k], i), isTrue, reason: 'adjacency must be symmetric: $i <-> ${neighbours[k]}');
      }
    }
    expect(isolated, lessThan(map.provinceCount ~/ 10), reason: 'too many provinces with no neighbour: $isolated');
  });

  test('Tap_OnCairo_SelectsAnEgyptianProvince', () {
    final int province = map.findProvinceAt(31.235, 30.045);
    expect(province, greaterThanOrEqualTo(0), reason: 'a tap on Cairo must land on a province');
    expect(map.nations[map.provinces[province].nationId].tag, 'EGY');
  });

  test('Tap_OnParis_SelectsAFrenchProvince_AndTap_OnTheAtlantic_SelectsNothing', () {
    final int paris = map.findProvinceAt(2.352, 48.857);
    expect(paris, greaterThanOrEqualTo(0));
    expect(map.nations[map.provinces[paris].nationId].tag, 'FRA');

    final int atlantic = map.findProvinceAt(-30.0, 30.0);
    expect(atlantic, -1);
  });

  test('Tap_NearACoast_FallsBackToTheNearestProvince_WhenAToleranceIsGiven', () {
    final int exact = map.findProvinceAt(31.6, 31.0); // just off the Nile delta, in the sea
    final int tolerant = map.findProvinceAt(31.6, 31.0, 1.0);
    expect(exact == -1 || tolerant >= 0, isTrue);
    expect(tolerant, greaterThanOrEqualTo(0), reason: 'with a tolerance a near miss should still select a province');
  });

  test('WritingTheModernMap_RoundTripsWithinOneQuantum', () {
    // The 1936 map is format version 2 (no demography fields); writing it
    // upgrades it to version 3, which is what the C# MapFormat.Write does.
    // The 2026 map is version 3 and goes back out in the same format.
    final List<int> modernBytes = File('../data/provinces/world-2026.gsmap').readAsBytesSync();
    final ProvinceMap modern = MapFormat.read(Uint8List.fromList(modernBytes));
    expect(modern.version, 3);
    final ProvinceMap again = MapFormat.read(MapFormat.write(modern));
    expect(again.era, modern.era);
    expect(again.provinceCount, modern.provinceCount);
    expect(again.nationCount, modern.nationCount);
    for (int i = 0; i < modern.provinces.length; i++) {
      final ProvinceDefinition a = modern.provinces[i];
      final ProvinceDefinition b = again.provinces[i];
      expect(b.name, a.name);
      expect(b.nameArabic, a.nameArabic);
      expect(b.nationId, a.nationId);
      expect(b.population, a.population);
      expect(b.points.length, a.points.length);
      expect(b.ringLength, a.ringLength);
      expect(b.minLon, closeTo(a.minLon, 2e-5));
      expect(b.maxLat, closeTo(a.maxLat, 2e-5));
      expect(a.containsPoint(a.centerLon, a.centerLat), b.containsPoint(a.centerLon, a.centerLat));
      expect(again.neighbors(i), modern.neighbors(i));
    }
  });
}
