// M9 from the C# suite (M9_SharedWorldTests.cs): a shared world where each
// friend claims one nation and orders land on the next tick. Ported case for
// case, on top of the ported SharedWorldHost.
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/assets/game_assets.dart';
import 'package:imperium/src/map/province_map.dart';
import 'package:imperium/src/sim/commands.dart';
import 'package:imperium/src/sim/hosting/shared_world_host.dart';
import 'package:imperium/src/sim/simulation.dart';
import 'package:imperium/src/sim/simulation_config.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ProvinceMap map;

  setUpAll(() async {
    map = await GameAssets.loadMap('1936');
  });

  Simulation newSimulation(int seed) => Simulation.createNew(map, seed, SimulationConfig(), 1);

  test('ANationCanOnlyBeClaimedOnce', () {
    final Simulation simulation = newSimulation(14);
    final SharedWorldHost host = SharedWorldHost(simulation);
    final int nation = simulation.world.playerNation;

    expect(host.claim(nation, 'ziad', <String>[]), isTrue);
    expect(simulation.world.nation(nation)!.isHumanControlled, isTrue);

    final List<String> reason = <String>[];
    expect(host.claim(nation, 'someone else', reason), isFalse);
    expect(reason.single, isNotEmpty);
  });

  test('AnOrderFromAClaimedNationIsAppliedOnTheNextTick', () {
    final Simulation simulation = newSimulation(15);
    final SharedWorldHost host = SharedWorldHost(simulation);
    final int nation = simulation.world.playerNation;
    host.claim(nation, 'ziad', <String>[]);

    host.submit(
        nation,
        SimCommand(CommandType.setTaxRate, nation, simulation.world.tick, amount: 37),
        'ziad');
    expect(host.pendingOrders.length, 1);

    host.advanceTo(simulation.world.tick + 5, 5);

    expect(host.pendingOrders, isEmpty);
    expect(simulation.world.nation(nation)!.taxRate, 37);
  });

  test('AnOrderForAnUnclaimedNationIsNotApplied', () {
    final Simulation simulation = newSimulation(16);
    final SharedWorldHost host = SharedWorldHost(simulation);
    final int nation = simulation.world.playerNation;
    final int taxBefore = simulation.world.nation(nation)!.taxRate;

    host.submit(
        nation,
        SimCommand(CommandType.setTaxRate, nation, simulation.world.tick, amount: 60),
        'stranger');
    host.advanceTo(simulation.world.tick + 5, 5);

    expect(simulation.world.nation(nation)!.taxRate, taxBefore);
  });
}
