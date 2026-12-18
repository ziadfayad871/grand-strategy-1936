// The Dart side of the UI contract: the same 141 verbs, the same payload shapes,
// as src/GrandStrategy.Presentation/GameBridge.cs. Screens ask here and render the
// answer; nothing in the UI computes a game number of its own.
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import '../core/game_time.dart';
import '../map/province_definition.dart';
import '../map/map_format.dart';
import '../map/province_map.dart';
import '../sim/commands.dart';
import '../sim/diplomacy/espionage_system.dart';
import '../sim/military/stance_system.dart';
import '../sim/narrative/arabic_text.dart';
import '../sim/sim_model.dart';
import '../sim/sim_systems/economy_system.dart';
import '../sim/simulation.dart';
import '../sim/simulation_config.dart';
import '../sim/economy/buildings.dart';
import '../sim/world/base_system.dart';
import '../sim/world/cheats.dart';
import '../sim/world/difficulty.dart';
import '../sim/world/government.dart';
import '../sim/world/ministry.dart';
import '../sim/world/nuclear.dart';
import '../sim/world/subject.dart';
import '../sim/world_factory.dart';
import 'bridge_support.dart';

typedef Json = Map<String, dynamic>;

class GameBridge {
  GameBridge(Uint8List mapBytes)
      : _mapBytes = mapBytes,
        _map = MapFormat.read(mapBytes);

  Uint8List _mapBytes;
  ProvinceMap _map;
  final SimulationConfig _config = SimulationConfig();
  Simulation? _sim;
  Uint8List? _lastSave;
  String _lastMessage = '';

  String get era => _map.era;
  ProvinceMap get map => _map;
  Simulation? get simulation => _sim;
  Uint8List? get lastSave => _lastSave;

  /// Switches the scenario the bridge plays. The simulation is rebuilt on the
  /// next newgame, so a half-played campaign cannot cross into another map.
  void useMap(Uint8List mapBytes) {
    if (mapBytes.isEmpty) return;
    if (mapBytes.length == _mapBytes.length) {
      bool same = true;
      for (int i = 0; i < mapBytes.length; i++) {
        if (mapBytes[i] != _mapBytes[i]) {
          same = false;
          break;
        }
      }
      if (same) return;
    }
    _mapBytes = mapBytes;
    _map = MapFormat.read(mapBytes);
    _sim = null;
    _lastSave = null;
  }

  // ------------------------------------------------------------------ dispatch

  String call(String method, String argsJson) {
    final Json args = _parseArgs(argsJson);
    switch (method.trim().toLowerCase()) {
      case 'boot':
        return _json(boot());
      case 'newgame':
        return _json(newGame(_str(args, 'tag'), _bool(args, 'cheats'), _int(args, 'difficulty', 1)));
      case 'setcheats':
        return _json(setCheats(_bool(args, 'on')));
      case 'difficulty':
        return _json(difficultyRows());
      case 'state':
        return _json(stateResponse());
      case 'tick':
        return _json(tick(_int(args, 'ticks', 1)));
      case 'speed':
        return _json(setSpeed(_int(args, 'speed', 2)));
      case 'pause':
        return _json(setPaused(true));
      case 'resume':
        return _json(setPaused(false));
      case 'map':
        return _json(mapPayload());
      case 'save':
        return _json(saveGame());
      case 'load':
        return _json(loadGame(args['data'] as String?));
      case 'setreserve':
        return _json(setReserve(_int(args, 'amount', 60)));
      case 'selectprovince':
        return _json(provincePanel(_int(args, 'id', -1)));
      case 'provinces':
        return _json(provincesPayload());
      case 'armies':
        return _json(armiesPayload());
      default:
        final Json? command = _commandVerb(method.trim().toLowerCase(), args);
        if (command != null) return _json(command);
        return _json(_notPorted(method));
    }
  }

  /// The verbs this bridge answers. Kept beside the dispatch above so the
  /// coverage of the C# contract can be counted instead of guessed.
  static const List<String> allVerbs = <String>[
    'boot', 'newgame', 'setcheats', 'difficulty', 'state', 'tick', 'speed', 'pause', 'resume',
    'selectprovince', 'countrypanel', 'relations', 'propaganda', 'demand', 'embassy', 'closeembassy',
    'mediate', 'election', 'selectarmy', 'movepreview', 'move', 'stop', 'pace', 'roads', 'cyber',
    'factions', 'covert', 'setstance', 'recruit', 'recruitquote', 'war', 'claim', 'truce', 'warscreen',
    'coalition', 'focus', 'startfocus', 'sanction', 'liftsanction', 'tradepact', 'courtcase', 'suppress',
    'unrest', 'split', 'peace', 'alliance', 'spy', 'assigngeneral', 'tax', 'government', 'minister',
    'build', 'selecttoggle', 'clearselection', 'selectset', 'alliancescreen', 'organizations', 'debts',
    'lend', 'imfloan', 'buildbase', 'requestbase', 'closebase', 'bases', 'fleets', 'air', 'research',
    'armies', 'provinces', 'startresearch', 'buildair', 'airmission', 'disbandair', 'buildfleet',
    'movefleet', 'fleetmission', 'disbandfleet', 'invite', 'aid', 'batchbuild', 'fort', 'automation',
    'reserve', 'merge', 'disband', 'acceptpeace', 'acceptalliance', 'breaktreaty', 'tribute', 'rebels',
    'submit', 'fundnuclear', 'tanks', 'planes', 'nukestrike', 'acceptsubmission', 'refusepeace', 'cheat',
    'peacetribute', 'peacecede', 'refusesubmission', 'why', 'politics', 'press', 'bank', 'resources',
    'water', 'customs', 'editor', 'society', 'characters', 'industry', 'infrastructure', 'card',
    'answercard', 'convert', 'gift', 'spend', 'setowner', 'setstats', 'tariff', 'interest', 'addresspress',
    'muzzlepress', 'diplomacy', 'catchup', 'book', 'frontadd', 'frontactivate', 'frontclear', 'timeline',
    'log', 'score', 'perf', 'memory', 'save', 'load', 'map', 'setreserve',
  ];

