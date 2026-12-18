// M15 from the C# suite (M15_AllianceAndBlockadeTests.cs): an alliance is a
// promise with a price - an ally is dragged into your war, and a member that
// outgrows a partner who is losing walks out. A blockade is not a label either:
// it cuts the enemy's supply as well as its money. Ported case for case.
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/assets/game_assets.dart';
import 'package:imperium/src/map/province_map.dart';
import 'package:imperium/src/sim/commands.dart';
import 'package:imperium/src/sim/diplomacy/ally_betrayal.dart';
import 'package:imperium/src/sim/military/navy.dart';
import 'package:imperium/src/sim/military/supply_system.dart';
import 'package:imperium/src/sim/sim_model.dart';
import 'package:imperium/src/sim/simulation.dart';
import 'package:imperium/src/sim/simulation_config.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ProvinceMap map;

  setUpAll(() async {
    map = await GameAssets.loadMap('2026');
  });

  Simulation start() {
    final Simulation simulation =
        Simulation.createNew(map, 2026, SimulationConfig(), map.findNationByTag('EGY'));
    simulation.world.paused = false;
    return simulation;
  }

  Alliance joinBloc(WorldState world, int id, int a, int b) {
    final Alliance bloc = Alliance()
      ..id = id
      ..nameArabic = 'تحالف اختبار'
      ..members = <int>[a, b];
    world.alliances.add(bloc);
    world.nation(a)!.allies.add(b);
    world.nation(b)!.allies.add(a);
    return bloc;
  }

  test('AnAllyIsDraggedIntoTheWarWithYou', () {
    final Simulation simulation = start();
    final WorldState world = simulation.world;
    final int ally = map.findNationByTag('LBY');
    final int enemy = map.findNationByTag('ISR');
    joinBloc(world, 900, world.playerNation, ally);

    simulation.apply(
        SimCommand(CommandType.declareWar, world.playerNation, world.tick, targetNation: enemy));

    expect(world.nation(world.playerNation)!.isAtWarWith(enemy), isTrue);
    expect(world.nation(ally)!.isAtWarWith(enemy), isTrue,
        reason: 'the ally has to be in the war, not on the fence');
  });

  test('AStrongMemberLeavesAPartnerThatIsLosing', () {
    final Simulation simulation = start();
    final WorldState world = simulation.world;
    final int strong = map.findNationByTag('ISR');
    final Alliance bloc = joinBloc(world, 901, world.playerNation, strong);

    // the ally is many times stronger, and the player is finished
    world.armies.add(Army()
      ..id = 9000
      ..nation = strong
      ..provinceId = 0
      ..strength = 500000
      ..morale = 100
      ..supply = 100);
    world.nation(world.playerNation)!.warExhaustion = 90;

    final int risk = AllyBetrayal.risk(world, strong, world.playerNation);
    expect(risk, greaterThanOrEqualTo(AllyBetrayal.riskToLeave), reason: 'risk was $risk');

    // the member that walks out is the strong one: the weak partner is left alone
    for (int month = 0; month < 60 && bloc.members.contains(strong); month++) {
      AllyBetrayal.monthly(simulation);
    }

    expect(bloc.members.contains(strong), isFalse, reason: 'the strong member should have walked out');
    expect(world.nation(strong)!.isAlliedWith(world.playerNation), isFalse);
  });

  test('AWeakAllyIsNotAtRiskOfLeaving', () {
    final Simulation simulation = start();
    final WorldState world = simulation.world;
    final int small = map.findNationByTag('LBY');
    joinBloc(world, 902, world.playerNation, small);
    expect(AllyBetrayal.risk(world, small, world.playerNation), lessThan(AllyBetrayal.riskToLeave));
  });

  test('ABlockadeCutsSupplyAsWellAsIncome', () {
    final Simulation simulation = start();
    final WorldState world = simulation.world;
    final int enemy = map.findNationByTag('ISR');
    simulation.apply(
        SimCommand(CommandType.declareWar, world.playerNation, world.tick, targetNation: enemy));

    int coast = -1;
    for (int p = 0; p < world.provinces.length && coast < 0; p++) {
      if (world.provinces[p].controller != world.playerNation) continue;
      if (world.provinces[p].isCapital) continue;
      if (simulation.sea.count(p) > 0) coast = p;
    }
    expect(coast, greaterThanOrEqualTo(0));

    SupplySystem.recalculate(simulation);
    final int before = world.provinces[coast].supplyLevel;

    world.fleets.add(Fleet()
      ..id = 9001
      ..nation = enemy
      ..provinceId = coast
      ..ships = 60
      ..mission = FleetMission.blockade);
    SupplySystem.recalculate(simulation);
    final int after = world.provinces[coast].supplyLevel;

    expect(after, lessThan(before), reason: 'supply went from $before to $after');
    expect(NavySystem.blockadeMultiplier(world, world.playerNation), lessThan(1.0));
  });
}
