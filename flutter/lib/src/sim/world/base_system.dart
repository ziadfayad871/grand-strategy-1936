// Port of src/GrandStrategy.Sim/World/MilitaryBase.cs (MilitaryBase state is in sim_model.dart).
import '../../map/province_map.dart';
import '../commands.dart';
import '../sim_events.dart';
import '../sim_model.dart';
import '../simulation.dart';

class BaseKind {
  static const int army = 1;
  static const int naval = 2;
  static const int air = 3;

  static bool isValid(int kind) => kind >= army && kind <= air;

  static String name(int kind) {
    if (kind == naval) return 'Naval base';
    if (kind == air) return 'Air base';
    return 'Army base';
  }
}

class BaseSystem {
  static const int buildCost = 60;
  static const int requestCost = 40;
  static const int expelAnger = 25;
  static const int airSupportHops = 4;
  static const int airSupportPercent = 10;
  static const int navalReachLinks = 8;
  static const int navalSeedDistance = 2;

  static MilitaryBase? find(WorldState world, int baseId) {
    for (int i = 0; i < world.bases.length; i++) {
      if (world.bases[i].id == baseId) return world.bases[i];
    }
    return null;
  }

  static MilitaryBase? at(WorldState world, int provinceId) {
    for (int i = 0; i < world.bases.length; i++) {
      if (world.bases[i].provinceId == provinceId) return world.bases[i];
    }
    return null;
  }

  static bool has(WorldState world, int provinceId, int owner) {
    final MilitaryBase? b = at(world, provinceId);
    return b != null && b.owner == owner;
  }

  static int count(WorldState world, int owner, int kind) {
    int n = 0;
    for (int i = 0; i < world.bases.length; i++) {
      if (world.bases[i].owner == owner && world.bases[i].kind == kind) n++;
    }
    return n;
  }

  static List<MilitaryBase> of(WorldState world, int owner) {
    final List<MilitaryBase> result = [];
    for (int i = 0; i < world.bases.length; i++) {
      if (world.bases[i].owner == owner) result.add(world.bases[i]);
    }
    return result;
  }

  static bool canBuildOn(WorldState world, int nation, int provinceId) {
    if (provinceId < 0 || provinceId >= world.provinces.length) return false;
    final ProvinceState province = world.provinces[provinceId];
    if (province.controller != nation) return false;
    if (province.owner == nation) return true;
    final NationState? owner = world.nation(province.owner);
    return owner != null && owner.overlord == nation;
  }

  static CommandResult build(Simulation simulation, SimCommand command, int actor) {
    final WorldState world = simulation.world;
    final NationState? nation = world.nation(actor);
    if (nation == null) return CommandResult(CommandOutcome.rejectedInvalidActor, command);
    if (!BaseKind.isValid(command.amount)) return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
    if (!canBuildOn(world, actor, command.provinceId)) return CommandResult(CommandOutcome.rejectedNotAllowed, command);
    if (at(world, command.provinceId) != null) return CommandResult(CommandOutcome.rejectedNotAllowed, command);
    if (nation.treasury < buildCost) return CommandResult(CommandOutcome.rejectedInsufficientFunds, command);

    nation.treasury -= buildCost;
    final MilitaryBase built = _add(world, command.provinceId, actor, world.provinces[command.provinceId].owner,
        command.amount & 0xFF, null, world.tick);
    world.events.append(SimEvent(world.tick, EventType.baseBuilt, actor, built.host, command.provinceId, -1,
        built.id, -1, Visibility.publicAll));
    return CommandResult(CommandOutcome.accepted, command);
  }