  // ------------------------------------------------------------------ setup

  Json boot() {
    final List<int> counts = _map.countProvincesPerNation();
    final List<Json> nations = <Json>[];
    for (int i = 0; i < _map.nations.length; i++) {
      final NationDefinition nation = _map.nations[i];
      if (nation.id >= counts.length || counts[nation.id] == 0) continue;
      nations.add(<String, dynamic>{
        'tag': nation.tag,
        'name': nation.name,
        'nameArabic': nation.nameArabic,
        'color': _color(nation),
        'provinces': counts[nation.id],
      });
    }
    nations.sort((Json a, Json b) => (b['provinces'] as int).compareTo(a['provinces'] as int));
    return <String, dynamic>{
      'ok': true,
      'kind': 'boot',
      'era': _map.era,
      'year': '${GameTime.startYear}',
      'nations': nations,
    };
  }

  Json difficultyRows() {
    final List<Json> rows = <Json>[];
    for (int level = 0; level < Difficulty.count; level++) {
      rows.add(<String, dynamic>{
        'level': level,
        'name': Difficulty.name(level),
        'playerIncome': Difficulty.playerIncome(level),
        'aiIncome': Difficulty.aiIncome(level),
        'aiAggression': Difficulty.aiAggression(level),
        'playerManpower': Difficulty.playerManpower(level),
      });
    }
    return <String, dynamic>{'ok': true, 'kind': 'difficulty', 'levels': rows, 'count': Difficulty.count};
  }

  Json setCheats(bool on) {
    final Simulation? sim = _sim;
    if (sim == null) return _error('no game running');
    sim.world.cheatsEnabled = on;
    final Json payload = statePayload();
    payload['message'] = on ? 'Cheats on. The console is open.' : 'Cheats off. The console is locked.';
    return payload;
  }

  Json newGame(String tag, bool cheats, int difficulty) {
    final int nation = _nationByTag(tag);
    if (nation <= 0) return _error('no such nation: $tag');
    int seed = 1936;
    final int? year = int.tryParse(_map.era.trim());
    if (year != null) seed = year;
    final Simulation sim = Simulation.createNew(_map, seed, _config, nation);
    sim.world.paused = true;
    sim.world.cheatsEnabled = cheats;
    sim.world.difficultyLevel = (difficulty >= 0 && difficulty < Difficulty.count) ? difficulty : Difficulty.normal;
    _sim = sim;
    return stateResponse();
  }

  Json stateResponse() {
    if (_sim == null) return _error('no game running');
    return <String, dynamic>{'ok': true, 'kind': 'state', 'state': statePayload()};
  }

  Json mapPayload() => <String, dynamic>{
        'ok': true,
        'kind': 'map',
        'era': _map.era,
        'base64': base64Encode(_mapBytes),
      };

  // ------------------------------------------------------------------ state

