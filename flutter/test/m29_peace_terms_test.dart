// M29 from the C# suite: peace is offered on terms, the other side weighs them
// against the war, and a machine that is losing asks the player for a white peace
// which the player can take or refuse. Ported case for case from
// M29_PeaceTermsTests.cs.
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/assets/game_assets.dart';
import 'package:imperium/src/map/province_map.dart';
import 'package:imperium/src/sim/commands.dart';
import 'package:imperium/src/sim/diplomacy/peace_terms.dart';
import 'package:imperium/src/sim/diplomacy/subjugation.dart';
import 'package:imperium/src/sim/diplomacy/war_score.dart';
import 'package:imperium/src/sim/military/combat_system.dart';
import 'package:imperium/src/sim/save_codec.dart';
import 'package:imperium/src/sim/sim_events.dart';
import 'package:imperium/src/sim/sim_model.dart';
import 'package:imperium/src/sim/simulation.dart';
import 'package:imperium/src/sim/simulation_config.dart';
import 'package:imperium/src/sim/world/subject.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ProvinceMap map;

  setUpAll(() async {
    map = await GameAssets.loadMap('1936');
  });

  Simulation newSimulation(int seed) => Simulation.createNew(map, seed, SimulationConfig(), 1);

  int other(Simulation simulation, int skip) {
    for (int i = 1; i < simulation.world.nations.length; i++) {
      if (i != skip && !simulation.world.nations[i].isDefeated) return i;
    }
    throw StateError('no other nation');
  }

  /// Occupies the enemy's ground until the war score covers what [term] demands.
  void gainSettlementScore(Simulation simulation, NationState player, NationState enemy, int term,
      {int province = -1}) {
    final WorldState world = simulation.world;
    final War war = world.findWar(player.id, enemy.id)!;
    final int demand = WarScore.demand(simulation, war, term, province);
    for (final ProvinceState ground in world.provinces) {
      if (WarScore.ofAttacker(simulation, war) >= demand) break;
      if (ground.owner == enemy.id && ground.controller == enemy.id && !ground.isCapital) {
        CombatSystem.occupy(simulation, ground, player.id, enemy.id);
      }
    }
    expect(WarScore.ofAttacker(simulation, war), greaterThanOrEqualTo(demand));
  }

  test('AWinningNationRefusesAWhitePeace', () {
    final Simulation simulation = newSimulation(141);
    final WorldState world = simulation.world;
    final NationState player = world.nations[world.playerNation];
    final NationState enemy = world.nations[other(simulation, player.id)];
    simulation.apply(SimCommand(CommandType.declareWar, player.id, world.tick, targetNation: enemy.id));
    enemy.warExhaustion = 0;

    // the enemy is winning: it holds more ground than the player
    final int give = world.provinces.where((ProvinceState p) => p.controller == player.id).length + 5;
    int moved = 0;
    for (int i = 0; i < world.provinces.length && moved < give; i++) {
      if (world.provinces[i].controller == enemy.id) continue;
      world.provinces[i].controller = enemy.id;
      moved++;
    }

    final CommandResult refused = simulation
        .apply(SimCommand(CommandType.offerPeace, player.id, world.tick, targetNation: enemy.id));
    expect(refused.outcome, CommandOutcome.rejectedNotAllowed);
    expect(player.isAtWarWith(enemy.id), isTrue);
  });

  test('TributeTransfersMoneyOnlyWhenTheWarSupportsTheOffer', () {
    final Simulation simulation = newSimulation(142);
    final WorldState world = simulation.world;
    final NationState player = world.nations[world.playerNation];
    final NationState enemy = world.nations[other(simulation, player.id)];
    player.treasury = 500;
    simulation.apply(SimCommand(CommandType.declareWar, player.id, world.tick, targetNation: enemy.id));
    enemy.warExhaustion = 30;
    final int treasuryBefore = enemy.treasury;

    final SimCommand offer = SimCommand(CommandType.offerPeace, player.id, world.tick,
        targetNation: enemy.id, amount: PeaceTerm.tribute, textId: 100);
    expect(simulation.apply(offer).outcome, CommandOutcome.rejectedNotAllowed);
    expect(player.treasury, 500);
    expect(enemy.treasury, treasuryBefore);
    gainSettlementScore(simulation, player, enemy, PeaceTerm.tribute);
    final CommandResult result = simulation.apply(offer);

    expect(result.outcome, CommandOutcome.accepted);
    expect(player.treasury, 400);
    expect(enemy.treasury, treasuryBefore + 100);
    expect(player.isAtWarWith(enemy.id), isFalse);
  });

  test('AProvinceCanBeHandedOverForPeace', () {
    final Simulation simulation = newSimulation(143);
    final WorldState world = simulation.world;
    final NationState player = world.nations[world.playerNation];
    final NationState enemy = world.nations[other(simulation, player.id)];
    simulation.apply(SimCommand(CommandType.declareWar, player.id, world.tick, targetNation: enemy.id));
    enemy.warExhaustion = 10;
    int province = -1;
    for (int i = 0; i < world.provinces.length && province < 0; i++) {
      if (world.provinces[i].owner == player.id &&
          world.provinces[i].controller == player.id &&
          !world.provinces[i].isCapital) {
        province = i;
      }
    }
    expect(province, greaterThanOrEqualTo(0));

    final SimCommand offer = SimCommand(CommandType.offerPeace, player.id, world.tick,
        targetNation: enemy.id, provinceId: province, amount: PeaceTerm.cedeProvince);
    expect(simulation.apply(offer).outcome, CommandOutcome.rejectedNotAllowed);
    expect(world.provinces[province].owner, player.id);
    gainSettlementScore(simulation, player, enemy, PeaceTerm.cedeProvince, province: province);
    final CommandResult result = simulation.apply(offer);

    expect(result.outcome, CommandOutcome.accepted);
    expect(world.provinces[province].owner, enemy.id);
    expect(player.isAtWarWith(enemy.id), isFalse);
  });

  test('TheCapitalIsNotOnTheTable', () {
    final Simulation simulation = newSimulation(144);
    final WorldState world = simulation.world;
    final NationState player = world.nations[world.playerNation];
    final NationState enemy = world.nations[other(simulation, player.id)];
    simulation.apply(SimCommand(CommandType.declareWar, player.id, world.tick, targetNation: enemy.id));

    final CommandResult result = simulation.apply(SimCommand(CommandType.offerPeace, player.id, world.tick,
        targetNation: enemy.id, provinceId: player.capitalProvince, amount: PeaceTerm.cedeProvince));

    expect(result.outcome, CommandOutcome.rejectedInvalidTarget);
  });

  test('ALosingMachineAsksThePlayerForPeaceAndThePlayerCanAnswer', () {
    final Simulation simulation = newSimulation(145);
    final WorldState world = simulation.world;
    final NationState player = world.nations[world.playerNation];
    final NationState enemy = world.nations[other(simulation, player.id)];
    simulation.apply(SimCommand(CommandType.declareWar, enemy.id, world.tick, targetNation: player.id));
    enemy.warExhaustion = 70;

    Subjugation.offerPeaceToPlayer(simulation);

    expect(player.pendingPeaceFrom, enemy.id);
    expect(player.peaceExpiresTick, greaterThan(world.tick));

    expect(simulation.apply(SimCommand(CommandType.acceptPeace, player.id, world.tick)).outcome,
        CommandOutcome.accepted);
    expect(player.isAtWarWith(enemy.id), isFalse);
    expect(player.pendingPeaceFrom, Subjects.noOverlord);
  });

  test('RefusingAPeaceOfferKeepsTheWarAndIsRemembered', () {
    final Simulation simulation = newSimulation(146);
    final WorldState world = simulation.world;
    final NationState player = world.nations[world.playerNation];
    final NationState enemy = world.nations[other(simulation, player.id)];
    simulation.apply(SimCommand(CommandType.declareWar, enemy.id, world.tick, targetNation: player.id));
    player.pendingPeaceFrom = enemy.id;
    player.peaceExpiresTick = world.tick + 100;
    final int before = enemy.grievances[player.id];

    expect(simulation.apply(SimCommand(CommandType.refusePeace, player.id, world.tick)).outcome,
        CommandOutcome.accepted);

    expect(player.isAtWarWith(enemy.id), isTrue);
    expect(enemy.grievances[player.id], greaterThan(before));
    expect(world.events.ofType(EventType.peaceRefused), isNotEmpty);
  });

  test('APeaceOfferLapsesAndThePendingOfferSurvivesASave', () {
    final Simulation simulation = newSimulation(147);
    final WorldState world = simulation.world;
    final NationState player = world.nations[world.playerNation];
    final NationState enemy = world.nations[other(simulation, player.id)];
    player.pendingPeaceFrom = enemy.id;
    player.peaceExpiresTick = world.tick + 10;

    final WorldState loaded = SaveCodec.readWorld(simulation.save(), map);
    expect(loaded.nations[player.id].pendingPeaceFrom, enemy.id);

    world.tick += 20;
    Subjugation.expirePeaceOffers(simulation);
    expect(player.pendingPeaceFrom, Subjects.noOverlord);
  });
}
