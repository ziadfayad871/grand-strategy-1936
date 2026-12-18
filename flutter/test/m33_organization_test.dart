// M33 from the C# suite: the international bodies are real memberships with real
// effects. The exact bodies carry the published membership, membership pays in
// income, an aggressor loses its seat in a regional body and lands under United
// Nations sanctions, and a save reloads the same picture. Ported case for case from
// M33_OrganizationTests.cs.
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/assets/game_assets.dart';
import 'package:imperium/src/map/province_map.dart';
import 'package:imperium/src/sim/commands.dart';
import 'package:imperium/src/sim/sim_model.dart';
import 'package:imperium/src/sim/simulation.dart';
import 'package:imperium/src/sim/simulation_config.dart';
import 'package:imperium/src/sim/world/organization_system.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ProvinceMap modernMap;
  late ProvinceMap map1936;

  setUpAll(() async {
    modernMap = await GameAssets.loadMap('2026');
    map1936 = await GameAssets.loadMap('1936');
  });

  Simulation modern(int seed) => Simulation.createNew(
      modernMap, seed, SimulationConfig(), modernMap.findNationByTag('EGY'));

  test('TheExactBodiesCarryTheirPublishedMembership', () {
    final Simulation simulation = modern(301);
    final WorldState world = simulation.world;
    expect(world.organization('EU')!.members.length, 27);
    expect(world.organization('OPEC')!.members.length, 11);
    expect(world.organization('BRICS')!.members.length, 11);
    expect(world.organization('G20')!.members.length, 19);
    expect(world.organization('ASEAN')!.members.length, 11);
    expect(world.organization('AL')!.members.length, 22);
    expect(world.organization('AU')!.members.length, 55);
    expect(world.organization('AU')!.suspended.length, 6);
    // the published figure, not an approximation: 193 member states
    expect(world.organization('UN')!.members.length, 193);
    expect(world.organization('IMF')!.members.length, 191);
    expect(world.organization('WB')!.members.length, 189);
  });

  test('The1936WorldCarriesTheLeagueOfNations', () {
    final Simulation simulation = Simulation.createNew(map1936, 302, SimulationConfig(), 1);
    final Organization league = simulation.world.organization('LON')!;
    expect(league, isNotNull);
    expect(league.members.length, greaterThanOrEqualTo(40),
        reason: 'League members: ${league.members.length}');
    final int germany = map1936.findNationByTag('DEU');
    // left in 1933
    expect(league.members, isNot(contains(germany)));
  });

  test('MembershipPaysAndSanctionsCost', () {
    final Simulation simulation = modern(303);
    final WorldState world = simulation.world;
    final int egypt = world.playerNation;
    final double plain = OrganizationSystem.incomeMultiplier(world, egypt);
    expect(plain, greaterThanOrEqualTo(1.0), reason: 'a member is never below par: $plain');

    final Organization eu = world.organization('EU')!;
    eu.members.add(egypt);
    final double withEu = OrganizationSystem.incomeMultiplier(world, egypt);
    expect(withEu, greaterThan(plain + 0.1),
        reason: 'EU membership must add its bonus: $withEu vs $plain');

    final Organization un = world.organization('UN')!;
    un.sanctioned.add(egypt);
    final double sanctioned = OrganizationSystem.incomeMultiplier(world, egypt);
    expect(sanctioned, lessThan(withEu * 0.9), reason: 'sanctioned multiplier: $sanctioned');
    un.sanctioned.clear();
  });

  test('AnAggressorLosesItsSeatAndLandsUnderSanctions', () {
    final Simulation simulation = modern(304);
    final WorldState world = simulation.world;
    final Organization arabLeague = world.organization('AL')!;
    expect(arabLeague, isNotNull);

    // two members of the same regional body, one of them weak enough to be
    // attacked without a coalition
    final int attacker = modernMap.findNationByTag('SAU');
    final int victim = modernMap.findNationByTag('COM');
    final NationState attackerState = world.nations[attacker];
    attackerState.stability = 30;
    final CommandResult war = simulation
        .apply(SimCommand(CommandType.declareWar, attacker, world.tick, targetNation: victim));
    expect(war.outcome, CommandOutcome.accepted);
    attackerState.warsDeclared = 1;

    OrganizationSystem.monthly(simulation);
    expect(arabLeague.suspended, contains(attacker));
    expect(world.isSanctioned(attacker), isTrue,
        reason: 'the UN should have sanctioned the aggressor');
  });

  test('ASaveReloadsIntoTheSameBodies', () {
    final Simulation simulation = modern(305);
    final Simulation loaded =
        Simulation.load(simulation.save(), modernMap, SimulationConfig());
    expect(loaded.world.organizations.length, simulation.world.organizations.length);
    expect(loaded.world.organization('EU')!.members.length,
        simulation.world.organization('EU')!.members.length);
    expect(loaded.world.organization('AU')!.suspended.length,
        simulation.world.organization('AU')!.suspended.length);
  });
}