  Json statePayload() {
    final Simulation sim = _sim!;
    final WorldState world = sim.world;
    final NationState? player = world.nation(world.playerNation);

    final List<int> counts = List<int>.filled(_map.nations.length, 0);
    for (final ProvinceState province in world.provinces) {
      if (province.owner >= 0 && province.owner < counts.length) counts[province.owner]++;
    }

    final Uint8List owners = Uint8List(world.provinces.length);
    final Uint8List controllers = Uint8List(world.provinces.length);
    for (int i = 0; i < world.provinces.length; i++) {
      owners[i] = world.provinces[i].owner & 0xFF;
      controllers[i] = world.provinces[i].controller & 0xFF;
    }

    final List<Json> bases = <Json>[];
    for (final MilitaryBase site in world.bases) {
      final NationState? holder = world.nation(site.owner);
      final NationState? host = world.nation(site.host);
      bases.add(<String, dynamic>{
        'province': site.provinceId,
        'kind': site.kind,
        'kindName': BaseKind.name(site.kind),
        'tag': holder?.tag ?? '',
        'hostTag': host?.tag ?? '',
        'mine': site.owner == world.playerNation,
        'granted': site.granted,
        'reach': _reachOf(site),
      });
    }

    final List<Json> armies = <Json>[];
    int foreign = 0;
    for (final Army army in world.armies) {
      final bool mine = army.nation == world.playerNation;
      final bool onOurGround = army.provinceId >= 0 &&
          army.provinceId < world.provinces.length &&
          world.provinces[army.provinceId].owner == world.playerNation;
      if (!mine && !onOurGround) {
        foreign++;
        continue;
      }
      final NationState? owner = world.nation(army.nation);
      final List<double>? position = BridgeSupport.positionOf(sim, army);
      armies.add(<String, dynamic>{
        'lon': position == null ? 0.0 : BridgeSupport.round4(position[0]),
        'lat': position == null ? 0.0 : BridgeSupport.round4(position[1]),
        'tanks': army.tanks,
        'planes': army.planes,
        'id': army.id,
        'nation': army.nation,
        'tag': owner?.tag ?? '',
        'province': army.provinceId,
        'strength': army.strength,
        'fuel': army.fuel,
        'morale': army.morale,
        'moveTarget': army.moveTarget,
        'progress': army.moveProgress,
        'mine': mine,
        'stance': army.stance,
        'stanceArabic': StanceSystem.nameArabic(army.stance),
        'useRoads': army.useRoads,
        'equipmentArabic': _equipmentArabic(army),
        'typeArabic': _armyTypeArabic(army),
      });
    }

    final List<String> atWar = <String>[];
    final List<String> allies = <String>[];
    if (player != null) {
      for (final int other in player.atWarWith) {
        final NationState? nation = world.nation(other);
        if (nation != null) atWar.add(nation.tag);
      }
      for (final int other in player.allies) {
        final NationState? nation = world.nation(other);
        if (nation != null) allies.add(nation.tag);
      }
    }

    final List<Json> relations = <Json>[];
    if (player != null) {
      final Set<int> seen = <int>{};
      for (int i = 0; i < world.provinces.length; i++) {
        final ProvinceState province = world.provinces[i];
        if (province.owner != player.id) continue;
        for (final int neighbour in _map.neighbors(i)) {
          final int other = world.provinces[neighbour].owner;
          if (other != player.id && other > 0) seen.add(other);
        }
      }
      seen.addAll(player.atWarWith);
      seen.addAll(player.allies);
      for (final int otherId in seen) {
        final NationState? other = world.nation(otherId);
        if (other == null) continue;
        relations.add(<String, dynamic>{
          'tag': other.tag,
          'name': other.name,
          'nameArabic': other.nameArabic,
          'provinces': otherId < counts.length ? counts[otherId] : 0,
          'grievance': otherId < other.grievances.length ? other.grievances[otherId] : 0,
          'ourGrievance': player.id < player.grievances.length ? player.grievances[player.id] : 0,
          'atWar': player.isAtWarWith(otherId),
          'ally': player.isAlliedWith(otherId),
          'stability': other.stability,
        });
      }
    }

    final GameDate date = GameTime.dateAt(world.tick);
    return <String, dynamic>{
      'tick': world.tick,
      'date': ArabicText.dateAt(world.tick),
      'isoDate': BridgeSupport.formatIso(date),
      'year': date.year,
      'running': !world.paused,
      'paused': world.paused,
      'speed': world.speed,
      'owners': base64Encode(owners),
      'controllers': base64Encode(controllers),
      'armies': armies,
      'bases': bases,
      'foreignArmies': foreign,
      'atWar': atWar,
      'allies': allies,
      'relations': relations,
      'selection': selectionPayload(world),
      'cheatsEnabled': world.cheatsEnabled,
      'difficulty': world.difficultyLevel,
      'difficultyName': Difficulty.name(world.difficultyLevel),
      'cheats': cheatRows(world),
      'player': player == null ? null : _playerPayload(world, player, counts),
      'message': _lastMessage,
    };
  }

  Json _playerPayload(WorldState world, NationState player, List<int> counts) {
    final (double income, double upkeep, int manpower) = EconomySystem.projected(_sim!, player.id);
    return <String, dynamic>{
      'tag': player.tag,
      'name': player.name,
      'nameArabic': player.nameArabic,
      'treasury': player.treasury,
      'spyCost': EspionageSystem.missionCost,
      'frontTiles': player.frontTiles,
      'frontActive': player.frontActive,
      'frontCovered': BridgeSupport.frontCovered(world, player),
      'manpower': player.manpower,
      'provinces': player.id < counts.length ? counts[player.id] : 0,
      'stability': player.stability,
      'exhaustion': player.warExhaustion,
      'reputation': double.parse(player.reputationScore().toStringAsFixed(2)),
      'defeated': player.isDefeated,
      'food': player.food,
      'water': player.water,
      'goods': player.goods,
      'weapons': player.weapons,
      'autoBuild': player.autoBuild,
      'autoArmy': player.autoArmy,
      'autoBuildReserve': player.autoBuildReserve,
      'rates': <String, dynamic>{
        'period': 'monthly',
        'periodShort': '/mo',
        'treasury': (income - upkeep).round(),
        'manpower': manpower,
      },
      'government': player.government,
      'governmentName': Governments.nameOf(player.government),
      'governmentCost': Governments.changeCost,
      'governments': governmentChoices(),
      'ministers': ministerRows(player),
      'ministerCost': Ministries.appointCost,
      'stateReligion': ReligionSlot.nameArabic[player.stateReligion],
      'alliance': alliancePayload(world, player),
      'nuclear': nuclearPayload(world, player),
      'demand': demandPayload(world, player),
      'peaceOffer': peaceOfferPayload(world, player),
    };
  }

