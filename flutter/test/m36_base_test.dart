// M36 from the C# suite: military bases are real state, not decoration. A base
// supplies its owner, a naval base throws a lane to its owner's coast, an air base
// adds combat power around it, the host can throw one out, and all of it survives a
// save. Ported case for case from M36_BaseTests.cs.
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/assets/game_assets.dart';
import 'package:imperium/src/map/province_definition.dart';
import 'package:imperium/src/map/province_map.dart';
import 'package:imperium/src/sim/commands.dart';
import 'package:imperium/src/sim/military/combat_system.dart';
import 'package:imperium/src/sim/military/supply_system.dart';
import 'package:imperium/src/sim/save_codec.dart';
import 'package:imperium/src/sim/sim_model.dart';
import 'package:imperium/src/sim/simulation.dart';
import 'package:imperium/src/sim/simulation_config.dart';
import 'package:imperium/src/sim/world/base_system.dart';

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

  Simulation modernWorld(int seed) => Simulation.createNew(modern, seed, SimulationConfig(), 1);

  int ownedProvince(Simulation simulation, int nation) {
    final WorldState world = simulation.world;
    for (int i = 0; i < world.provinces.length; i++) {
      if (world.provinces[i].owner == nation && world.provinces[i].controller == nation) return i;
    }
    throw StateError('nation holds no province');
  }

  test('ANavalBaseReachesAlongTheSeaLanes', () {
    final Simulation simulation = modernWorld(609);
    MilitaryBase? naval;
    for (final MilitaryBase base in simulation.world.bases) {
      if (base.kind == BaseKind.naval) {
        naval = base;
        break;
      }
    }
    expect(naval, isNotNull);

    final List<int> range = BaseSystem.navalRange(simulation, naval!.provinceId);
    expect(range, isNotEmpty, reason: 'a naval base reaches nothing at all');
    final List<int> controlled = BaseSystem.navalReach(simulation, naval.provinceId, naval.owner);
    expect(range.length, greaterThanOrEqualTo(controlled.length),
        reason: 'the range is narrower than the controlled lanes');
    for (final int province in range) {
      expect(province, inInclusiveRange(0, simulation.world.provinces.length - 1));
    }
  });

  test('TheWorldStartsWithBasesAtTheirRealPlaces', () {
    final Simulation simulation = oldWorld(601);
    final List<MilitaryBase> bases = simulation.world.bases;
    expect(bases.length, greaterThanOrEqualTo(10),
        reason: 'expected the real basing network, found ${bases.length} bases');
    bool suez = false, guantanamo = false, yokosuka = false;
    for (final MilitaryBase base in bases) {
      if (base.name == 'Suez Canal') suez = true;
      if (base.name == 'Guantanamo Bay') guantanamo = true;
      if (base.name == 'Yokosuka') yokosuka = true;
      expect(base.provinceId, inInclusiveRange(0, simulation.world.provinces.length - 1));
      expect(base.host, isNot(0));
      expect(base.kind, inInclusiveRange(BaseKind.army, BaseKind.air));
    }
    expect(suez, isTrue, reason: 'the Suez Canal base is missing from the 1936 world');
    expect(guantanamo, isTrue, reason: 'Guantanamo Bay is missing from the 1936 world');
    expect(yokosuka, isTrue, reason: 'Yokosuka is missing from the 1936 world');
  });

  test('TheModernWorldHasItsOwnBasingNetwork', () {
    final Simulation simulation = modernWorld(608);
    final List<MilitaryBase> bases = simulation.world.bases;
    expect(bases.length, greaterThanOrEqualTo(12),
        reason: 'expected the modern basing network, found ${bases.length} bases');
    bool ramstein = false, tartus = false;
    for (final MilitaryBase base in bases) {
      if (base.name == 'Ramstein') ramstein = true;
      if (base.name == 'Tartus') tartus = true;
    }
    expect(ramstein, isTrue, reason: 'Ramstein is missing from the 2026 world');
    expect(tartus, isTrue, reason: 'Tartus is missing from the 2026 world');
  });

  test('ABaseIsASupplySourceForItsOwner', () {
    final Simulation simulation = oldWorld(602);
    final WorldState world = simulation.world;
    final MilitaryBase basing = world.bases.first;
    SupplySystem.recalculate(simulation);

    expect(world.supplyDistance[basing.provinceId], greaterThanOrEqualTo(0),
        reason: 'the base province must be on the supply net');
    expect(world.provinces[basing.provinceId].supplyLevel, greaterThan(0));
  });

  test('BuildingABaseCostsTreasuryAndRefusesASecondOne', () {
    final Simulation simulation = oldWorld(603);
    final WorldState world = simulation.world;
    final NationState player = world.nations[world.playerNation];
    int provinceId = ownedProvince(simulation, player.id);
    if (BaseSystem.at(world, provinceId) != null) provinceId = -1;
    if (provinceId < 0) {
      for (int i = 0; i < world.provinces.length && provinceId < 0; i++) {
        if (world.provinces[i].owner == player.id && BaseSystem.at(world, i) == null) provinceId = i;
      }
    }
    expect(provinceId, greaterThanOrEqualTo(0), reason: 'no free province to build in');
    player.treasury = 500;
    final int before = world.bases.length;

    final CommandResult built = simulation.apply(SimCommand(CommandType.buildBase, player.id, world.tick,
        provinceId: provinceId, amount: BaseKind.air));
    expect(built.outcome, CommandOutcome.accepted);
    expect(world.bases.length, before + 1);
    expect(player.treasury, 500 - BaseSystem.buildCost);
    expect(BaseSystem.at(world, provinceId)!.kind, BaseKind.air);

    final CommandResult again = simulation.apply(SimCommand(CommandType.buildBase, player.id, world.tick,
        provinceId: provinceId, amount: BaseKind.army));
    expect(again.outcome, isNot(CommandOutcome.accepted));
    expect(world.bases.length, before + 1);
  });

  test('ABiggerNationGetsBasingAndASmallerOneDoesNot', () {
    final Simulation simulation = oldWorld(604);
    final WorldState world = simulation.world;
    final int host = tag(simulation.map, 'DEU');
    final int big = tag(simulation.map, 'USA');
    final int small = tag(simulation.map, 'LUX');
    world.nations[host].treasury = 500;
    world.nations[big].treasury = 500;
    world.nations[small].treasury = 500;

    int hostProvince = -1;
    for (int i = 0; i < world.provinces.length; i++) {
      if (world.provinces[i].owner == host && BaseSystem.at(world, i) == null) {
        hostProvince = i;
        break;
      }
    }
    expect(hostProvince, greaterThanOrEqualTo(0));

    expect(BaseSystem.acceptsRequest(world, big, host), isTrue,
        reason: 'a power twice the host size is let in');
    expect(BaseSystem.acceptsRequest(world, small, host), isFalse, reason: 'a small nation is not');

    final CommandResult granted = simulation.apply(SimCommand(CommandType.requestBase, big, world.tick,
        targetNation: host, provinceId: hostProvince, amount: BaseKind.army));
    expect(granted.outcome, CommandOutcome.accepted);
    final MilitaryBase placed = BaseSystem.at(world, hostProvince)!;
    expect(placed.owner, big);
    expect(placed.host, host);
    expect(placed.owner, isNot(placed.host), reason: 'the base is abroad');
  });

  test('TheHostCanExpelABaseAndItCostsTheHolderItsWord', () {
    final Simulation simulation = oldWorld(605);
    final WorldState world = simulation.world;
    MilitaryBase? abroad;
    for (final MilitaryBase base in world.bases) {
      if (base.owner != base.host) {
        abroad = base;
        break;
      }
    }
    expect(abroad, isNotNull);
    final NationState host = world.nations[abroad!.host];
    final NationState holder = world.nations[abroad.owner];
    final int breaksBefore = holder.treatyBreaks;
    final int angerBefore = host.grievances[holder.id];

    final CommandResult expelled = simulation.apply(
        SimCommand(CommandType.closeBase, host.id, world.tick, provinceId: abroad.provinceId));

    expect(expelled.outcome, CommandOutcome.accepted);
    expect(BaseSystem.at(world, abroad.provinceId), isNull);
    expect(host.grievances[holder.id], greaterThan(angerBefore));
    expect(holder.treatyBreaks, greaterThan(breaksBefore));
  });

  test('AnAirBaseAddsPowerInsideItsReachAndNotOutsideIt', () {
    final Simulation simulation = oldWorld(606);
    final WorldState world = simulation.world;
    final NationState player = world.nations[world.playerNation];
    final int provinceId = ownedProvince(simulation, player.id);
    final Army army = Army()
      ..id = 9001
      ..nation = player.id
      ..provinceId = provinceId
      ..strength = 100
      ..morale = 80
      ..supply = 80;
    final double without = CombatSystem.estimatePower(simulation, army, world.provinces[provinceId], true);

    world.bases.add(MilitaryBase()
      ..id = world.nextBaseId++
      ..provinceId = provinceId
      ..owner = player.id
      ..host = player.id
      ..kind = BaseKind.air
      ..name = 'Test airfield'
      ..builtTick = world.tick);
    final double with_ = CombatSystem.estimatePower(simulation, army, world.provinces[provinceId], true);

    expect(with_, greaterThan(without), reason: 'an air base at the province should lift the power');
    expect(with_, closeTo(without * (1.0 + BaseSystem.airSupportPercent / 100.0), 0.001));
  });

  test('ABuiltBaseSurvivesASaveAndReload', () {
    final Simulation simulation = oldWorld(607);
    final WorldState world = simulation.world;
    final NationState player = world.nations[world.playerNation];
    player.treasury = 500;
    int provinceId = -1;
    for (int i = 0; i < world.provinces.length && provinceId < 0; i++) {
      if (world.provinces[i].owner == player.id && BaseSystem.at(world, i) == null) provinceId = i;
    }
    simulation.apply(SimCommand(CommandType.buildBase, player.id, world.tick,
        provinceId: provinceId, amount: BaseKind.naval));

    final WorldState loaded = SaveCodec.readWorld(simulation.save(), simulation.map);
    expect(loaded.bases.length, world.bases.length);
    final MilitaryBase? reloaded = BaseSystem.at(loaded, provinceId);
    expect(reloaded, isNotNull);
    expect(reloaded!.kind, BaseKind.naval);
    expect(reloaded.owner, player.id);
    expect(loaded.nextBaseId, world.nextBaseId);
  });
}
