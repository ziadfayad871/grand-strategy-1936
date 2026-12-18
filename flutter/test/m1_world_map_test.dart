// M1 from the C# suite: the world map loads from the compact binary file, and a
// province can be selected. These are the tests the milestone is defined by.
// Ported case for case from M1_WorldMapTests.cs, against the Flutter asset copy of
// the same map file and its manifest.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/assets/game_assets.dart';
import 'package:imperium/src/map/province_definition.dart';
import 'package:imperium/src/map/province_map.dart';
import 'package:imperium/src/sim/commands.dart';
import 'package:imperium/src/sim/sim_events.dart';
import 'package:imperium/src/sim/sim_model.dart';
import 'package:imperium/src/sim/simulation.dart';
import 'package:imperium/src/sim/simulation_config.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ProvinceMap map;

  setUpAll(() async {
    map = await GameAssets.loadMap('1936');
  });

  test('MapFile_Exists_AndIsTheCommittedOne', () {
    final File file = File('assets/maps/world-1936.gsmap');
    expect(file.existsSync(), isTrue, reason: 'map file missing: run tools/GrandStrategy.MapPipeline');
    final Uint8List bytes = file.readAsBytesSync();
    final String sha = sha256.convert(bytes).toString();
    final String manifest = File('assets/maps/world-1936.manifest.json').readAsStringSync();
    expect(manifest, contains(sha));
    expect(bytes.length, greaterThan(1000000),
        reason: 'a world map of five thousand provinces should be over a megabyte');
  });

  test('EveryProvinceCarriesTheArabicNameFromTheSource', () {
    int withArabic = 0, differs = 0;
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
    expect(differs, greaterThan(1000),
        reason: 'expected real Arabic names from Natural Earth name_ar, got $differs');
  });

  test('Map_Loads_RoughlyFiveThousandRealProvinces', () {
    expect(map.provinceCount, inInclusiveRange(4000, 6000));
    expect(map.nationCount, inInclusiveRange(60, 255));
    expect(map.era, '1936');
    expect(map.approximatePointCount(), greaterThan(200000),
        reason: 'province outlines are missing detail');
  });

  test('Map_PassesStructuralValidation', () {
    final List<String> problems = map.validate();
    expect(problems, isEmpty);
  });

  test('Map_HasRealProvinceNames_AndEveryNationHasACapital', () {
    expect(
        map.provinces.any((ProvinceDefinition p) => p.name == 'Al Qahirah' || p.name == 'Cairo'),
        isTrue);
    expect(
        map.provinces.any((ProvinceDefinition p) =>
            p.name == 'Ile-de-France' || p.name == 'Île-de-France' || p.name == 'Paris'),
        isTrue);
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
      for (final int n in neighbours) {
        expect(map.areAdjacent(n, i), isTrue,
            reason: 'adjacency must be symmetric: $i <-> $n');
      }
    }
    expect(isolated, lessThan(map.provinceCount ~/ 10),
        reason: 'too many provinces with no neighbour: $isolated');
  });

  test('Tap_OnCairo_SelectsAnEgyptianProvince', () {
    final int province = map.findProvinceAt(31.235, 30.045);
    expect(province >= 0, isTrue, reason: 'a tap on Cairo must land on a province');
    expect(map.nations[map.provinces[province].nationId].tag, 'EGY');
  });

  test('Tap_OnParis_SelectsAFrenchProvince_AndTap_OnTheAtlantic_SelectsNothing', () {
    final int paris = map.findProvinceAt(2.352, 48.857);
    expect(paris >= 0, isTrue);
    expect(map.nations[map.provinces[paris].nationId].tag, 'FRA');

    final int atlantic = map.findProvinceAt(-30.0, 30.0);
    expect(atlantic, -1);
  });

  test('Tap_NearACoast_FallsBackToTheNearestProvince_WhenAToleranceIsGiven', () {
    // just off the Nile delta, in the sea
    final int exact = map.findProvinceAt(31.6, 31.0);
    final int tolerant = map.findProvinceAt(31.6, 31.0, 1.0);
    expect(exact == -1 || tolerant >= 0, isTrue);
    expect(tolerant >= 0, isTrue, reason: 'with a tolerance a near miss should still select a province');
  });

  test('SelectingAProvince_IsACommand_AndEmitsAVisibleEvent', () {
    final Simulation simulation =
        Simulation.createNew(map, 1936, SimulationConfig(), 1);
    final int province = map.findProvinceAt(31.235, 30.045);
    final int player = simulation.world.playerNation;

    final CommandResult result =
        simulation.apply(SimCommand.select(player, province, simulation.world.tick));

    expect(result.outcome, CommandOutcome.accepted);
    expect(simulation.world.selectedProvince, province);
    final List<SimEvent> events = simulation.world.events.ofType(EventType.provinceSelected);
    expect(events.length, 1);
    expect(events[0].provinceId, province);
    expect(events[0].visibility.isVisibleTo(player), isTrue);
    expect(events[0].visibility.isVisibleTo(player == 1 ? 2 : 1), isFalse,
        reason: 'a selection is private to the player');
  });

  test('SelectingAProvince_OutOfRange_IsRejected', () {
    final Simulation simulation = Simulation.createNew(map, 1936, SimulationConfig(), 1);
    final CommandResult result =
        simulation.apply(SimCommand.select(simulation.world.playerNation, 999999, 0));
    expect(result.outcome, isNot(CommandOutcome.accepted));
    expect(result.outcome, CommandOutcome.rejectedInvalidTarget);
    expect(simulation.world.selectedProvince, -1);
  });

  test('TheSameSeedBuildsTheSameWorld', () {
    final SimulationConfig config = SimulationConfig();
    final Simulation first = Simulation.createNew(map, 424242, config, 1);
    final Simulation second = Simulation.createNew(map, 424242, config, 1);
    expect(first.save(), second.save());
  });

  test('AWorldSurvivesSaveAndLoad_ByteForByte', () {
    final Simulation simulation = Simulation.createNew(map, 7, SimulationConfig(), 1);
    final Uint8List save = simulation.save();
    final Simulation loaded = Simulation.load(save, map, SimulationConfig());
    expect(loaded.save(), save);
    expect(loaded.world.tick, simulation.world.tick);
    expect(loaded.world.armies.length, simulation.world.armies.length);
    expect(loaded.world.nations.length, simulation.world.nations.length);
  });

  test('NationsStartWithOneArmyAtTheirCapital', () {
    final Simulation simulation = Simulation.createNew(map, 11, SimulationConfig(), 1);
    for (int i = 1; i < simulation.world.nations.length; i++) {
      final NationState nation = simulation.world.nations[i];
      final List<Army> armies = simulation.world.armiesOf(nation.id);
      expect(armies, isNotEmpty, reason: 'nation ${nation.id} has no army');
      expect(armies[0].provinceId, nation.capitalProvince);
      expect(armies[0].strength, greaterThan(0));
    }
  });
}