  List<Json> ministerRows(NationState player) {
    final List<Json> rows = <Json>[];
    for (int i = 0; i < Ministries.count; i++) {
      final Minister minister = player.ministers[i];
      rows.add(<String, dynamic>{
        'portfolio': i,
        'name': Ministries.nameOf(i),
        'competence': minister.competence,
        'loyalty': minister.loyalty,
        'explain': Ministries.explain(i),
      });
    }
    return rows;
  }

  List<Json> governmentChoices() {
    final List<Json> rows = <Json>[];
    for (int i = 0; i < Governments.count; i++) {
      rows.add(<String, dynamic>{
        'kind': i,
        'name': Governments.nameOf(i),
        'nameArabic': Governments.nameArabicOf(i),
        'explain': Governments.explain(i),
        'cost': Governments.changeCost,
        'stabilityHit': Governments.changeStabilityHit,
      });
    }
    return rows;
  }

  List<Json> cheatRows(WorldState world) {
    final int underConstruction = _provincesUnderConstruction(world);
    final List<Json> rows = <Json>[];
    for (int cheat = 1; cheat <= Cheats.count; cheat++) {
      rows.add(<String, dynamic>{
        'which': cheat,
        'label': Cheats.nameOf(cheat),
        'labelArabic': Cheats.nameArabicOf(cheat),
        'hint': Cheats.hintOf(cheat),
        'hintArabic': Cheats.hintArabicOf(cheat),
        'max': cheat == Cheats.money ? Cheats.maxMoney : (cheat == Cheats.manpower ? Cheats.maxManpower : 100),
        'options': cheat == Cheats.finishBuilds
            ? math.max(underConstruction, _provincesHeld(world))
            : 0,
      });
    }
    return rows;
  }

  Json selectionPayload(WorldState world) => <String, dynamic>{
        'province': world.selectedProvince,
        'provinces': world.selectedProvinces,
        'count': world.selectedProvinces.length,
      };

  Json? alliancePayload(WorldState world, NationState player) {
    final Alliance? bloc = world.allianceOf(player.id);
    if (bloc == null) return null;
    final List<String> others = <String>[];
    for (final int member in bloc.members) {
      final NationState? nation = world.nation(member);
      if (nation == null || nation.id == player.id) continue;
      others.add(nation.name);
    }
    return <String, dynamic>{
      'name': bloc.nameArabic,
      'emblem': bloc.emblem,
      'emblemTag': bloc.leadTag.isEmpty ? _strongestMemberTag(world, bloc) : bloc.leadTag,
      'members': others.length,
      'names': others,
      'note': 'If someone attacks a member, the rest of the alliance joins the war — and you cannot declare war on your own member',
    };
  }

  Json? peaceOfferPayload(WorldState world, NationState player) {
    if (player.pendingPeaceFrom == Subjects.noOverlord) return null;
    final NationState? offerer = world.nation(player.pendingPeaceFrom);
    if (offerer == null) return null;
    return <String, dynamic>{
      'tag': offerer.tag,
      'nameArabic': offerer.nameArabic,
      'terms': 'White peace: The war stops and everyone keeps their land',
      'daysLeft': player.peaceExpiresTick > 0
          ? math.max(0, (player.peaceExpiresTick - world.tick) ~/ 24)
          : -1,
    };
  }

  Json? demandPayload(WorldState world, NationState player) {
    if (player.pendingDemandFrom == Subjects.noOverlord) return null;
    final NationState? demander = world.nation(player.pendingDemandFrom);
    if (demander == null) return null;
    return <String, dynamic>{
      'tag': demander.tag,
      'nameArabic': demander.nameArabic,
      'provinces': world.countControlledBy(demander.id),
      'terms': 'You become their subject and they stop the war',
      'daysLeft': player.demandExpiresTick > 0
          ? math.max(0, (player.demandExpiresTick - world.tick) ~/ 24)
          : -1,
      'cost': 'If you refuse: their anger rises by 60 and your stability falls by 5',
    };
  }

  Json nuclearPayload(WorldState world, NationState player) {
    final (bool met, String why) = Nuclear.prerequisiteMet(world, player);
    String? reason = met ? null : why;
    final bool canFund = reason == null && player.treasury >= Nuclear.fundCost;
    if (reason == null && player.treasury < Nuclear.fundCost) reason = 'Treasury is short: needs 60';
    return <String, dynamic>{
      'progress': player.nuclearProgress,
      'readyAt': Nuclear.readyAt,
      'hasWarhead': player.hasWarhead,
      'cost': Nuclear.fundCost,
      'perStep': Nuclear.progressPerFunding,
      'factories': Nuclear.factoriesHeld(world, player.id),
      'requiredFactories': Nuclear.requiredFactories,
      'canFund': canFund,
      'hint': canFund ? 'One step: +8 with nobody knowing' : (reason ?? ''),
      'effect': Nuclear.effectArabic,
    };
  }

  // ------------------------------------------------------------------ clock

  Json tick(int ticks) {
    final Simulation? sim = _sim;
    if (sim == null) return _error('no game running');
    int count = ticks;
    if (count < 1) count = 1;
    if (count > 240) count = 240;
    sim.world.paused = false;
    final int simulated = sim.advanceTo(sim.world.tick + count, true);
    final Json response = stateResponse();
    (response['state'] as Json)['simulated'] = simulated;
    return response;
  }

  Json setSpeed(int speed) {
    final Simulation? sim = _sim;
    if (sim == null) return _error('no game running');
    sim.world.speed = speed < 1 ? 1 : (speed > 5 ? 5 : speed);
    return stateResponse();
  }

