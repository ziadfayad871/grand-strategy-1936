import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/assets/game_assets.dart';
import 'package:imperium/src/map/province_map.dart';
import 'package:imperium/src/sim/commands.dart';
import 'package:imperium/src/sim/military/supply_system.dart';
import 'package:imperium/src/sim/science/research.dart';
import 'package:imperium/src/sim/sim_model.dart';
import 'package:imperium/src/sim/simulation.dart';
import 'package:imperium/src/sim/simulation_config.dart';
import 'package:imperium/src/sim/world_factory.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ProvinceMap map;
  late Simulation sim;

  setUpAll(() async {
    map = await GameAssets.loadMap('1936');
    sim = Simulation(map, WorldFactory.create(map, 1936, SimulationConfig(), 1), SimulationConfig());
  });

  test('Supply recalculation gives each capital full supply and connects its nation', () {
    SupplySystem.recalculate(sim);
    final WorldState world = sim.world;
    int connected = 0;
    for (int n = 1; n < world.nations.length; n++) {
      final NationState nation = world.nations[n];
      if (nation.isDefeated || nation.capitalProvince < 0) continue;
      final ProvinceState capital = world.provinces[nation.capitalProvince];
      if (capital.controller != n) continue;
      expect(capital.supplyLevel, 100);
      if (!SupplySystem.isCutOff(world, nation.capitalProvince)) connected++;
    }
    expect(connected, greaterThan(20));
    for (final Army army in world.armies) {
      expect(army.supply, world.provinces[army.provinceId].supplyLevel);
    }
  });

  test('Research advances a player project and finishes it', () {
    final WorldState world = sim.world;
    final NationState player = world.nations[world.playerNation];
    final TechDefinition tech = Techs.get(Techs.infantryWeapons)!;
    expect(ResearchSystem.canStart(player, tech), isTrue);
    final CommandResult result = ResearchSystem.start(
        sim, SimCommand(CommandType.startResearch, player.id, world.tick, amount: tech.id), player.id);
    expect(result.accepted, isTrue);
    expect(player.researchTech, tech.id);
    for (int m = 0; m < 24 && !ResearchSystem.has(player, tech.id); m++) {
      ResearchSystem.monthly(sim);
    }
    expect(ResearchSystem.has(player, tech.id), isTrue);
    expect(ResearchSystem.armyMultiplier(world, player.id), greaterThan(1.0));
    expect(ResearchSystem.researchPoints(world, player.id), 0);
  });

  test('AI nations pick their own research without the player', () {
    final WorldState world = sim.world;
    final NationState player = world.nations[world.playerNation];
    final int before = player.techs.length;
    for (int m = 0; m < 12; m++) {
      ResearchSystem.monthly(sim);
    }
    expect(player.techs.length, before);
    int aiWithTech = 0;
    for (int n = 1; n < world.nations.length; n++) {
      if (n == world.playerNation) continue;
      if (world.nations[n].techs.isNotEmpty) aiWithTech++;
    }
    expect(aiWithTech, greaterThan(0));
  });
}
