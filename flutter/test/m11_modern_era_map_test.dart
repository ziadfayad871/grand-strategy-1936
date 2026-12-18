import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/core/game_time.dart';
import 'package:imperium/src/map/map_format.dart';
import 'package:imperium/src/map/province_definition.dart';
import 'package:imperium/src/map/province_map.dart';
import 'package:imperium/src/sim/simulation.dart';
import 'package:imperium/src/sim/simulation_config.dart';

/// Port of the tests in M11_ModernEraTests.cs and M12_ProvinceNameTests.cs.
void main() {
  late ProvinceMap modern;
  late ProvinceMap old;

  setUpAll(() {
    modern = MapFormat.read(File('../data/provinces/world-2026.gsmap').readAsBytesSync());
    old = MapFormat.read(File('../data/provinces/world-1936.gsmap').readAsBytesSync());
  });

  test('ModernMap_IsTheCommittedOne_AndCarriesItsOwnEra', () {
    final File file = File('../data/provinces/world-2026.gsmap');
    final List<int> bytes = file.readAsBytesSync();
    final String sha = sha256.convert(bytes).toString().toLowerCase();
    expect(File('../data/provinces/world-2026.manifest.json').readAsStringSync(), contains(sha));
    final Map<String, dynamic> manifest =
        jsonDecode(File('../data/provinces/world-2026.manifest.json').readAsStringSync()) as Map<String, dynamic>;
    expect(manifest['provinceCount'], modern.provinceCount);
    expect(modern.era, '2026');
    expect(modern.provinceCount, inInclusiveRange(4000, 6000));
    expect(modern.nationCount, inInclusiveRange(150, 255));
    expect(modern.approximatePointCount(), greaterThan(200000));
  });

  test('ModernMap_UsesTodaysBorders_NotThe1936Ones', () {
    expect(old.provinceCount, isNot(modern.provinceCount));
    expect(modern.nationCount, greaterThan(old.nationCount), reason: "today's world has more sovereign states than 1936");
    final List<int> counts = modern.countProvincesPerNation();
    final NationDefinition? poland = _findNation(modern, 'POL');
    final NationDefinition? germany = _findNation(modern, 'DEU');
    expect(poland, isNotNull);
    expect(germany, isNotNull);
    expect(counts[poland!.id], greaterThan(0));
    expect(counts[germany!.id], greaterThan(0));
  });

  test('EveryModernNationHasAnArabicName_AndARealFlag', () {
    final List<int> counts = modern.countProvincesPerNation();
    for (int i = 0; i < modern.nations.length; i++) {
      final NationDefinition nation = modern.nations[i];
      if (counts[nation.id] == 0) continue;
      expect(nation.nameArabic, isNotEmpty, reason: 'no Arabic name for ${nation.tag}');
      expect(nation.nameArabic.runes.any((int c) => c >= 0x0600 && c <= 0x06FF), isTrue);
      final File flag = File('../data/flags/png-by-tag/${nation.tag.toUpperCase()}.png');
      expect(flag.existsSync(), isTrue, reason: 'missing flag for ${nation.tag}');
    }
    final NationDefinition egypt = _findNation(modern, 'EGY')!;
    expect(egypt.nameArabic, 'مصر');
  });

  test('ModernCampaign_StartsInTheCurrentYear_AndThe1936MapStillStartsIn1936', () {
    addTearDown(() => GameTime.useEra('1936'));
    final Simulation current = Simulation.createNew(modern, 2026, SimulationConfig(), 1);
    expect(GameTime.startYear, 2026);
    expect(GameTime.dateAt(0).year, 2026);
    expect(GameTime.dateAt(current.world.tick).year, 2026);

    final Simulation past = Simulation.createNew(old, 1936, SimulationConfig(), 1);
    expect(GameTime.startYear, 1936);
    expect(GameTime.dateAt(past.world.tick).year, 1936);
  });

  test('ModernCampaign_SavesDeterministically', () {
    addTearDown(() => GameTime.useEra('1936'));
    final Simulation first = Simulation.createNew(modern, 2026, SimulationConfig(), 1);
    final Simulation second = Simulation.createNew(modern, 2026, SimulationConfig(), 1);
    final bytes = first.save();
    expect(second.save(), orderedEquals(bytes));
    final Simulation loaded = Simulation.load(bytes, modern, SimulationConfig());
    expect(loaded.save(), orderedEquals(bytes));
    expect(GameTime.dateAt(loaded.world.tick).year, 2026);
  });

  test('GameTime_UseEra_SetsTheStartYear_AndBadStringsKeepTheDefault', () {
    try {
      GameTime.useEra('2026');
      expect(GameTime.startYear, 2026);
      expect(GameTime.dateAt(0).year, 2026);
      GameTime.useEra('1936');
      expect(GameTime.startYear, 1936);
      GameTime.useEra('nonsense');
      expect(GameTime.startYear, 1936);
      expect(GameTime.dateAt(GameTime.ticksPerDay * 31).month, 2);
      expect(GameTime.dateAt(GameTime.ticksPerDay * 31).day, 2);
    } finally {
      GameTime.useEra('1936');
    }
  });

  test('NoProvinceIsNamedAfterAnotherCountry', () {
    final Map<String, String> tagByArabicName = <String, String>{};
    for (final NationDefinition nation in modern.nations) {
      if (nation.nameArabic.isEmpty) continue;
      tagByArabicName.putIfAbsent(nation.nameArabic, () => nation.tag);
    }
    final List<String> offenders = <String>[];
    for (final ProvinceDefinition province in modern.provinces) {
      if (province.nameArabic.isEmpty) continue;
      final String? tag = tagByArabicName[province.nameArabic];
      if (tag == null) continue;
      final NationDefinition owner = modern.nations[province.nationId];
      if (owner.tag.toLowerCase() == tag.toLowerCase()) continue;
      offenders.add('${province.nameArabic} in ${owner.tag} (${province.adm1Code})');
      if (offenders.length >= 5) break;
    }
    expect(offenders, isEmpty);
  });

  test('KnownProvincesCarryTheNameOfTheGroundTheySitOn', () {
    final NationDefinition egypt = _findNation(modern, 'EGY')!;
    bool foundSinai = false;
    int egyptian = 0;
    for (final ProvinceDefinition province in modern.provinces) {
      if (province.nationId != egypt.id) continue;
      egyptian++;
      if (province.nameArabic.contains('سيناء')) foundSinai = true;
    }
    expect(egyptian, greaterThan(10), reason: 'Egypt should hold more than ten provinces, got $egyptian');
    expect(foundSinai, isTrue, reason: "expected a Sinai province among Egypt's provinces");

    final NationDefinition slovenia = _findNation(modern, 'SVN')!;
    for (final ProvinceDefinition province in modern.provinces) {
      if (province.nationId != slovenia.id) continue;
      expect(province.adm1Code.startsWith('SVN-'), isTrue);
      break;
    }
  });
}

NationDefinition? _findNation(ProvinceMap map, String tag) {
  for (final NationDefinition n in map.nations) {
    if (n.tag.toLowerCase() == tag.toLowerCase()) return n;
  }
  return null;
}