  static CommandResult request(Simulation simulation, SimCommand command, int actor) {
    final WorldState world = simulation.world;
    final NationState? asker = world.nation(actor);
    final NationState? host = world.nation(command.targetNation);
    if (asker == null) return CommandResult(CommandOutcome.rejectedInvalidActor, command);
    if (host == null || host.id == actor) return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
    if (!BaseKind.isValid(command.amount)) return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
    if (command.provinceId < 0 || command.provinceId >= world.provinces.length) {
      return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
    }
    if (world.provinces[command.provinceId].owner != host.id) {
      return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
    }
    if (at(world, command.provinceId) != null) return CommandResult(CommandOutcome.rejectedNotAllowed, command);
    if (asker.treasury < requestCost) return CommandResult(CommandOutcome.rejectedInsufficientFunds, command);
    if (asker.isAtWarWith(host.id)) return CommandResult(CommandOutcome.rejectedNotAllowed, command);

    asker.treasury -= requestCost;
    final bool granted = acceptsRequest(world, actor, host.id);
    world.events.append(SimEvent(world.tick, EventType.baseRequested, actor, host.id, command.provinceId, -1,
        granted ? 1 : 0, -1, Visibility.publicAll));
    if (!granted) return CommandResult(CommandOutcome.rejectedNotAllowed, command);

    final MilitaryBase grantedBase = _add(world, command.provinceId, actor, host.id, command.amount & 0xFF, null, world.tick);
    grantedBase.granted = true;
    world.events.append(SimEvent(world.tick, EventType.baseBuilt, actor, host.id, command.provinceId, -1,
        grantedBase.id, -1, Visibility.publicAll));
    return CommandResult(CommandOutcome.accepted, command);
  }

  static bool acceptsRequest(WorldState world, int asker, int host) {
    final NationState? askerState = world.nation(asker);
    final NationState? hostState = world.nation(host);
    if (askerState == null || hostState == null) return false;
    if (askerState.isAtWarWith(host)) return false;
    if (askerState.isAlliedWith(host)) return true;
    if (hostState.overlord == asker) return true;
    if (hostState.overlord != 255) return false;
    return militaryPower(world, asker) >= 2 * militaryPower(world, host);
  }

  static int militaryPower(WorldState world, int nation) {
    int power = 0;
    for (int i = 0; i < world.provinces.length; i++) {
      if (world.provinces[i].owner == nation) power += 2;
    }
    for (int i = 0; i < world.armies.length; i++) {
      if (world.armies[i].nation == nation) {
        power += (world.armies[i].strength > 0 ? world.armies[i].strength : 0) ~/ 50;
      }
    }
    return power;
  }

  static CommandResult close(Simulation simulation, SimCommand command, int actor) {
    final WorldState world = simulation.world;
    if (world.nation(actor) == null) return CommandResult(CommandOutcome.rejectedInvalidActor, command);
    final MilitaryBase? target = command.provinceId >= 0 ? at(world, command.provinceId) : find(world, command.amount);
    if (target == null) return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
    final bool ownerClosing = target.owner == actor;
    final bool hostExpelling = target.host == actor;
    if (!ownerClosing && !hostExpelling) return CommandResult(CommandOutcome.rejectedNotAllowed, command);

    world.bases.remove(target);
    if (hostExpelling && target.owner != actor) {
      final NationState? expeller = world.nation(actor);
      final NationState? holder = world.nation(target.owner);
      if (expeller != null && holder != null) {
        final int anger = expeller.grievances[holder.id] + expelAnger;
        expeller.grievances[holder.id] = anger > 255 ? 255 : anger;
        holder.reputationLoss();
      }
    }

    world.events.append(SimEvent(world.tick, EventType.baseClosed, actor, target.owner, target.provinceId, -1,
        hostExpelling && !ownerClosing ? 1 : 0, -1, Visibility.publicAll));
    return CommandResult(CommandOutcome.accepted, command);
  }

  static MilitaryBase _add(WorldState world, int provinceId, int owner, int host, int kind, String? name, int tick) {
    final MilitaryBase added = MilitaryBase()
      ..id = world.nextBaseId++
      ..provinceId = provinceId
      ..owner = owner
      ..host = host
      ..kind = kind
      ..name = (name == null || name.isEmpty) ? _defaultName(world, provinceId, kind) : name
      ..builtTick = tick;
    world.bases.add(added);
    return added;
  }

