// M31 from the C# suite: the real blocs exist as entities in both eras, members
// cannot fight each other, and an attack on one member brings the bloc in.
// Ported case for case from M31_AllianceTests.cs.
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/assets/game_assets.dart';
import 'package:imperium/src/map/province_definition.dart';
import 'package:imperium/src/map/province_map.dart';
import 'package:imperium/src/sim/commands.dart';
import 'package:imperium/src/sim/save_codec.dart';
import 'package:imperium/src/sim/sim_model.dart';
import 'package:imperium/src/sim/simulation.dart';
import 'package:imperium/src/sim/simulation_config.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ProvinceMap old;
  late ProvinceMap modern;

  setUpAll(() async {
    old = await GameAssets.loadMap('1936');
    modern = await GameAssets.loadMap('2026');
  });

  int tag(ProvinceMap map, String code) {
    for (final NationDefinition nation in map.nations.cast<NationDefinition>()) {
      if (nation.tag.toUpperCase() == code.toUpperCase()) return nation.id;
    }
    throw StateError('no nation $code');
  }

  Simulation oldWorld(int seed) => Simulation.createNew(old, seed, SimulationConfig(), 1);

  Simulation modernWorld(int seed) =>
      Simulation.createNew(modern, seed, SimulationConfig(), tag(modern, 'EGY'));

  Alliance? named(WorldState world, String name) {
    for (final Alliance alliance in world.alliances) {
      if (alliance.nameArabic == name) return alliance;
    }
    return null;
  }

  test('The1936WorldCarriesItsOwnBlocs', () {
    final Simulation simulation = oldWorld(161);
    final WorldState world = simulation.world;
    expect(world.alliances.length, greaterThanOrEqualTo(4),
        reason: 'blocs in 1936: ${world.alliances.length}');
    final Alliance? axis = named(world, 'Axis');
    expect(axis, isNotNull);
    expect(axis!.members, contains(tag(simulation.map, 'DEU')));
    expect(axis.members, contains(tag(simulation.map, 'ITA')));
  });

  test('TheModernWorldCarriesNatoAndTheRussianBloc', () {
    final Simulation simulation = modernWorld(162);
    final WorldState world = simulation.world;
    final Alliance? nato = named(world, 'NATO');
    final Alliance? csto = named(world, 'CSTO');
    expect(nato, isNotNull);
    expect(csto, isNotNull);
    expect(nato!.members.length, greaterThanOrEqualTo(25),
        reason: 'NATO members on this map: ${nato.members.length}');
    expect(nato.members, contains(tag(simulation.map, 'USA')));
    expect(nato.members, contains(tag(simulation.map, 'DEU')));
    expect(csto!.members, contains(tag(simulation.map, 'RUS')));
    for (final int member in nato.members) {
      expect(csto.contains(member), isFalse, reason: 'a nation cannot be in NATO and the CSTO');
    }
  });

  test('YouCannotDeclareWarOnYourOwnAlliance', () {
    final Simulation simulation = modernWorld(163);
    final WorldState world = simulation.world;
    final int usa = tag(simulation.map, 'USA');
    final int canada = tag(simulation.map, 'CAN');

    final CommandResult result =
        simulation.apply(SimCommand(CommandType.declareWar, usa, world.tick, targetNation: canada));

    expect(result.outcome, CommandOutcome.rejectedNotAllowed);
    expect(world.nations[usa].isAtWarWith(canada), isFalse);
  });

  test('AnAttackOnOneMemberBringsTheBlocIn', () {
    final Simulation simulation = modernWorld(164);
    final WorldState world = simulation.world;
    final int usa = tag(simulation.map, 'USA');
    final int canada = tag(simulation.map, 'CAN');
    final int russia = tag(simulation.map, 'RUS');

    final CommandResult result =
        simulation.apply(SimCommand(CommandType.declareWar, russia, world.tick, targetNation: canada));

    expect(result.outcome, CommandOutcome.accepted);
    expect(world.nations[canada].isAtWarWith(russia), isTrue);
    expect(world.nations[usa].isAtWarWith(russia), isTrue, reason: 'the rest of NATO joins the war');
  });

  test('TheBlocsComeBackFromTheSameTableOnLoad', () {
    final Simulation simulation = modernWorld(165);
    final WorldState loaded = SaveCodec.readWorld(simulation.save(), simulation.map);

    final Alliance? nato = named(loaded, 'NATO');
    expect(nato, isNotNull);
    expect(nato!.members, contains(tag(simulation.map, 'USA')));
  });
}