  Json setPaused(bool paused) {
    final Simulation? sim = _sim;
    if (sim == null) return _error('no game running');
    sim.world.paused = paused;
    return stateResponse();
  }

  Json saveGame() {
    final Simulation? sim = _sim;
    if (sim == null) return _error('no game running');
    _lastSave = sim.save();
    return <String, dynamic>{
      'ok': true,
      'kind': 'save',
      'bytes': _lastSave!.length,
      'base64': base64Encode(_lastSave!),
      'isoDate': BridgeSupport.formatIso(GameTime.dateAt(sim.world.tick)),
    };
  }

  Json loadGame(String? data) {
    if (data == null || data.isEmpty) return _error('no save data');
    final Uint8List bytes = base64Decode(data);
    try {
      _sim = Simulation.load(bytes, _map, _config);
      return stateResponse();
    } catch (error) {
      return _error('could not load that save: $error');
    }
  }

  // ------------------------------------------------------------------ commands

  Json command(int type,
      {int targetNation = 0,
      int provinceId = -1,
      int armyId = -1,
      int amount = 0,
      int textId = 0}) {
    final Simulation? sim = _sim;
    if (sim == null) return _error('no game running');
    final SimCommand order = SimCommand(type, sim.world.playerNation, sim.world.tick,
        targetNation: math.max(0, targetNation),
        provinceId: provinceId,
        armyId: armyId,
        amount: amount,
        textId: textId);
    final CommandResult result = sim.apply(order);
    _lastMessage = result.outcome == CommandOutcome.accepted ? '' : BridgeSupport.outcomeText(result.outcome);
    final Json response = stateResponse();
    response['accepted'] = result.outcome == CommandOutcome.accepted;
    response['outcome'] = result.outcome;
    response['message'] = _lastMessage;
    return response;
  }

  Json setReserve(int amount) {
    final Simulation? sim = _sim;
    if (sim == null) return _error('no game running');
    final NationState? player = sim.world.nation(sim.world.playerNation);
    if (player == null) return _error('no player');
    player.autoBuildReserve = math.max(0, math.min(2000, amount));
    final Json response = stateResponse();
    response['accepted'] = true;
    response['message'] = '';
    return response;
  }

  // ------------------------------------------------------------------ small payloads

  Json provincesPayload() {
    final Simulation? sim = _sim;
    if (sim == null) return _error('no game running');
    final WorldState world = sim.world;
    final List<Json> rows = <Json>[];
    for (final ProvinceState province in world.provinces) {
      rows.add(<String, dynamic>{
        'id': province.id,
        'name': province.name,
        'nameArabic': province.nameArabic,
        'owner': province.owner,
        'controller': province.controller,
      });
    }
    return <String, dynamic>{'ok': true, 'kind': 'provinces', 'count': rows.length, 'provinces': rows};
  }

  Json armiesPayload() {
    final Simulation? sim = _sim;
    if (sim == null) return _error('no game running');
    final WorldState world = sim.world;
    final List<Json> rows = <Json>[];
    for (final Army army in world.armies) {
      if (army.nation != world.playerNation) continue;
      rows.add(<String, dynamic>{
        'id': army.id,
        'province': army.provinceId,
        'strength': army.strength,
        'morale': army.morale,
        'fuel': army.fuel,
        'moveTarget': army.moveTarget,
        'stance': army.stance,
      });
    }
    return <String, dynamic>{'ok': true, 'kind': 'armies', 'armies': rows};
  }

  /// The province card. Ported verb by verb from ProvincePanel in GameBridge.cs.
  Json provincePanel(int provinceId) {
    final Simulation? sim = _sim;
    if (sim == null) return _error('no game running');
    final WorldState world = sim.world;
    if (provinceId < 0 || provinceId >= world.provinces.length) return _error('no such province');
    final ProvinceState province = world.provinces[provinceId];
    final NationState? owner = world.nation(province.owner);
    final NationState? controller = world.nation(province.controller);
    final List<Json> religions = <Json>[];
    int total = 0;
    for (int i = 0; i < province.religion.length; i++) {
      total += province.religion[i];
    }
    for (int i = 0; i < province.religion.length; i++) {
      if (province.religion[i] <= 0) continue;
      religions.add(<String, dynamic>{
        'name': ReligionSlot.nameArabic[i],
        'percent': total == 0 ? 0 : province.religion[i] * 100 ~/ total,
      });
    }
    return <String, dynamic>{
      'ok': true,
      'kind': 'province',
      'province': province.id,
      'title': province.nameArabic.isEmpty ? province.name : province.nameArabic,
      'name': province.name,
      'ownerTag': owner?.tag ?? '',
      'ownerName': owner?.nameArabic ?? '',
      'controllerTag': controller?.tag ?? '',
      'occupied': province.isOccupied,
      'capital': province.isCapital,
      'building': _buildingLabel(province.building),
      'buildProgress': province.buildProgress,
      'population': province.population,
      'wealth': province.wealth,
      'unrest': province.unrest,
      'supply': province.supplyLevel,
      'supplyInfo': _supplyWords(province.supplyLevel),
      'food': province.food,
      'water': province.water,
      'goods': province.goods,
      'weapons': province.weapons,
      'literacy': province.literacy,
      'health': province.health,
      'fortification': province.fortification,
      'religion': religions,
      'religionLine': BridgeSupport.religionLine(province),
      'selectionCount': world.selectedProvinces.length,
      'inSelection': world.selectedProvinces.contains(province.id),
      'actions': <Json>[],
      'build': <Json>[],
    };
  }