  static String _defaultName(WorldState world, int provinceId, int kind) {
    final ProvinceState? province = world.province(provinceId);
    final String place = province != null && province.nameArabic.isNotEmpty
        ? province.nameArabic
        : 'Province $provinceId';
    return '${BaseKind.name(kind)}, $place';
  }

  static double airSupportMultiplier(Simulation simulation, int nation, int provinceId) {
    final WorldState world = simulation.world;
    if (world.bases.isEmpty) return 1.0;
    for (int i = 0; i < world.bases.length; i++) {
      final MilitaryBase b = world.bases[i];
      if (b.kind != BaseKind.air || b.owner != nation) continue;
      if (hopsBetween(simulation, b.provinceId, provinceId, airSupportHops) >= 0) {
        return 1.0 + airSupportPercent / 100.0;
      }
    }
    return 1.0;
  }

  static int hopsBetween(Simulation simulation, int from, int to, int limit) {
    if (from == to) return 0;
    final WorldState world = simulation.world;
    final int count = world.provinces.length;
    final List<int> distance = List<int>.filled(count, -1);
    final List<int> queue = List<int>.filled(count, 0);
    int head = 0, tail = 0;
    queue[tail++] = from;
    distance[from] = 0;
    while (head < tail) {
      final int current = queue[head++];
      final int d = distance[current];
      if (d >= limit) continue;
      final int neighbourCount = simulation.map.neighborCount(current);
      for (int i = 0; i < neighbourCount; i++) {
        final int next = simulation.map.neighborAt(current, i);
        if (distance[next] >= 0) continue;
        distance[next] = d + 1;
        if (next == to) return d + 1;
        queue[tail++] = next;
      }
    }
    return distance[to];
  }

  static List<int> navalReach(Simulation simulation, int baseProvince, int owner) {
    final List<int> reached = [];
    final WorldState world = simulation.world;
    if (baseProvince < 0 || baseProvince >= world.provinces.length) return reached;
    final int count = world.provinces.length;
    final List<int> distance = List<int>.filled(count, -1);
    final List<int> queue = List<int>.filled(count, 0);
    int head = 0, tail = 0;
    queue[tail++] = baseProvince;
    distance[baseProvince] = 0;
    while (head < tail) {
      final int current = queue[head++];
      final int d = distance[current];
      if (d >= navalReachLinks) continue;
      final int links = simulation.sea.count(current);
      for (int i = 0; i < links; i++) {
        final int next = simulation.sea.at(current, i);
        if (distance[next] >= 0) continue;
        distance[next] = d + 1;
        queue[tail++] = next;
        if (world.provinces[next].controller == owner) reached.add(next);
      }
    }
    return reached;
  }

  static List<int> navalRange(Simulation simulation, int baseProvince) {
    final List<int> reached = [];
    final WorldState world = simulation.world;
    if (baseProvince < 0 || baseProvince >= world.provinces.length) return reached;
    final int count = world.provinces.length;
    final List<int> distance = List<int>.filled(count, -1);
    final List<int> queue = List<int>.filled(count, 0);
    int head = 0, tail = 0;
    queue[tail++] = baseProvince;
    distance[baseProvince] = 0;
    while (head < tail) {
      final int current = queue[head++];
      final int d = distance[current];
      if (d >= navalReachLinks) continue;
      final int links = simulation.sea.count(current);
      for (int i = 0; i < links; i++) {
        final int next = simulation.sea.at(current, i);
        if (distance[next] >= 0) continue;
        distance[next] = d + 1;
        queue[tail++] = next;
        reached.add(next);
      }
    }
    return reached;
  }

