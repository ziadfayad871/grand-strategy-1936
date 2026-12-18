// M37 from the C# suite: the wider technology tree. Every technology carries Arabic
// words for the Arabic screen, the civilian chain buys research points, and the
// council is the one reward that lands in more than one field. Ported case for case
// from M37_ResearchTreeTests.cs.
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/assets/game_assets.dart';
import 'package:imperium/src/map/province_map.dart';
import 'package:imperium/src/sim/science/research.dart';
import 'package:imperium/src/sim/sim_model.dart';
import 'package:imperium/src/sim/simulation.dart';
import 'package:imperium/src/sim/simulation_config.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ProvinceMap map;

  setUpAll(() async {
    map = await GameAssets.loadMap('1936');
  });

  Simulation newSimulation(int seed) => Simulation.createNew(map, seed, SimulationConfig(), 1);

  test('EveryTechnologyIsNamedAndExplainedInArabic', () {
    for (final TechDefinition tech in Techs.all) {
      expect(tech.nameArabic.trim(), isNotEmpty);
      expect(tech.effectArabic.trim(), isNotEmpty);
      expect(tech.categoryArabic.trim(), isNotEmpty);
      expect(RegExp('[A-Za-z]').hasMatch(tech.nameArabic), isFalse,
          reason: '${tech.name} has a Latin name in Arabic: ${tech.nameArabic}');
      expect(RegExp('[A-Za-z]').hasMatch(tech.categoryArabic), isFalse,
          reason: '${tech.name} has a Latin category in Arabic: ${tech.categoryArabic}');
    }
  });

  test('TheTreeCoversCivilianEconomicAndMilitaryFields', () {
    expect(Techs.all.any((TechDefinition t) => t.category == 'Civilian'), isTrue);
    expect(Techs.all.any((TechDefinition t) => t.category == 'Industry'), isTrue);
    expect(Techs.all.any((TechDefinition t) => t.category == 'Army'), isTrue);
    expect(Techs.all.any((TechDefinition t) => t.category == 'Air'), isTrue);
    expect(Techs.all.any((TechDefinition t) => t.category == 'Navy'), isTrue);
    expect(Techs.all.length, greaterThanOrEqualTo(12));
  });

  test('SchoolsThenUniversitiesBuyResearchPointsAMonth', () {
    final Simulation simulation = newSimulation(61);
    final WorldState world = simulation.world;
    final NationState player = world.nations[world.playerNation];
    final int basePoints = ResearchSystem.pointsPerMonth(world, player.id);

    player.techs.add(Techs.publicSchools);
    expect(ResearchSystem.pointsPerMonth(world, player.id), basePoints + 1);

    player.techs.add(Techs.universities);
    expect(ResearchSystem.pointsPerMonth(world, player.id), basePoints + 3);
  });

  test('TheResearchCouncilPaysOutInThreeFieldsAtOnce', () {
    final Simulation simulation = newSimulation(62);
    final WorldState world = simulation.world;
    final NationState player = world.nations[world.playerNation];
    player.techs.add(Techs.universities);

    final int pointsBefore = ResearchSystem.pointsPerMonth(world, player.id);
    final double incomeBefore = ResearchSystem.incomeMultiplier(world, player.id);
    final double armyBefore = ResearchSystem.armyMultiplier(world, player.id);

    player.techs.add(Techs.researchCouncil);

    expect(ResearchSystem.pointsPerMonth(world, player.id), pointsBefore + 2);
    expect(ResearchSystem.incomeMultiplier(world, player.id), closeTo(incomeBefore + 0.05, 0.001));
    expect(ResearchSystem.armyMultiplier(world, player.id), closeTo(armyBefore + 0.04, 0.001));
  });

  test('NavalDoctrineIsWorthSomethingInTheFight', () {
    final Simulation simulation = newSimulation(63);
    final WorldState world = simulation.world;
    final NationState player = world.nations[world.playerNation];
    expect(ResearchSystem.navyMultiplier(world, player.id), closeTo(1.0, 0.001));
    player.techs.add(Techs.navalDoctrine);
    expect(ResearchSystem.navyMultiplier(world, player.id), closeTo(1.06, 0.001));
  });

  test('AProjectCannotStartBeforeTheTechnologyItNeeds', () {
    final Simulation simulation = newSimulation(64);
    final NationState player = simulation.world.nations[simulation.world.playerNation];
    final TechDefinition council = Techs.get(Techs.researchCouncil)!;
    expect(ResearchSystem.canStart(player, council), isFalse);
    player.techs.add(Techs.publicSchools);
    player.techs.add(Techs.universities);
    expect(ResearchSystem.canStart(player, council), isTrue);
  });
}