  // ------------------------------------------------------------------ command verbs

  /// Every verb that is one order: the same argument mapping as the C# switch, so
  /// a screen asks the same question it asked the WebView bridge.
  Json? _commandVerb(String method, Json args) {
    int tag() => _nationByTag(_str(args, 'tag'));
    switch (method) {
      case 'relations':
        return command(CommandType.improveRelations, targetNation: tag());
      case 'propaganda':
        return command(CommandType.propaganda, targetNation: tag());
      case 'demand':
        return command(CommandType.demandSubmission, targetNation: tag(), amount: _int(args, 'kind', SubjectKind.vassal));
      case 'embassy':
        return command(CommandType.openEmbassy, targetNation: tag());
      case 'closeembassy':
        return command(CommandType.closeEmbassy, targetNation: tag());
      case 'mediate':
        return command(CommandType.mediate, targetNation: tag(), amount: _int(args, 'by', 0));
      case 'election':
        return command(CommandType.callElection);
      case 'move':
        return command(CommandType.moveArmy,
            provinceId: _int(args, 'province', -1), armyId: _int(args, 'army', -1));
      case 'stop':
        return command(CommandType.stopArmy, armyId: _int(args, 'army', -1));
      case 'pace':
        return command(CommandType.setPace, armyId: _int(args, 'army', -1), amount: _int(args, 'fast', 0));
      case 'roads':
        return command(CommandType.setRoads, armyId: _int(args, 'army', -1), amount: _int(args, 'on', 1));
      case 'cyber':
        return command(CommandType.cyberAttack, targetNation: tag(), textId: _int(args, 'kind', 0));
      case 'setstance':
        return command(CommandType.setStance, armyId: _int(args, 'army', -1), amount: _int(args, 'stance', 0));
      case 'recruit':
        return command(CommandType.recruitArmy,
            provinceId: _int(args, 'province', -1),
            amount: _int(args, 'strength', 0),
            textId: _int(args, 'general', 0));
      case 'war':
        return command(CommandType.declareWar,
            targetNation: tag(),
            provinceId: _int(args, 'province', -1),
            textId: _int(args, 'goal', WarGoal.conquest));
      case 'claim':
        return command(CommandType.claimProvince, provinceId: _int(args, 'province', -1));
      case 'truce':
        return command(CommandType.offerPeace, targetNation: tag(), amount: 0);
      case 'startfocus':
        return command(CommandType.startFocus, textId: _int(args, 'focus', 0));
      case 'sanction':
        return command(CommandType.imposeSanctions, targetNation: tag());
      case 'liftsanction':
        return command(CommandType.liftSanctions, targetNation: tag());
      case 'tradepact':
        return command(CommandType.signTradePact, targetNation: tag());
      case 'courtcase':
        return command(CommandType.fileCourtCase, targetNation: tag());
      case 'suppress':
        return command(CommandType.suppressUnrest, provinceId: _int(args, 'province', -1));
      case 'split':
        return command(CommandType.splitArmy, armyId: _int(args, 'army', -1), amount: _int(args, 'share', 50));
      case 'peace':
        return command(CommandType.offerPeace, targetNation: tag());
      case 'alliance':
        return command(CommandType.proposeAlliance, targetNation: tag());
      case 'spy':
        return command(CommandType.runSpyMission, targetNation: tag(), textId: _int(args, 'mission', 0));
      case 'assigngeneral':
        return command(CommandType.assignGeneral,
            armyId: _int(args, 'army', -1), textId: _int(args, 'general', -1));
      case 'tax':
        return command(CommandType.setTaxRate, amount: _int(args, 'rate', 40));
      case 'government':
        return command(CommandType.setGovernment, amount: _int(args, 'kind', 0));
      case 'minister':
        return command(CommandType.appointMinister, amount: _int(args, 'portfolio', 0));
      case 'build':
        return command(CommandType.buildBuilding,
            provinceId: _int(args, 'province', -1), amount: _int(args, 'kind', 0));
      case 'selecttoggle':
        return command(CommandType.toggleSelectProvince, provinceId: _int(args, 'province', -1));
      case 'clearselection':
        return command(CommandType.clearSelection);
      case 'selectset':
        return selectSet(_str(args, 'ids'));
      case 'lend':
        return command(CommandType.lendToNation,
            targetNation: tag(), amount: _int(args, 'amount', 100), textId: _int(args, 'rate', 60));
      case 'imfloan':
        return command(CommandType.takeImfLoan, amount: _int(args, 'amount', 200));
      case 'buildbase':
        return command(CommandType.buildBase,
            provinceId: _int(args, 'province', -1), amount: _int(args, 'kind', 1));
      case 'requestbase':
        return _requestBase(args);
      case 'closebase':
        return command(CommandType.closeBase, provinceId: _int(args, 'province', -1));
      case 'startresearch':
        return command(CommandType.startResearch, amount: _int(args, 'tech', 0));
      case 'buildair':
        return command(CommandType.buildAirWing, provinceId: _int(args, 'province', -1));
      case 'airmission':
        return command(CommandType.setAirMission,
            armyId: _int(args, 'wing', -1), amount: _int(args, 'mission', 1));
      case 'disbandair':
        return command(CommandType.disbandAirWing, armyId: _int(args, 'wing', -1));
      case 'buildfleet':
        return command(CommandType.buildFleet, provinceId: _int(args, 'province', -1));
      case 'movefleet':
        return command(CommandType.moveFleet,
            provinceId: _int(args, 'province', -1), armyId: _int(args, 'fleet', -1));
      case 'fleetmission':
        return command(CommandType.setFleetMission,
            armyId: _int(args, 'fleet', -1), amount: _int(args, 'mission', 1));
      case 'disbandfleet':
        return command(CommandType.disbandFleet, armyId: _int(args, 'fleet', -1));
      case 'invite':
        return command(CommandType.inviteAlliance, targetNation: tag());
      case 'aid':
        return command(CommandType.aidAlly,
            targetNation: tag(), amount: _int(args, 'amount', 40), textId: _int(args, 'kind', 0));
      case 'batchbuild':
        return command(CommandType.batchBuild, amount: _int(args, 'kind', 0));
      case 'fort':
        return command(CommandType.buildFortification, provinceId: _int(args, 'province', -1));
      case 'automation':
        return command(CommandType.toggleAutomation, amount: _int(args, 'which', 1));
      case 'merge':
        return command(CommandType.mergeArmies,
            armyId: _int(args, 'army', -1), amount: _int(args, 'into', -1));
      case 'disband':
        return command(CommandType.disbandArmy, armyId: _int(args, 'army', -1));
      case 'acceptpeace':
        return command(CommandType.acceptPeace, targetNation: tag());
      case 'acceptalliance':
        return command(CommandType.acceptAlliance, targetNation: tag());
      case 'breaktreaty':
        return command(CommandType.breakTreaty, targetNation: tag());
      case 'tribute':
        return command(CommandType.offerTribute, targetNation: tag(), amount: _int(args, 'amount', 100));
      case 'rebels':
        return command(CommandType.fundRebels, targetNation: tag(), amount: _int(args, 'budget', 50));
      case 'submit':
        return command(CommandType.demandSubmission, targetNation: tag(), amount: _int(args, 'kind', 1));
      case 'fundnuclear':
        return command(CommandType.fundNuclearProgramme);
      case 'tanks':
        return command(CommandType.buyTanks, armyId: _int(args, 'army', -1));
      case 'planes':
        return command(CommandType.buyPlanes, armyId: _int(args, 'army', -1));
      case 'nukestrike':
        return command(CommandType.nuclearStrike, provinceId: _int(args, 'province', -1));
      case 'acceptsubmission':
        return command(CommandType.acceptSubmission);
      case 'refusesubmission':
        return command(CommandType.refuseSubmission);
      case 'refusepeace':
        return command(CommandType.refusePeace);
      case 'cheat':
        return cheat(_int(args, 'which', 0), _int(args, 'value', 0));
      case 'peacetribute':
        return command(CommandType.offerPeace,
            targetNation: tag(), amount: _int(args, 'amount', 100), textId: 1);
      case 'peacecede':
        return command(CommandType.offerPeace,
            targetNation: tag(), provinceId: _int(args, 'province', -1), textId: 2);
      case 'answercard':
        return command(CommandType.answerCard, amount: _int(args, 'option', 0));
      case 'convert':
        return command(CommandType.convertFactory, provinceId: _int(args, 'province', -1));
      case 'gift':
        return command(CommandType.giftCharacter,
            amount: _int(args, 'which', 1), textId: _int(args, 'id', 0));
      case 'spend':
        return command(CommandType.setSocietySpend,
            amount: _int(args, 'which', 1), textId: _int(args, 'value', 10));
      case 'setowner':
        return command(CommandType.setProvinceOwner,
            provinceId: _int(args, 'province', -1), amount: _int(args, 'nation', 0));
      case 'setstats':
        return command(CommandType.setProvinceStats,
            provinceId: _int(args, 'province', -1),
            amount: _int(args, 'wealth', 0),
            textId: _int(args, 'population', 0));
      case 'tariff':
        return command(CommandType.setTariff, amount: _int(args, 'rate', 15));
      case 'interest':
        return command(CommandType.setInterestRate, amount: _int(args, 'rate', 8));
      case 'addresspress':
        return command(CommandType.addressPress);
      case 'muzzlepress':
        return command(CommandType.muzzlePress);
      case 'buildmissile':
        return command(CommandType.buildMissile, amount: _int(args, 'kind', 1));
      case 'launchmissile':
        return command(CommandType.launchMissile, provinceId: _int(args, 'province', -1));
      case 'frontadd':
        return command(CommandType.addFrontTile, provinceId: _int(args, 'province', -1));
      case 'frontactivate':
        return command(CommandType.activateFront);
      case 'frontclear':
        return command(CommandType.clearFront);
      default:
        return null;
    }
  }

