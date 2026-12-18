// M32 from the C# suite: the alliance screen's orders are engine orders. A bloc has
// a mark, a level and a power read from the world; a member can be invited in, and a
// member can be helped with money or weapons. Ported case for case from
// M32_AllianceScreenTests.cs, on the 2026 map the C# modern cases use.
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/assets/game_assets.dart';
import 'package:imperium/src/map/province_map.dart';
import 'package:imperium/src/sim/commands.dart';
import 'package:imperium/src/sim/sim_model.dart';
import 'package:imperium/src/sim/simulation.dart';
import 'package:imperium/src/sim/simulation_config.dart';
import 'package:imperium/src/sim/world_tables.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ProvinceMap map;

  setUpAll(() async {
    map = await GameAssets.loadMap('2026');
  });

  Simulation modern(int seed) =>
      Simulation.createNew(map, seed, SimulationConfig(), map.findNationByTag('USA'));

  Alliance? blocOf(Simulation simulation, String name) {
    for (int i = 0; i < simulation.world.alliances.length; i++) {
      if (simulation.world.alliances[i].nameArabic == name) return simulation.world.alliances[i];
    }
    return null;
  }

  test('EveryBlocCarriesItsOwnMark', () {
    final Simulation simulation = modern(201);
    for (int i = 0; i < simulation.world.alliances.length; i++) {
      expect(simulation.world.alliances[i].emblem.trim(), isNotEmpty,
          reason: 'no emblem on ${simulation.world.alliances[i].nameArabic}');
    }
  });

  test('PowerAndLevelFollowTheMembers', () {
    final Simulation simulation = modern(202);
    final WorldState world = simulation.world;
    final Alliance nato = blocOf(simulation, 'NATO')!;
    expect(nato, isNotNull);
    final int power = Alliances.power(world, nato);
    expect(power, greaterThan(0), reason: 'power: $power');
    expect(Alliances.level(power), inInclusiveRange(1, 5));

    // losing members must lower the bloc: take every member but the player out of it
    final int before = power;
    final int player = world.playerNation;
    nato.members.clear();
    nato.members.add(player);
    expect(Alliances.power(world, nato), lessThan(before));
  });

  test('AWeakNeighbourCanBeInvitedAndTheBlocGrows', () {
    final Simulation simulation = modern(203);
    final WorldState world = simulation.world;
    final Alliance nato = blocOf(simulation, 'NATO')!;
    final int player = world.playerNation;
    final NationState me = world.nations[player];
    me.treasury = 500;

    // the smallest independent nation that is not already in a bloc and does not
    // resent the player
    int candidate = 0;
    int best = 1 << 30;
    for (int i = 1; i < world.nations.length; i++) {
      final NationState other = world.nations[i];
      if (other.isDefeated || other.id == player) continue;
      if (world.allianceOf(other.id) != null) continue;
      if (other.grievances[player] > 60) continue;
      if (me.isAtWarWith(other.id)) continue;
      final int provinces = world.countControlledBy(other.id);
      if (provinces <= 0 || provinces >= best) continue;
      best = provinces;
      candidate = other.id;
    }
    expect(candidate, isNot(0), reason: 'no candidate found');

    final int before = nato.members.length;
    final CommandResult result = simulation
        .apply(SimCommand(CommandType.inviteAlliance, player, world.tick, targetNation: candidate));
    expect(result.outcome, CommandOutcome.accepted);
    expect(nato.members.length, before + 1);
    expect(nato.members, contains(candidate));
    expect(nato.contains(candidate), isTrue);
  });

  test('MoneyAndWeaponsReachAMember', () {
    final Simulation simulation = modern(204);
    final WorldState world = simulation.world;
    final int player = world.playerNation;
    final NationState me = world.nations[player];
    final Alliance nato = blocOf(simulation, 'NATO')!;
    int ally = 0;
    for (int i = 0; i < nato.members.length; i++) {
      if (nato.members[i] != player) {
        ally = nato.members[i];
        break;
      }
    }
    expect(ally, isNot(0));

    final NationState other = world.nations[ally];
    me.treasury = 300;
    final int mineBefore = me.treasury, theirsBefore = other.treasury;
    final CommandResult money = simulation.apply(
        SimCommand(CommandType.aidAlly, player, world.tick, targetNation: ally, amount: 40));
    expect(money.outcome, CommandOutcome.accepted);
    expect(me.treasury, mineBefore - 40);
    expect(other.treasury, theirsBefore + 40);

    me.weapons = 30;
    final int weaponsBefore = other.weapons;
    final CommandResult arms = simulation.apply(SimCommand(CommandType.aidAlly, player, world.tick,
        targetNation: ally, amount: 10, textId: 1));
    expect(arms.outcome, CommandOutcome.accepted);
    expect(other.weapons, weaponsBefore + 10);
    expect(me.weapons, 20);
  });

  test('AidToANationOutsideTheBlocIsRefused', () {
    final Simulation simulation = modern(205);
    final WorldState world = simulation.world;
    final int player = world.playerNation;
    final NationState me = world.nations[player];
    me.treasury = 300;
    int outsider = 0;
    for (int i = 1; i < world.nations.length; i++) {
      final NationState other = world.nations[i];
      if (other.isDefeated || other.id == player) continue;
      if (world.allianceOf(other.id) != null) continue;
      if (world.countControlledBy(other.id) <= 0) continue;
      outsider = other.id;
      break;
    }
    expect(outsider, isNot(0));
    final CommandResult result = simulation.apply(
        SimCommand(CommandType.aidAlly, player, world.tick, targetNation: outsider, amount: 40));
    expect(result.outcome, CommandOutcome.rejectedNotAllowed);
  });
}
