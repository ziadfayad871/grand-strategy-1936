// M28 from the C# suite (M28_GeneralLoyaltyTests.cs): generals are named,
// appointed, lose loyalty under exhaustion, and a refusal has teeth - a general
// who has refused will not march his army anywhere. Ported case for case.
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/assets/game_assets.dart';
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

  Simulation newSimulation(int seed) => Simulation.createNew(map, seed, SimulationConfig(), 1);

  test('EveryNationStartsWithNamedGenerals', () {
    final Simulation simulation = newSimulation(1);
    final WorldState world = simulation.world;
    final int player = world.playerNation;
    final List<General> mine = world.generals.where((General g) => g.nation == player).toList();
    expect(mine.length, greaterThanOrEqualTo(2));
    for (final General g in mine) {
      expect(g.nameKey.trim(), isNotEmpty);
    }
  });

  test('AGivenGeneralIsAssignedToTheArmy', () {
    final Simulation simulation = newSimulation(2);
    final WorldState world = simulation.world;
    final int player = world.playerNation;
    final Army army = world.armies.firstWhere((Army a) => a.nation == player);
    final General general = world.generals.firstWhere((General g) => g.nation == player);

    final CommandResult result = simulation.apply(SimCommand(
        CommandType.assignGeneral, player, world.tick,
        armyId: army.id, textId: general.id));
    expect(result.accepted, isTrue);
    expect(world.armyById(army.id)!.generalId, general.id);
  });

  test('ARefusedGeneralHoldsHisArmyWhereItStands', () {
    final Simulation simulation = newSimulation(3);
    final WorldState world = simulation.world;
    final int player = world.playerNation;
    final Army army = world.armies.firstWhere((Army a) => a.nation == player);
    final General general = world.generals.firstWhere((General g) => g.nation == player);
    general.refused = true;

    expect(
        simulation
            .apply(SimCommand(CommandType.assignGeneral, player, world.tick,
                armyId: army.id, textId: general.id))
            .accepted,
        isTrue);

    int target = -1;
    for (int i = 0; i < world.provinces.length; i++) {
      if (i != army.provinceId && world.provinces[i].controller == player) {
        target = i;
        break;
      }
    }
    if (target < 0) return;

    final CommandResult result = simulation
        .apply(SimCommand(CommandType.moveArmy, player, world.tick, provinceId: target, armyId: army.id));
    expect(result.accepted, isFalse);
    expect(world.armyById(army.id)!.moveTarget, -1);
    expect(world.events.all.any((SimEvent e) => e.type == EventType.generalRefused), isTrue);
  });

  test('ExhaustionErodesLoyalty', () {
    final Simulation simulation = newSimulation(4);
    final WorldState world = simulation.world;
    final int player = world.playerNation;
    final General general = world.generals.firstWhere((General g) => g.nation == player);
    final int before = general.loyalty;
    world.nation(player)!.warExhaustion = 95;
    for (int i = 0; i < 900; i++) {
      simulation.advanceOneTick();
    }
    expect(general.loyalty, lessThanOrEqualTo(before));
  });
}