  Json _requestBase(Json args) {
    final Simulation? sim = _sim;
    if (sim == null) return _error('no game running');
    final int host = _nationByTag(_str(args, 'tag'));
    int where = _int(args, 'province', -1);
    if (where < 0 && host > 0) {
      final NationState? nation = sim.world.nation(host);
      if (nation != null) where = nation.capitalProvince;
    }
    return command(CommandType.requestBase,
        targetNation: host, provinceId: where, amount: _int(args, 'kind', 1));
  }

  /// SelectSet: a list of province ids from the card's multi-select becomes the
  /// world's selection, one command per province so every change is the engine's.
  Json selectSet(String ids) {
    final Simulation? sim = _sim;
    if (sim == null) return _error('no game running');
    command(CommandType.clearSelection);
    for (final String piece in ids.split(',')) {
      final int id = int.tryParse(piece.trim()) ?? -1;
      if (id < 0 || id >= sim.world.provinces.length) continue;
      command(CommandType.toggleSelectProvince, provinceId: id);
    }
    return stateResponse();
  }

  /// Cheat: runs the console cheat and says back, in the player's words, what it
  /// did with the number he typed.
  Json cheat(int which, int value) {
    final int before = _sim == null ? 0 : _provincesUnderConstruction(_sim!.world);
    final Json response = command(CommandType.applyCheat, amount: which, textId: value);
    if (response['accepted'] != true) return response;
    final int after = _sim == null ? 0 : _provincesUnderConstruction(_sim!.world);
    String message = '';
    switch (which) {
      case Cheats.money:
        message = 'أضفنا ${ArabicText.digits(value)} للخزانة';
        break;
      case Cheats.manpower:
        message = 'أضفنا ${ArabicText.digits(value)} جندي';
        break;
      case Cheats.stability:
        message = 'الاستقرار بقى ${ArabicText.digits(value)}';
        break;
      case Cheats.finishBuilds:
        message = before - after > 0
            ? 'خلصنا البناء في ${ArabicText.digits(before - after)} ولاية'
            : 'مفيش بناء شغال عندك دلوقتي';
        break;
    }
    _lastMessage = message;
    response['message'] = message;
    return response;
  }