  static List<MilitaryBase> seed(ProvinceMap map, WorldState world) {
    final bool era1936 = map.era.isNotEmpty && map.era.contains('1936');
    final List<List<String>> table = era1936 ? _bases1936 : _bases2026;
    final List<MilitaryBase> result = [];
    for (int i = 0; i < table.length; i++) {
      final List<String> row = table[i];
      final String name = row[0];
      final double lon = double.tryParse(row[1]) ?? 0.0;
      final double lat = double.tryParse(row[2]) ?? 0.0;
      final int kind = row[3] == 'naval' ? BaseKind.naval : (row[3] == 'air' ? BaseKind.air : BaseKind.army);
      final int owner = map.findNationByTag(row[4]);
      if (owner <= 0) continue;
      final int provinceId = map.findProvinceAt(lon, lat, 2.0);
      if (provinceId < 0) continue;
      bool taken = false;
      for (int b = 0; b < result.length; b++) {
        if (result[b].provinceId == provinceId) {
          taken = true;
          break;
        }
      }
      if (taken) continue;
      final int host = world.provinces[provinceId].owner;
      if (host == 0) continue;
      result.add(MilitaryBase()
        ..id = result.length + 1
        ..provinceId = provinceId
        ..owner = owner & 0xFF
        ..host = host
        ..kind = kind
        ..name = name
        ..builtTick = 0
        ..granted = host != owner);
    }
    return result;
  }

  static const List<List<String>> _bases1936 = [
    ['Suez Canal', '32.55', '29.97', 'naval', 'GBR'],
    ['RAF Habbaniyah', '43.57', '33.37', 'air', 'GBR'],
    ['Singapore Naval Base', '103.83', '1.30', 'naval', 'GBR'],
    ['Bizerte', '9.87', '37.29', 'naval', 'FRA'],
    ['Mers-el-Kebir', '-0.65', '35.73', 'naval', 'FRA'],
    ['Beirut', '35.50', '33.89', 'army', 'FRA'],
    ['Tripoli', '13.19', '32.90', 'army', 'ITA'],
    ['Kwantung Leased Territory', '121.60', '38.80', 'army', 'JAP'],
    ['Yokosuka', '139.67', '35.29', 'naval', 'JAP'],
    ['Sevastopol', '33.52', '44.61', 'naval', 'SUN'],
    ['Panama Canal Zone', '-79.60', '9.15', 'army', 'USA'],
    ['Guantanamo Bay', '-75.15', '19.90', 'naval', 'USA'],
    ['Pearl Harbor', '-157.95', '21.35', 'naval', 'USA'],
  ];

  static const List<List<String>> _bases2026 = [
    ['Ramstein', '7.60', '49.44', 'air', 'USA'],
    ['Naval Station Rota', '-6.35', '36.62', 'naval', 'USA'],
    ['Yokosuka', '139.67', '35.29', 'naval', 'USA'],
    ['Camp Humphreys', '127.03', '36.96', 'army', 'USA'],
    ['Guantanamo Bay', '-75.15', '19.90', 'naval', 'USA'],
    ['Incirlik', '35.42', '37.00', 'air', 'USA'],
    ['Camp Lemonnier', '43.15', '11.55', 'army', 'USA'],
    ['Al Udeid', '51.32', '25.12', 'air', 'USA'],
    ['Pearl Harbor', '-157.95', '21.35', 'naval', 'USA'],
    ['Tartus', '35.87', '34.90', 'naval', 'RUS'],
    ['Hmeimim', '35.95', '35.40', 'air', 'RUS'],
    ['Kant', '74.85', '42.85', 'air', 'RUS'],
    ['Gyumri', '43.85', '40.79', 'army', 'RUS'],
    ['Sevastopol', '33.52', '44.61', 'naval', 'RUS'],
    ['RAF Akrotiri', '32.99', '34.59', 'air', 'GBR'],
    ['Gibraltar', '-5.35', '36.14', 'naval', 'GBR'],
    ['Chinese Support Base, Djibouti', '43.13', '11.60', 'naval', 'CHN'],
    ['French Base, Djibouti', '43.14', '11.58', 'air', 'FRA'],
    ['Sigonella', '14.92', '37.40', 'air', 'ITA'],
  ];
}