  // ------------------------------------------------------------------ internals

  Json _notPorted(String method) =>
      <String, dynamic>{'ok': false, 'kind': 'error', 'message': 'not ported yet: $method'};

  Json _error(String message) => <String, dynamic>{'ok': false, 'kind': 'error', 'message': message};

  String _json(Json payload) => jsonEncode(payload);

  Json _parseArgs(String argsJson) {
    if (argsJson.trim().isEmpty) return <String, dynamic>{};
    try {
      final Object? decoded = jsonDecode(argsJson);
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (_) {
      // an unreadable argument string is the same as no arguments
    }
    return <String, dynamic>{};
  }

  String _str(Json args, String key) {
    final Object? value = args[key];
    return value is String ? value : '';
  }

  int _int(Json args, String key, int fallback) {
    final Object? value = args[key];
    if (value is int) return value;
    if (value is double) return value.round();
    if (value is String) return int.tryParse(value) ?? fallback;
    return fallback;
  }

  bool _bool(Json args, String key) {
    final Object? value = args[key];
    if (value is bool) return value;
    if (value is String) return value.toLowerCase() == 'true' || value == '1';
    if (value is num) return value != 0;
    return false;
  }

  int _nationByTag(String tag) {
    for (int i = 0; i < _map.nations.length; i++) {
      if (_map.nations[i].tag == tag) return _map.nations[i].id;
    }
    return 0;
  }

  String _color(NationDefinition nation) {
    final int rgb = (nation.red << 16) | (nation.green << 8) | nation.blue;
    return '#${(rgb & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';
  }

  List<int> _reachOf(MilitaryBase site) {
    final Simulation? sim = _sim;
    if (sim == null) return <int>[];
    if (site.kind != BaseKind.naval) return <int>[];
    return BaseSystem.navalRange(sim, site.provinceId);
  }

  String _equipmentArabic(Army army) {
    if (army.tanks > 0 && army.planes > 0) return 'دبابات وطيران';
    if (army.tanks > 0) return 'دبابات';
    if (army.planes > 0) return 'طيران';
    return 'مشاة';
  }

  String _armyTypeArabic(Army army) => army.strength >= 12 ? 'جيش ميداني' : 'فيلق';

  String _buildingLabel(int building) {
    if (building == BuildingKind.none) return 'Nothing';
    return Buildings.of(building)?.nameArabic ?? 'Nothing';
  }

  String _supplyWords(int level) {
    if (level >= 80) return 'supplied';
    if (level >= 50) return 'thin';
    if (level >= 25) return 'short';
    return 'cut off';
  }

  int _provincesHeld(WorldState world) {
    int count = 0;
    for (final ProvinceState province in world.provinces) {
      if (province.controller == world.playerNation) count++;
    }
    return count;
  }

  int _provincesUnderConstruction(WorldState world) {
    int count = 0;
    for (final ProvinceState province in world.provinces) {
      if (province.controller != world.playerNation) continue;
      if (province.building == 0 || province.buildProgress >= 100) continue;
      count++;
    }
    return count;
  }

  String _strongestMemberTag(WorldState world, Alliance bloc) {
    String best = '';
    int bestProvinces = -1;
    for (final int member in bloc.members) {
      final NationState? nation = world.nation(member);
      if (nation == null) continue;
      final int held = world.countControlledBy(member);
      if (held > bestProvinces) {
        bestProvinces = held;
        best = nation.tag;
      }
    }
    return best;
  }
}
