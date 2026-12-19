// The Dart side of the UI contract: the same 141 verbs, the same payload shapes,
// as src/GrandStrategy.Presentation/GameBridge.cs. Screens ask here and render the
// answer; nothing in the UI computes a game number of its own.
import 'dart:convert';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import '../core/game_time.dart';
import '../map/province_definition.dart';
import '../map/map_format.dart';
import '../map/province_map.dart';
import '../map/sea_zones.dart';
import '../sim/commands.dart';
import '../sim/diplomacy/claims.dart';
import '../sim/politics/province_orders.dart';
import '../sim/politics/faction_system.dart';
import '../sim/diplomacy/cyber_system.dart';
import '../sim/diplomacy/diplomacy_system.dart';
import '../sim/diplomacy/espionage_system.dart';
import '../sim/diplomacy/peace_terms.dart';
import '../sim/diplomacy/war_score.dart';
import '../sim/narrative/event_prose.dart';
import '../sim/narrative/explanation_panel.dart';
import '../sim/narrative/campaign_timeline.dart';
import '../sim/narrative/decision_cards.dart';
import '../sim/narrative/campaign_book.dart';
import '../sim/world/province_memory_service.dart';
import '../sim/ai/utility_brain.dart';
import '../sim/diplomacy/ally_betrayal.dart';
import '../sim/military/navy.dart';
import '../sim/military/air_force.dart';
import '../sim/military/missiles.dart';
import '../sim/narrative/people_memory.dart';
import '../sim/military/movement_system.dart';
import '../sim/military/stance_system.dart';
import '../sim/narrative/arabic_text.dart';
import '../sim/sim_events.dart';
import '../sim/sim_model.dart';
import '../sim/economy/resources.dart';
import '../sim/economy/customs.dart';
import '../sim/sim_systems/unrest_system.dart';
import '../sim/science/research.dart';
import '../sim/economy/debt.dart';
import '../sim/world/organization_system.dart';
import '../sim/world/society.dart';
import '../sim/world/world_editor.dart';
import '../sim/economy/infrastructure.dart';
import '../sim/economy/industry.dart';
import '../sim/politics/betrayal.dart';
import '../sim/economy/water_system.dart';
import '../sim/economy/production_system.dart';
import '../sim/politics/press_system.dart';
import '../sim/politics/focus_system.dart';
import '../sim/world/focus_tree.dart';
import '../sim/sim_systems/election_system.dart';
import '../sim/world/parties.dart';
import '../sim/world_tables.dart';
import '../sim/catch_up/catch_up_runner.dart';
import '../sim/simulation.dart';
import '../sim/simulation_config.dart';
import '../sim/economy/central_bank.dart';
import '../sim/sim_systems/economy_system.dart';
import '../sim/economy/buildings.dart';
import '../sim/world/armament.dart';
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
      case 'reserve':
        return _json(setReserve(_int(args, 'amount', 60)));
      case 'selectprovince':
        return _json(provincePanel(_int(args, 'id', -1)));
      case 'countrypanel':
        return _json(countryPanel(_str(args, 'tag')));
      case 'recruitquote':
        return _json(recruitQuotePayload(_int(args, 'strength', 0)));
      case 'selectarmy':
        return _json(armyPanel(_int(args, 'id', -1)));
      case 'movepreview':
        return _json(movePreview(_int(args, 'army', -1), _int(args, 'province', -1)));
      case 'warscreen':
        return _json(warPanel());
      case 'factions':
        return _json(factionsPanel());
      case 'diplomacy':
        return _json(diplomacyPanel());
      case 'water':
        return _json(waterPanel());
      case 'resources':
        return _json(resourcesPanel());
      case 'bank':
        return _json(bankPanel());
      case 'press':
        return _json(pressPanel());
      case 'politics':
        return _json(politicsPanel());
      case 'infrastructure':
        return _json(infrastructurePanel());
      case 'industry':
        return _json(industryPanel());
      case 'characters':
        return _json(charactersPanel());
      case 'society':
        return _json(societyPanel());
      case 'editor':
        return _json(editorPanel(_int(args, 'province', -1)));
      case 'customs':
        return _json(customsPanel());
      case 'unrest':
        return _json(unrestPanel());
      case 'research':
        return _json(researchPanel());
      case 'bases':
        return _json(basesPanel(_int(args, 'province', -1)));
      case 'debts':
        return _json(debtPanel());
      case 'organizations':
        return _json(organizationPanel());
      case 'focus':
        return _json(focusPanel());
      case 'coalition':
        return _json(coalitionPanel());
      case 'why':
        return _json(whyPanel());
      case 'timeline':
        return _json(timeline(_int(args, 'category', 0), _int(args, 'before', -1)));
      case 'log':
        return _json(campaignLog(_int(args, 'limit', 40)));
      case 'air':
        return _json(airPanel(_int(args, 'province', -1)));
      case 'seazone':
        return _json(seaZonePanel(_int(args, 'zone', -1)));
      case 'fleets':
        return _json(fleetsPanel(_int(args, 'province', -1)));
      case 'card':
        return _json(cardPanel());
      case 'catchup':
        return _json(catchUp(_int(args, 'hours', 9)));
      case 'book':
        return _json(book());
      case 'score':
        return _json(score());
      case 'memory':
        return _json(memory(_int(args, 'province', -1)));
      case 'alliancescreen':
        return _json(alliancePanel());
      case 'missiles':
        return _json(missilesPanel());
      case 'memory-people':
        return _json(peopleMemoryPanel());
      case 'perf':
        return _json(perfProbe(_bool(args, 'on')));
      case 'covert':
        return _json(covertPanel(_str(args, 'tag')));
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
    'movefleet', 'fleetmission', 'disbandfleet', 'sail', 'unload', 'seazone', 'invite', 'aid', 'batchbuild', 'fort', 'automation',
    'reserve', 'merge', 'disband', 'acceptpeace', 'acceptalliance', 'breaktreaty', 'tribute', 'rebels',
    'submit', 'fundnuclear', 'tanks', 'planes', 'nukestrike', 'acceptsubmission', 'refusepeace', 'cheat',
    'peacetribute', 'peacecede', 'refusesubmission', 'why', 'politics', 'press', 'bank', 'resources',
    'water', 'customs', 'editor', 'society', 'characters', 'industry', 'infrastructure', 'card',
    'answercard', 'convert', 'gift', 'spend', 'setowner', 'setstats', 'tariff', 'interest', 'addresspress',
    'muzzlepress', 'diplomacy', 'catchup', 'book', 'frontadd', 'frontactivate', 'frontclear', 'timeline',
    'log', 'score', 'perf', 'memory', 'save', 'load', 'map', 'setreserve',
    'festival', 'assimilate', 'investeconomy', 'investinfra', 'plunder', 'genocide',
    'abandonp', 'recruitq', 'cancelrecruit',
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

  /// One byte per province for the map modes: supply as it stands, and
  /// population scaled against the biggest province so the shading reads.
  Uint8List _supplyTiers(WorldState world) {
    final Uint8List tiers = Uint8List(world.provinces.length);
    for (int i = 0; i < world.provinces.length; i++) {
      final int supply = world.provinces[i].supplyLevel;
      tiers[i] = supply < 0 ? 0 : (supply > 100 ? 100 : supply);
    }
    return tiers;
  }

  Uint8List _populationTiers(WorldState world) {
    int most = 1;
    for (final ProvinceState province in world.provinces) {
      if (province.population > most) most = province.population;
    }
    final Uint8List tiers = Uint8List(world.provinces.length);
    for (int i = 0; i < world.provinces.length; i++) {
      tiers[i] = (world.provinces[i].population * 255 ~/ most).clamp(0, 255);
    }
    return tiers;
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

    final List<Json> seaFleets = <Json>[];
    for (final Fleet fleet in world.fleets) {
      if (fleet.seaZone < 0) continue;
      final NationState? owner = world.nation(fleet.nation);
      seaFleets.add(<String, dynamic>{
        'id': fleet.id,
        'zone': fleet.seaZone,
        'nation': fleet.nation,
        'tag': owner?.tag ?? '',
        'ships': fleet.ships,
        'mine': fleet.nation == world.playerNation,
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
      'supply': base64Encode(_supplyTiers(world)),
      'populationTier': base64Encode(_populationTiers(world)),
      'armies': armies,
      'bases': bases,
      'seaFleets': seaFleets,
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

  /// Manual turns use an isolated copy of the simulation. The live world stays
  /// unchanged until the full month is ready, unlike the capped live-clock tick.
  Future<Json> advanceMonth() async {
    final Simulation? original = _sim;
    if (original == null) return _error('no game running');
    final int from = original.world.tick;
    final Simulation resolved = await _resolveMonth(original);
    if (!identical(_sim, original)) return _error('campaign changed');
    _sim = resolved;
    GameTime.useEra(_map.era);
    final Json response = stateResponse();
    final Json state = response['state'] as Json;
    state['simulated'] = GameTime.ticksPerMonth;
    state['monthReport'] = _monthReport(resolved, from);
    return response;
  }

  /// What the month did to the player, in the words the record uses. Only the
  /// events the player could see become lines.
  List<Json> _monthReport(Simulation sim, int fromTick) {
    final List<Json> rows = <Json>[];
    for (final DigestLine line in EventProse.digest(
        sim.world, fromTick, sim.world.tick, sim.world.playerNation, 6)) {
      rows.add(<String, dynamic>{
        'text': line.text,
        'kind': line.kind,
        'province': line.provinceId,
      });
    }
    return rows;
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
    if (result.affectedArmyId >= 0) response['affectedArmyId'] = result.affectedArmyId;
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
      // the map labels are Latin, so the card names the province the way the
      // map does; the Arabic name rides underneath when it says something else
      'title': province.name,
      'titleArabic': province.nameArabic == province.name ? '' : province.nameArabic,
      'name': province.name,
      'ownerTag': owner?.tag ?? '',
      'ownerName': owner?.nameArabic ?? '',
      'controllerTag': controller?.tag ?? '',
      'occupied': province.isOccupied,
      'capital': province.isCapital,
      'building': _buildingLabel(province.building),
      'underConstruction': province.building != BuildingKind.none && province.buildProgress < 100,
      'buildProgress': province.buildProgress,
      'population': province.population,
      'wealth': province.wealth,
      'unrest': province.unrest,
      'supply': province.supplyLevel,
      'supplyInfo': _supplyWords(province.supplyLevel),
      'food': province.food,
      'water': province.water,
      'goods': province.goods,
      'goodsForecast': _goodsForecast(sim, province, controller),
      'weapons': province.weapons,
      'literacy': province.literacy,
      'health': province.health,
      'fortification': province.fortification,
      'religion': religions,
      'religionLine': BridgeSupport.religionLine(province),
      'selectionCount': world.selectedProvinces.length,
      'inSelection': world.selectedProvinces.contains(province.id),
      'isCore': ProvinceOrders.isCore(province, world.playerNation),
      'coreTag': _tagOf(world, province.claimedBy),
      'ownerCores': ProvinceOrders.coresOf(world, province.owner),
      'recruitOrder': _recruitOrderJson(sim, province),
      'decrees': _decreeJson(sim, province),
      'actions': <Json>[],
      'build': <Json>[],
    };
  }


  String _tagOf(WorldState world, int nationId) {
    if (nationId == 255) return '';
    final NationState? nation = world.nation(nationId);
    return nation?.tag ?? '';
  }

  Json? _recruitOrderJson(Simulation sim, ProvinceState province) {
    final RecruitOrder? order =
        ProvinceOrders.orderAt(sim.world, province.id, sim.world.playerNation);
    if (order == null) return null;
    return <String, dynamic>{
      'target': order.target,
      'ready': order.ready,
      'perTurn': order.perTurn,
      'turnsLeft': order.turnsLeft,
      'moveTo': order.moveTo,
      'cost': ProvinceOrders.recruitCost(sim, order.target),
    };
  }

  /// The decrees the province card can offer, each with its price and whether
  /// it can be given now, so the screen only renders what the engine allowed.
  List<Json> _decreeJson(Simulation sim, ProvinceState province) {
    final NationState? player = sim.world.nation(sim.world.playerNation);
    if (player == null) return <Json>[];
    final bool mine = province.controller == player.id;
    final bool occupied = mine && province.owner != player.id;
    final int festivalCost = ProvinceOrders.festivalCost(province);
    final int assimilateCost = ProvinceOrders.assimilateCost(province);
    final int investCost = ProvinceOrders.investCost(province);
    final bool canAssimilate = mine && province.claimedBy != player.id;
    final bool canInvestSupply = mine && province.supplyLevel < ProvinceOrders.maxSupplyLevel;
    return <Json>[
      <String, dynamic>{
        'id': 'festival',
        'cost': festivalCost,
        'enabled': mine && player.treasury >= festivalCost,
        'effect': -ProvinceOrders.festivalUnrest,
      },
      <String, dynamic>{
        'id': 'assimilate',
        'cost': assimilateCost,
        'enabled': canAssimilate && player.treasury >= assimilateCost,
        'effect': ProvinceOrders.assimilateUnrest,
      },
      <String, dynamic>{
        'id': 'investEconomy',
        'cost': investCost,
        'enabled': mine && player.treasury >= investCost,
        'effect': 15 + province.population ~/ 5000,
      },
      <String, dynamic>{
        'id': 'investInfrastructure',
        'cost': investCost,
        'enabled': canInvestSupply && player.treasury >= investCost,
        'effect': 1,
      },
      <String, dynamic>{
        'id': 'plunder',
        'cost': 0,
        'enabled': occupied && province.wealth ~/ 3 >= 1,
        'effect': province.wealth ~/ 3,
      },
      <String, dynamic>{
        'id': 'genocide',
        'cost': 0,
        'enabled': occupied && province.population >= 1000,
        'effect': province.population * (100 - ProvinceOrders.genocideShare) ~/ 100,
      },
      <String, dynamic>{
        'id': 'abandon',
        'cost': 0,
        'enabled': province.owner == player.id &&
            province.controller == player.id &&
            !province.isCapital &&
            province.id != player.capitalProvince,
        'effect': 0,
      },
    ];
  }

  Json? _goodsForecast(Simulation sim, ProvinceState province, NationState? controller) {
    if (controller == null || controller.id == 0 || controller.isDefeated) return null;
    final BuildingSpec? building = Buildings.of(province.building);
    final List<ResourceLine> resources = Resources.compute(sim.world, controller);
    final int goods = ProductionSystem.goodsOutput(sim.config, province, building, resources);
    final int revenue = ProductionSystem.goodsRevenue(sim.config, goods, building?.trade ?? 0);
    final BuildingSpec factory = Buildings.of(BuildingKind.civilianFactory)!;
    final bool offerFactory = controller.id == sim.world.playerNation && building == null;
    return <String, dynamic>{
      'goods': goods,
      'revenue': revenue,
      if (offerFactory) ...<String, dynamic>{
        'factoryCost': factory.cost,
        'factoryMonths': factory.months,
        'factoryGoodsGain': ProductionSystem.goodsOutput(sim.config, province, factory, resources) - goods,
        'canAffordFactory': controller.treasury >= factory.cost,
      },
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
        return command(CommandType.offerPeace, targetNation: tag(), amount: PeaceTerm.truce);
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
      case 'festival':
        return command(CommandType.festival, provinceId: _int(args, 'province', -1));
      case 'assimilate':
        return command(CommandType.assimilate, provinceId: _int(args, 'province', -1));
      case 'investeconomy':
        return command(CommandType.investEconomy, provinceId: _int(args, 'province', -1));
      case 'investinfra':
        return command(CommandType.investInfrastructure, provinceId: _int(args, 'province', -1));
      case 'plunder':
        return command(CommandType.plunder, provinceId: _int(args, 'province', -1));
      case 'genocide':
        return command(CommandType.genocide, provinceId: _int(args, 'province', -1));
      case 'abandonp':
        return command(CommandType.abandonProvince, provinceId: _int(args, 'province', -1));
      case 'recruitq':
        return command(CommandType.recruitQueue,
            provinceId: _int(args, 'province', -1),
            amount: _int(args, 'strength', 0),
            textId: _int(args, 'moveTo', -1) + 1);
      case 'cancelrecruit':
        return command(CommandType.cancelRecruit, provinceId: _int(args, 'province', -1));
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
      case 'sail':
        return command(CommandType.sailFleet,
            armyId: _int(args, 'fleet', -1), amount: _int(args, 'zone', -1));
      case 'unload':
        return command(CommandType.unloadFleet,
            armyId: _int(args, 'fleet', -1), provinceId: _int(args, 'province', -1));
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
            targetNation: tag(), amount: PeaceTerm.tribute, textId: _int(args, 'amount', 100));
      case 'peacecede':
        return command(CommandType.offerPeace,
            targetNation: tag(), provinceId: _int(args, 'province', -1), amount: PeaceTerm.cedeProvince);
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

  // ------------------------------------------------------------------ panels

  /// RecruitQuotePayload: the bill for one recruitment order, before it is given.
  Json recruitQuotePayload(int strength) {
    final Simulation? sim = _sim;
    if (sim == null) return _error('no game running');
    final int asked = strength > 0 ? strength : _config.startingArmyStrength;
    final (int treasury, int manpower) = Simulation.recruitQuote(_config, asked);
    final NationState? player = sim.world.nation(sim.world.playerNation);
    return <String, dynamic>{
      'ok': true,
      'kind': 'recruitquote',
      'strength': asked,
      'max': _config.maxRecruitPerOrder,
      'treasury': treasury,
      'manpower': manpower,
      'affordable': player != null && player.treasury >= treasury && player.manpower >= manpower,
      'generals': _freeGenerals(),
    };
  }

  /// The commanders that could lead a new army: ours, and not already leading one.
  List<Json> _freeGenerals() {
    final List<Json> rows = <Json>[];
    final WorldState world = _sim!.world;
    for (final General general in world.generals) {
      if (general.nation != world.playerNation) continue;
      bool taken = false;
      for (final Army army in world.armies) {
        if (army.generalId == general.id) taken = true;
      }
      if (taken) continue;
      rows.add(<String, dynamic>{
        'id': general.id,
        'name': general.nameKey,
        'skill': general.skill,
        'loyalty': general.loyalty,
      });
    }
    return rows;
  }

  /// CountryPanel: what another nation is, what it can do to you, and every
  /// action with the words and the reason it is greyed out.
  Json countryPanel(String tag) {
    final Simulation? sim = _sim;
    if (sim == null) return _error('no game running');
    final WorldState world = sim.world;
    final int id = _nationByTag(tag);
    final NationState? other = id < 0 ? null : world.nation(id);
    final NationState? player = world.nation(world.playerNation);
    if (other == null || player == null) return _error('no such nation');

    final int relation = world.relation(player.id, other.id);
    final bool atWar = player.isAtWarWith(other.id);
    final bool allied = player.allies.contains(other.id);
    final int myProvinces = world.countControlledBy(player.id);
    final int theirProvinces = world.countControlledBy(other.id);
    final List<Json> actions = <Json>[];

    actions.add(_actionRow('relations', 'حسّن العلاقات',
        'العلاقة +${ArabicText.digits(DiplomacySystem.improveRelationsGain)}',
        DiplomacySystem.improveRelationsCost, relation < 100,
        relation >= 100 ? 'العلاقة في أقصاها' : null,
        player.treasury >= DiplomacySystem.improveRelationsCost, DiplomacySystem.improveRelationsCost));
    actions.add(_actionRow('propaganda', 'دعاية ضدهم',
        'استقرارهم −${ArabicText.digits(DiplomacySystem.propagandaStabilityLoss)}، العلاقة −${ArabicText.digits(DiplomacySystem.propagandaRelationLoss)}',
        DiplomacySystem.propagandaCost, !atWar, atWar ? 'إحنا في حرب معاهم' : null,
        player.treasury >= DiplomacySystem.propagandaCost, DiplomacySystem.propagandaCost));
    actions.add(_actionRow('tradepact', 'اتفاق تجاري', 'فتح التجارة بين البلدين', 40, !atWar,
        atWar ? 'إحنا في حرب معاهم' : null, player.treasury >= 40, 40));
    actions.add(_actionRow('alliance', 'حلف دفاعي', 'يدخلون معك في حلف', 0,
        !atWar && !allied && relation >= 40,
        atWar
            ? 'إحنا في حرب معاهم'
            : allied
                ? 'إحنا حلفاء بالفعل'
                : relation < 40
                    ? 'العلاقة أقل من 40'
                    : null,
        true, 0));
    final bool strongEnough = myProvinces >= theirProvinces * 2;
    actions.add(_actionRow('demand', 'اطلب ضم أو تبعية', 'يتبعونا لو إحنا أقوى منهم', Subjects.demandCost,
        !atWar && strongEnough,
        atWar
            ? 'إحنا في حرب معاهم'
            : strongEnough
                ? null
                : 'لازم ولاياتنا ضعف ولاياتهم',
        player.treasury >= Subjects.demandCost, Subjects.demandCost));

    final Embassy? embassy = DiplomacySystem.find(world, player.id, other.id);
    if (embassy != null) {
      actions.add(_actionRow('closeembassy', 'اقفل السفارة',
          'العلاقة −${ArabicText.digits(DiplomacySystem.embassyClosingLoss)}', 0, true, null, true, 0));
    } else {
      actions.add(_actionRow(
          'embassy',
          'افتح سفارة',
          'العلاقة +${ArabicText.digits(DiplomacySystem.embassyOpeningGain)}، وبعدها +'
              '${ArabicText.digits(DiplomacySystem.embassyMonthlyDrift)} كل شهر',
          DiplomacySystem.embassyCost,
          !atWar && relation > -60,
          atWar
              ? 'إحنا في حرب معاهم'
              : relation <= -60
                  ? 'العلاقة متوترة أوي لسفارة'
                  : null,
          player.treasury >= DiplomacySystem.embassyCost,
          DiplomacySystem.embassyCost));
    }

    NationState? mediator;
    for (final Embassy post in world.embassies) {
      if (post.owner != player.id || post.host == other.id) continue;
      final NationState? candidate = world.nation(post.host);
      if (candidate == null || candidate.isDefeated) continue;
      if (candidate.isAtWarWith(other.id) || player.isAtWarWith(candidate.id)) continue;
      if (world.relation(candidate.id, other.id) < 0) continue;
      mediator = candidate;
      break;
    }
    actions.add(_actionRow(
        'mediate',
        'اطلب وساطة',
        mediator != null
            ? 'وساطة ${mediator.nameArabic.isNotEmpty ? mediator.nameArabic : mediator.name} · '
                'العلاقة +${ArabicText.digits(DiplomacySystem.mediationGain)}'
            : 'محتاج سفارة في بلد تالت',
        DiplomacySystem.mediationCost,
        mediator != null,
        mediator == null ? 'افتح سفارة في بلد تاني الأول' : null,
        player.treasury >= DiplomacySystem.mediationCost,
        DiplomacySystem.mediationCost));

    final int baseHere = other.capitalProvince;
    final bool baseFree = baseHere >= 0 && BaseSystem.at(world, baseHere) == null;
    final bool baseWanted = baseFree && BaseSystem.acceptsRequest(world, player.id, other.id);
    final String? baseWhy = atWar
        ? 'إحنا في حرب معاهم'
        : !baseFree
            ? 'فيه قاعدة على المحافظة دي بالفعل'
            : allied
                ? null
                : other.overlord == player.id
                    ? null
                    : 'مش هيوافقوا: لازم حلف معاهم، أو تبعية، أو جيشنا ضعف جيشهم';
    actions.add(_actionRow('requestbase', 'اطلب قاعدة عسكرية', 'قاعدة في عاصمتهم: تموين ومدى أطول',
        BaseSystem.requestCost, baseWanted && !atWar, baseWhy,
        player.treasury >= BaseSystem.requestCost, BaseSystem.requestCost));
    actions.add(_actionRow('war', 'أعلن الحرب', 'حرب مفتوحة', 0, !atWar, atWar ? 'إحنا في حرب معاهم' : null, true, 0));

    return <String, dynamic>{
      'ok': true,
      'kind': 'country',
      'tag': other.tag,
      'name': other.name,
      'nameArabic': other.nameArabic.isNotEmpty ? other.nameArabic : other.name,
      'relation': relation,
      'relationLabel': _relationLabel(relation),
      'provinces': theirProvinces,
      'cores': ProvinceOrders.coresOf(world, other.id),
      'mine': myProvinces,
      'atWar': atWar,
      'allied': allied,
      'stability': other.stability,
      'power': <String, dynamic>{
        'army': _armyStrength(world, other.id),
        'treasury': other.treasury,
        'allies': other.allies.length,
        'bloc': world.allianceOf(other.id)?.nameArabic ?? '',
        'exhaustion': other.warExhaustion,
        'provinces': theirProvinces,
      },
      'stance': _lastStance(world, player.id, other.id),
      'mediator': mediator?.id ?? 0,
      'actions': actions,
      'state': statePayload(),
    };
  }

  /// The men a nation has under arms: the first number a country card leads with.
  int _armyStrength(WorldState world, int nation) {
    int strength = 0;
    for (final Army army in world.armies) {
      if (army.nation == nation) strength += army.strength;
    }
    return strength;
  }

  /// The last thing that happened between the two of us, in the book's words.
  Json _lastStance(WorldState world, int mine, int theirs) {
    final List<SimEvent> events =
        world.events.between(math.max(0, world.tick - 24 * 30 * 24), world.tick);
    for (int i = events.length - 1; i >= 0; i--) {
      final SimEvent evt = events[i];
      final bool between =
          (evt.actor == theirs && evt.target == mine) || (evt.actor == mine && evt.target == theirs);
      if (!between) continue;
      final String text = EventProse.line(world, evt) ?? '';
      if (text.isEmpty) continue;
      return <String, dynamic>{
        'text': text,
        'when': ArabicText.dateAt(evt.tick),
        'type': '${evt.type}',
      };
    }
    return <String, dynamic>{'text': '', 'when': '', 'type': ''};
  }

  /// One country-level action, with the words the card shows and the reason it is
  /// greyed out.
  Json _actionRow(String verb, String label, String effect, int cost, bool enabled, String? reason,
      bool affordable, int price) {
    String? why = reason;
    if (why == null && !affordable) why = 'الخزانة مش مكفية: محتاج ${ArabicText.digits(price)}';
    return <String, dynamic>{
      'verb': verb,
      'label': label,
      'effect': effect,
      'cost': cost,
      'enabled': enabled && affordable,
      'reason': why ?? '',
    };
  }

  String _relationLabel(int relation) {
    if (relation >= 75) return 'حلفاء';
    if (relation >= 40) return 'ودّ';
    if (relation >= 10) return 'محايدة';
    if (relation >= -40) return 'فاترة';
    if (relation >= -75) return 'معادية';
    return 'أعداء';
  }

  // ------------------------------------------------------------------ army and movement

  /// ArmyPanel: the unit card, with the lines the bar prints and the orders it can
  /// give right now.
  Json armyPanel(int armyId) {
    final Simulation? sim = _sim;
    if (sim == null) return _error('no game running');
    final WorldState world = sim.world;
    final Army? army = _armyById(world, armyId);
    if (army == null) return _error('no such army');
    final NationState? owner = world.nation(army.nation);
    final ProvinceDefinition? at =
        army.provinceId >= 0 ? _map.provinces[army.provinceId] : null;
    final String atName = at == null ? '?' : (at.name.isNotEmpty ? at.name : at.nameArabic);
    final List<String> lines = <String>[
      'Strength ${ArabicText.digits(army.strength)} k',
      'Tanks ${ArabicText.digits(army.tanks)} · Planes ${ArabicText.digits(army.planes)} · '
          'Strength multiplier ×${army.equipmentMultiplier.toStringAsFixed(2)}',
      'Morale ${ArabicText.digits(army.morale)}/100   ·   Supply ${ArabicText.digits(army.supply)}/100'
          '   ·   الوقود ${ArabicText.digits(army.fuel)}/${ArabicText.digits(Army.fuelCapacity)}',
      'At $atName',
      army.isMoving && army.moveTarget >= 0 && army.moveTarget < _map.provinces.length
          ? 'Moving to ${_map.provinces[army.moveTarget].name} · ${ArabicText.digits(army.moveProgress)}%'
          : 'Standing still',
    ];
    return <String, dynamic>{
      'ok': true,
      'kind': 'army',
      'panel': <String, dynamic>{
        'army': army.id,
        'title': 'Army ${owner?.name ?? ''}',
        'ownerTag': owner?.tag ?? '',
        'lines': lines,
        'mine': army.nation == world.playerNation,
        'equipmentArabic': _equipmentArabic(army),
        'typeArabic': _armyTypeArabic(army),
        'actions': _armyActions(world, army),
      },
    };
  }

  List<Json> _armyActions(WorldState world, Army army) {
    final NationState? player = world.nation(world.playerNation);
    final bool mine = player != null && army.nation == player.id;
    final List<Json> actions = <Json>[];
    Army? other;
    for (final Army here in world.armies) {
      if (here.provinceId != army.provinceId) continue;
      if (here.id == army.id || here.nation != army.nation) continue;
      other = here;
      break;
    }
    actions.add(<String, dynamic>{
      'verb': 'merge',
      'label': 'Merge with the other army',
      'enabled': mine && other != null,
      'hint': other == null ? 'No other army here' : 'It adds its strength to your army',
      'into': other?.id ?? -1,
    });
    actions.add(<String, dynamic>{
      'verb': 'disband',
      'label': 'Disband army',
      'enabled': mine,
      'hint': mine ? 'The men return to the population' : 'Not your army',
    });
    if (player != null) {
      final bool industry = Armament.hasMilitaryIndustry(world, player.id);
      final bool tankFull = army.tanks >= Armament.maxTanks;
      final bool planeFull = army.planes >= Armament.maxPlanes;
      String tankHint = 'Not your army';
      String planeHint = 'Not your army';
      if (mine) {
        tankHint = !industry
            ? 'Needs a military factory in one of your provinces'
            : tankFull
                ? 'Maximum tanks in one army'
                : player.treasury < Armament.tankCost
                    ? 'Treasury is short: needs ${ArabicText.digits(Armament.tankCost)}'
                    : Armament.explain(true);
        planeHint = !industry
            ? 'Needs a military factory in one of your provinces'
            : planeFull
                ? 'Maximum planes in one army'
                : player.treasury < Armament.planeCost
                    ? 'Treasury is short: needs ${ArabicText.digits(Armament.planeCost)}'
                    : Armament.explain(false);
      }
      actions.add(<String, dynamic>{
        'verb': 'tanks',
        'label': 'Buy a tank',
        'enabled': mine && industry && !tankFull && player.treasury >= Armament.tankCost,
        'hint': tankHint,
      });
      actions.add(<String, dynamic>{
        'verb': 'planes',
        'label': 'Buy a plane',
        'enabled': mine && industry && !planeFull && player.treasury >= Armament.planeCost,
        'hint': planeHint,
      });
    }
    return actions;
  }

  /// MovePreview: the route the engine would actually walk, hop by hop, with the
  /// hours, the kilometres and the fuel it costs.
  Json movePreview(int armyId, int provinceId) {
    final Simulation? sim = _sim;
    if (sim == null) return _error('no game running');
    final WorldState world = sim.world;
    final Army? army = _armyById(world, armyId);
    if (army == null) return _error('no such army');
    final NationState? owner = world.nation(army.nation);
    final ProvinceState? to = provinceId >= 0 && provinceId < world.provinces.length
        ? world.provinces[provinceId]
        : null;
    final int ticksPerProvince = math.max(1, _config.baseMoveTicksPerProvince);

    final List<int> path = <int>[];
    int cursor = army.provinceId;
    bool found = false;
    for (int guard = 0; guard < 400; guard++) {
      final int hop = MovementSystem.nextHopToward(sim, army.nation, cursor, provinceId, 4000);
      if (hop < 0) break;
      path.add(hop);
      cursor = hop;
      if (hop == provinceId) {
        found = true;
        break;
      }
    }

    double km = 0;
    if (to != null && found) {
      int previous = army.provinceId;
      for (final int stop in path) {
        km += _distanceKm(_map.provinces[previous], _map.provinces[stop]);
        previous = stop;
      }
    }

    final List<Json> stops = <Json>[];
    for (final int stopId in path) {
      final ProvinceState stop = world.provinces[stopId];
      stops.add(<String, dynamic>{
        'id': stopId,
        'name': stop.name,
        'lon': _map.provinces[stopId].centerLon,
        'lat': _map.provinces[stopId].centerLat,
        'building': _buildingLabel(stop.building),
        'roads': Buildings.movementBonus(stop.building) > 0,
      });
    }

    final int hours = path.length * ticksPerProvince;
    final List<double>? position = BridgeSupport.positionOf(sim, army);
    return <String, dynamic>{
      'ok': true,
      'kind': 'movepreview',
      'unit': <String, dynamic>{
        'lon': position == null ? 0.0 : BridgeSupport.round4(position[0]),
        'lat': position == null ? 0.0 : BridgeSupport.round4(position[1]),
        'id': army.id,
        'tag': owner?.tag ?? '',
        'name': owner?.name ?? 'Army',
        'nameArabic': owner?.nameArabic ?? '',
        'strength': army.strength,
        'morale': army.morale,
        'supply': army.supply,
        'tanks': army.tanks,
        'planes': army.planes,
        'equipmentArabic': _equipmentArabic(army),
        'typeArabic': _armyTypeArabic(army),
        'stance': army.stance,
        'stanceArabic': StanceSystem.nameArabic(army.stance),
        'useRoads': army.useRoads,
        'moving': army.isMoving,
        'progress': army.moveProgress,
        'fuel': army.fuel,
        'fastPace': army.fastPace,
        'fuelCapacity': Army.fuelCapacity,
        'fuelPerProvince': _config.fuelPerProvince,
        'ticksPerProvince': ticksPerProvince,
      },
      'destination': to == null
          ? null
          : <String, dynamic>{
              'id': provinceId,
              'name': to.name,
              'lon': _map.provinces[provinceId].centerLon,
              'lat': _map.provinces[provinceId].centerLat,
              'owner': world.nation(to.owner)?.name ?? 'Neutral',
            },
      'reachable': found,
      'reason': found ? '' : (to == null ? 'no destination' : 'no route to ${to.name}'),
      'route': stops,
      'hops': path.length,
      'km': double.parse(km.toStringAsFixed(1)),
      'hours': hours,
      'days': double.parse((hours / 24.0).toStringAsFixed(1)),
    };
  }

  Army? _armyById(WorldState world, int id) {
    for (final Army army in world.armies) {
      if (army.id == id) return army;
    }
    return null;
  }

  double _distanceKm(ProvinceDefinition a, ProvinceDefinition b) {
    final double lat1 = a.centerLat * math.pi / 180.0;
    final double lat2 = b.centerLat * math.pi / 180.0;
    final double dLat = lat2 - lat1;
    final double dLon = (b.centerLon - a.centerLon) * math.pi / 180.0;
    final double h = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(lat1) * math.cos(lat2) * math.sin(dLon / 2) * math.sin(dLon / 2);
    return 6371.0 * 2 * math.asin(math.min(1, math.sqrt(h)));
  }

  // ------------------------------------------------------------------ war

  /// WarPanel: every war the player is in, with the score, the ground held, the
  /// terms that could end it, and what the other side would say to each.
  Json warPanel() {
    final Simulation? sim = _sim;
    if (sim == null) return <String, dynamic>{'ok': false};
    final WorldState world = sim.world;
    final NationState? player = world.nation(world.playerNation);
    if (player == null) return <String, dynamic>{'ok': false};
    final List<Json> wars = <Json>[];
    for (final War war in world.warsOf(player.id)) {
      final int enemy = war.other(player.id);
      final NationState? other = world.nation(enemy);
      if (other == null) continue;
      final int score = WarScore.forWar(sim, war, player.id);

      final List<Json> cede = <Json>[];
      for (int p = 0; p < world.provinces.length && cede.length < 12; p++) {
        final ProvinceState province = world.provinces[p];
        if (province.owner != player.id || province.controller != player.id || province.isCapital) continue;
        cede.add(<String, dynamic>{'id': p, 'name': province.name, 'nameAr': province.nameArabic});
      }

      final int tribute = math.min(player.treasury, math.max(100, (other.treasury / 10.0).round()));
      final List<Json> terms = <Json>[
        _termRow(sim, player, other, PeaceTerm.truce, 0, -1),
        _termRow(sim, player, other, PeaceTerm.white, 0, -1),
        _termRow(sim, player, other, PeaceTerm.tribute, tribute, -1),
        _termRow(sim, player, other, PeaceTerm.cedeProvince, 0, cede.isEmpty ? -1 : cede.first['id'] as int),
      ];

      final List<Json> claimable = <Json>[];
      final List<Json> mineClaims = <Json>[];
      for (int p = 0; p < world.provinces.length; p++) {
        final ProvinceState province = world.provinces[p];
        if (province.claimedBy == player.id) {
          mineClaims.add(<String, dynamic>{'id': p, 'name': province.name, 'nameAr': province.nameArabic});
          continue;
        }
        if (claimable.length >= 8) continue;
        if (province.owner != enemy && province.controller != enemy) continue;
        final (bool can, String _) = Claims.canClaim(sim, player, province);
        if (!can) continue;
        claimable.add(<String, dynamic>{'id': p, 'name': province.name, 'nameAr': province.nameArabic});
      }

      final List<Json> heldProvinces = <Json>[];
      for (int p = 0; p < world.provinces.length && heldProvinces.length < 6; p++) {
        final ProvinceState province = world.provinces[p];
        if (province.owner != enemy || province.controller != player.id) continue;
        bool garrison = false;
        for (final Army army in world.armiesIn(province.id)) {
          if (army.nation == player.id && army.strength > 0) {
            garrison = true;
            break;
          }
        }
        heldProvinces.add(<String, dynamic>{
          'id': p,
          'name': province.name,
          'nameAr': province.nameArabic,
          'resistance': province.resistance,
          'garrison': garrison,
        });
      }

      wars.add(<String, dynamic>{
        'tag': enemy < _map.nations.length ? _map.nations[enemy].tag : '',
        'name': other.name,
        'nameAr': other.nameArabic,
        'goal': WarScore.goalArabic(war.goal),
        'score': score,
        'enemyScore': 100 - score,
        'held': WarScore.held(sim, war),
        'land': WarScore.land(world, enemy),
        'months': (world.tick - war.startTick) ~/ (24 * 30),
        'explain': WarScore.explainArabic(sim, war, player.id),
        'theirExhaustion': other.warExhaustion,
        'theirTreasury': other.treasury,
        'cede': cede,
        'terms': terms,
        'claimable': claimable,
        'myClaims': mineClaims,
        'heldProvinces': heldProvinces,
      });
    }
    return <String, dynamic>{
      'ok': true,
      'kind': 'warscreen',
      'treasury': player.treasury,
      'exhaustion': player.warExhaustion,
      'wars': wars,
    };
  }

  Json _termRow(Simulation sim, NationState player, NationState other, int term, int tribute, int provinceId) {
    final (bool accepts, int score, int demand) =
        DiplomacySystem.wouldAcceptTerms(sim, player, other, term, tribute, provinceId);
    final String id = term == PeaceTerm.truce
        ? 'truce'
        : term == PeaceTerm.white
            ? 'peace'
            : term == PeaceTerm.tribute
                ? 'peacetribute'
                : 'peacecede';
    return <String, dynamic>{
      'id': id,
      'label': PeaceTerms.nameArabic(term),
      'accepts': accepts,
      'need': demand,
      'score': score,
      'tribute': tribute,
      'province': provinceId,
      'reason': accepts ? '' : PeaceTerms.refusalArabic(sim, other, player, term),
    };
  }

  // ------------------------------------------------------------------ politics and covert war

  /// FactionsPanel: how each of the four factions feels, how much weight it
  /// carries, and whether it is close enough to turning to matter.
  Json factionsPanel() {
    final Simulation? sim = _sim;
    if (sim == null) return _error('no game running');
    final WorldState world = sim.world;
    final NationState? player = world.nation(world.playerNation);
    if (player == null) return _error('no player nation');
    FactionSystem.recompute(sim, player);
    final List<Json> rows = <Json>[];
    for (int f = 0; f < FactionSystem.count; f++) {
      final int mood = player.factionMood[f];
      final int influence = player.factionInfluence[f];
      final String state = mood >= 70
          ? 'راضية'
          : mood >= 45
              ? 'متضايقة شوية'
              : mood >= FactionSystem.revoltMood
                  ? 'غاضبة'
                  : influence >= FactionSystem.revoltInfluence
                      ? 'على وش انقلاب'
                      : 'غاضبة بس ضعيفة';
      rows.add(<String, dynamic>{
        'faction': f,
        'name': FactionSystem.nameArabic(f),
        'nameEnglish': FactionSystem.nameEnglish(f),
        'mood': mood,
        'influence': influence,
        'state': state,
        'stateEnglish': mood >= 70
            ? 'Pleased'
            : mood >= 45
                ? 'Uneasy'
                : mood >= FactionSystem.revoltMood
                    ? 'Angry'
                    : influence >= FactionSystem.revoltInfluence
                        ? 'At risk of revolt'
                        : 'Angry but weak',
        'danger': mood < FactionSystem.revoltMood && influence >= FactionSystem.revoltInfluence,
      });
    }
    return <String, dynamic>{
      'ok': true,
      'kind': 'factions',
      'rows': rows,
      'drift': FactionSystem.stabilityDrift(player),
      'stability': player.stability,
      'revoltMood': FactionSystem.revoltMood,
      'revoltInfluence': FactionSystem.revoltInfluence,
    };
  }

  /// CovertPanel: the hybrid war in one place - what each arm costs, what it does
  /// to the target, and the nations it can be pointed at.
  Json covertPanel(String tag) {
    final Simulation? sim = _sim;
    if (sim == null) return _error('no game running');
    final WorldState world = sim.world;
    final NationState? player = world.nation(world.playerNation);
    if (player == null) return _error('no player nation');

    final List<Json> targets = <Json>[];
    NationState? chosen;
    for (int n = 1; n < world.nations.length; n++) {
      final NationState? other = world.nation(n);
      if (other == null || other.id == player.id) continue;
      if (!other.isAtWarWith(player.id) && player.grievances[other.id] < 40) continue;
      targets.add(<String, dynamic>{
        'tag': other.tag,
        'name': other.nameArabic,
        'nameEnglish': other.name,
        'atWar': other.isAtWarWith(player.id),
      });
      chosen ??= other;
      if (tag.isNotEmpty && other.tag == tag) chosen = other;
    }
    if (chosen == null) {
      return <String, dynamic>{
        'ok': true,
        'kind': 'covert',
        'targets': targets,
        'rows': <Json>[],
        'note': 'مفيش دولة في حرب معاك ولا في خلاف كبير، فمفيش هدف للحرب الخفية',
      };
    }

    final List<Json> rows = <Json>[
      _covertRow('spy', 'عملاء', 'Agents', EspionageSystem.missionCost, 'بيحاولوا يثيروا اضطرابات',
          'Try to stir unrest', player.treasury >= EspionageSystem.missionCost),
      _covertRow('propaganda', 'دعاية', 'Propaganda', DiplomacySystem.propagandaCost,
          'استقرار العدو −${ArabicText.digits(DiplomacySystem.propagandaStabilityLoss)} '
              'والعلاقة −${ArabicText.digits(DiplomacySystem.propagandaRelationLoss)}',
          'Lowers stability and relations',
          !player.isAtWarWith(chosen.id) && player.treasury >= DiplomacySystem.propagandaCost),
      _covertRow('cyber-treasury', 'سايبر: الخزينة', 'Cyber: Treasury', CyberSystem.cost,
          'بتاخد لحد ${ArabicText.digits(CyberSystem.treasurySteal)} من خزينة العدو',
          'Steal up to ${CyberSystem.treasurySteal}', player.treasury >= CyberSystem.cost),
      _covertRow('cyber-stability', 'سايبر: الاستقرار', 'Cyber: Stability', CyberSystem.cost,
          'استقرار العدو −${ArabicText.digits(CyberSystem.stabilityHit)}',
          'Lower stability by up to ${CyberSystem.stabilityHit}', player.treasury >= CyberSystem.cost),
      _covertRow('cyber-exhaustion', 'سايبر: إنهاك الحرب', 'Cyber: War exhaustion', CyberSystem.cost,
          'إنهاك حرب العدو +${ArabicText.digits(CyberSystem.exhaustionHit)}',
          'Raise exhaustion by up to ${CyberSystem.exhaustionHit}', player.treasury >= CyberSystem.cost),
    ];

    return <String, dynamic>{
      'ok': true,
      'kind': 'covert',
      'targets': targets,
      'target': chosen.tag,
      'targetName': chosen.nameArabic,
      'treasury': player.treasury,
      'rows': rows,
    };
  }

  Json _covertRow(String id, String label, String labelEnglish, int cost, String effect,
          String effectEnglish, bool affordable) =>
      <String, dynamic>{
        'id': id,
        'label': label,
        'labelEnglish': labelEnglish,
        'cost': cost,
        'effect': effect,
        'effectEnglish': effectEnglish,
        'enabled': affordable,
      };

  /// DiplomacyPanel: one row per nation the player can act on, with the numbers
  /// and the actions that are legal right now.
  Json diplomacyPanel() {
    final Simulation? sim = _sim;
    if (sim == null) return _error('no game running');
    final WorldState world = sim.world;
    final NationState? player = world.nation(world.playerNation);
    if (player == null) return _error('no player');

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
    seen.addAll(world.subjectsOf(player.id));

    final List<Json> rows = <Json>[];
    final int mine = world.countControlledBy(player.id);
    for (final int otherId in seen) {
      final NationState? other = world.nation(otherId);
      if (other == null) continue;
      final bool atWar = player.isAtWarWith(otherId);
      final bool allied = player.isAlliedWith(otherId);
      final int theirs = world.countControlledBy(otherId);
      final List<Json> actions = <Json>[
        _action('acceptpeace', 'Offer white peace', atWar, atWar ? 'No money, no land' : 'Not at war'),
        _action('peacetribute', 'Offer peace with tribute', atWar && player.treasury >= 100,
            atWar ? 'They take 100 from your treasury' : 'Not at war'),
        _action('acceptalliance', 'Accept the alliance', !allied && !atWar,
            atWar
                ? 'You are at war'
                : (allied ? 'You are already allies' : 'It puts someone on your side')),
        _action('breaktreaty', 'Break the treaty', allied, allied ? 'It leaves a mark' : 'No treaty'),
        _action('tribute', 'Pay tribute', !atWar && player.treasury >= 100,
            player.treasury >= 100 ? '100 from the treasury' : 'Treasury is short'),
        _action('rebels', 'Fund the rebels', !atWar && player.treasury >= 50,
            player.treasury >= 50 ? '50 from the treasury' : 'Treasury is short'),
      ];
      final bool canSubmit = !other.isDefeated &&
          other.subject == SubjectKind.independent &&
          player.overlord == Subjects.noOverlord &&
          (atWar || mine >= theirs * 2) &&
          player.treasury >= Subjects.demandCost;
      String submitHint;
      if (other.subject != SubjectKind.independent) {
        submitHint = 'Under the protection of ${world.nation(other.overlord)?.name ?? ''}';
      } else if (player.overlord != Subjects.noOverlord) {
        submitHint = 'You are a subject yourself';
      } else if (!atWar && mine < theirs * 2) {
        submitHint = 'Win a war against it, or be twice its size';
      } else if (player.treasury < Subjects.demandCost) {
        submitHint = 'Treasury is short';
      } else {
        submitHint = '${Subjects.demandCost} from the treasury, and it fights with you';
      }
      actions.add(_action('submit', 'Make it a subject', canSubmit, submitHint));

      final Alliance? bloc = world.allianceOf(otherId);
      final Alliance? ourBloc = world.allianceOf(player.id);
      rows.add(<String, dynamic>{
        'tag': other.tag,
        'subject': other.subject,
        'subjectName': Subjects.nameArabicOf(other.subject),
        'allianceName': bloc?.nameArabic ?? '',
        'sameAlliance': ourBloc != null && ourBloc.contains(otherId),
        'overlordTag': other.overlord != Subjects.noOverlord ? (world.nation(other.overlord)?.tag ?? '') : '',
        'overlordName': other.overlord != Subjects.noOverlord ? (world.nation(other.overlord)?.name ?? '') : '',
        'name': other.name,
        'nameArabic': other.nameArabic,
        'provinces': otherId == player.id ? 0 : theirs,
        'grievance': otherId < other.grievances.length ? other.grievances[player.id] : 0,
        'ourGrievance': player.id < player.grievances.length ? player.grievances[otherId] : 0,
        'atWar': atWar,
        'ally': allied,
        'actions': actions,
      });
    }
    return <String, dynamic>{
      'ok': true,
      'kind': 'diplomacy',
      'title': 'Diplomacy',
      'rows': rows,
    };
  }

  Json _action(String verb, String label, bool enabled, String hint) => <String, dynamic>{
        'verb': verb,
        'label': label,
        'enabled': enabled,
        'hint': hint,
      };

  // ------------------------------------------------------------------ economy and home politics

  /// WaterPanel: what the country's water reaches against what it needs, the
  /// dams, and the provinces where the shortage actually bites.
  Json waterPanel() {
    final Simulation? sim = _sim;
    if (sim == null) return <String, dynamic>{'ok': false};
    final NationState? player = sim.world.nation(sim.world.playerNation);
    if (player == null) return <String, dynamic>{'ok': false};
    final WaterReport report = WaterSystem.of(sim, player);
    final List<Json> dams = <Json>[];
    for (final ProvinceState dam in report.dams) {
      dams.add(<String, dynamic>{
        'name': dam.name,
        'nameAr': dam.nameArabic,
        'finished': dam.buildProgress >= 100,
        'progress': dam.buildProgress,
      });
    }
    final List<Json> stressed = <Json>[];
    for (final ProvinceState province in report.stressed) {
      final double need = math.max(1.0, province.population / _config.peoplePerWaterUnit);
      final double supply = ProductionSystem.waterOutput(sim, province);
      stressed.add(<String, dynamic>{
        'name': province.name,
        'nameAr': province.nameArabic,
        'percent': (math.min(100.0, supply / need * 100.0)).round(),
        'population': province.population,
      });
    }
    return <String, dynamic>{
      'ok': true,
      'kind': 'water',
      'supply': report.supply.round(),
      'need': report.need.round(),
      'percent': report.percent.round(),
      'dams': dams,
      'stressed': stressed,
      'damBonus': ((ProductionSystem.damOwnBonus - 1) * 100).round(),
      'damCost': ((1 - ProductionSystem.damNeighbourCost) * 100).round(),
    };
  }

  /// ResourcesPanel: what the country digs up against what it needs.
  Json resourcesPanel() {
    final Simulation? sim = _sim;
    if (sim == null) return <String, dynamic>{'ok': false};
    final WorldState world = sim.world;
    final NationState? player = world.nation(world.playerNation);
    if (player == null) return <String, dynamic>{'ok': false};
    final List<ResourceLine> lines = Resources.compute(world, player);
    final List<Json> rows = <Json>[];
    for (int k = 0; k < Resources.kindCount; k++) {
      final int biggest = Resources.biggestProducer(world, player, k);
      rows.add(<String, dynamic>{
        'name': Resources.namesEn[k],
        'nameAr': Resources.namesAr[k],
        'output': double.parse(lines[k].output.toStringAsFixed(1)),
        'need': double.parse(lines[k].need.toStringAsFixed(1)),
        'ratio': double.parse(lines[k].ratio.toStringAsFixed(3)),
        'top': biggest >= 0 ? world.provinces[biggest].name : '',
        'topAr': biggest >= 0 ? world.provinces[biggest].nameArabic : '',
      });
    }
    double surplus = 0;
    for (int k = 0; k < Resources.kindCount; k++) {
      if (lines[k].output > lines[k].need) surplus += lines[k].output - lines[k].need;
    }
    return <String, dynamic>{
      'ok': true,
      'kind': 'resources',
      'rows': rows,
      'weapons': (Resources.weaponsMultiplier(lines) * 100).round(),
      'goods': (Resources.goodsMultiplier(lines) * 100).round(),
      'surplus': double.parse(surplus.toStringAsFixed(1)),
      'tag': player.tag,
    };
  }

  /// BankPanel: the rate, the inflation it produces, and what it does to income.
  Json bankPanel() {
    final Simulation? sim = _sim;
    if (sim == null) return <String, dynamic>{'ok': false};
    final WorldState world = sim.world;
    final NationState? player = world.nation(world.playerNation);
    if (player == null) return <String, dynamic>{'ok': false};
    final int target = CentralBank.baseInflation +
        (player.treasury < 0 ? CentralBank.deficitInflation : 0) -
        (player.interestRate - CentralBank.neutralRate);
    return <String, dynamic>{
      'ok': true,
      'kind': 'bank',
      'rate': player.interestRate,
      'neutral': CentralBank.neutralRate,
      'inflation': player.inflation,
      'incomeMultiplier': double.parse(CentralBank.incomeMultiplier(world, player.id).toStringAsFixed(3)),
      'target': math.max(0, math.min(40, target)),
      'high': CentralBank.highInflation,
      'history': player.inflationHistory,
      'treasury': player.treasury,
      'stability': player.stability,
    };
  }

  /// PressPanel: every story trending now, why it is running, and the two
  /// answers the government has.
  Json pressPanel() {
    final Simulation? sim = _sim;
    if (sim == null) return <String, dynamic>{'ok': false};
    final WorldState world = sim.world;
    final NationState? player = world.nation(world.playerNation);
    if (player == null) return <String, dynamic>{'ok': false};
    PressSystem.recompute(world, player);
    final List<PressItem> stories = PressSystem.forNation(world, player.id);
    final List<Json> rows = <Json>[];
    for (final PressItem story in stories) {
      rows.add(<String, dynamic>{
        'kind': story.kind,
        'name': PressSystem.nameArabicOf(story.kind),
        'heat': story.heat,
        'why': _pressReason(world, player, story.kind),
        'stabilityCost': PressSystem.monthlyStabilityLoss,
      });
    }
    return <String, dynamic>{
      'ok': true,
      'kind': 'press',
      'stories': rows,
      'count': rows.length,
      'addressCost': PressSystem.addressCost,
      'addressGain': PressSystem.addressStability,
      'muzzleCost': PressSystem.muzzleCost,
      'muzzleLoss': PressSystem.muzzleStability,
      'muzzles': player.pressMuzzles,
      'reputation': double.parse(player.reputationScore().toStringAsFixed(2)),
      'canAct': rows.isNotEmpty,
      'treasury': player.treasury,
    };
  }

  /// Why a story is running, in the player's words, from the numbers behind it.
  String _pressReason(WorldState world, NationState player, int kind) {
    if (kind == PressSystem.prices) return 'الضرايب ${ArabicText.digits(player.taxRate)}%';
    if (kind == PressSystem.war) return 'إجهاد الحرب ${ArabicText.digits(player.warExhaustion)}';
    if (kind == PressSystem.unrest) {
      int unrest = 0;
      int held = 0;
      for (final ProvinceState province in world.provinces) {
        if (province.controller != player.id) continue;
        unrest += province.unrest;
        held++;
      }
      return 'متوسط الاضطراب ${ArabicText.digits(held > 0 ? unrest ~/ held : 0)}';
    }
    return 'السمعة ${ArabicText.digits((player.reputationScore() * 100).round())}%';
  }

  /// PoliticsPanel: the government, the parties, the next election and what the
  /// country did lately.
  Json politicsPanel() {
    final Simulation? sim = _sim;
    if (sim == null) return <String, dynamic>{'ok': false};
    final WorldState world = sim.world;
    final NationState? player = world.nation(world.playerNation);
    if (player == null) return <String, dynamic>{'ok': false};
    final bool republic = player.government == Government.republic;
    final List<Json> parties = <Json>[];
    for (int i = 0; i < Parties.count; i++) {
      parties.add(<String, dynamic>{
        'name': Parties.nameOf(i),
        'nameArabic': Parties.nameArabicOf(i),
        'share': player.partyShare[i],
        'ruling': i == player.rulingParty,
      });
    }
    final List<Json> recent = <Json>[];
    final List<SimEvent> events = world.events.all;
    for (int i = events.length - 1; i >= 0 && recent.length < 6; i--) {
      final SimEvent evt = events[i];
      final String? text = EventProse.line(world, evt);
      if (text == null || text.isEmpty) continue;
      recent.add(<String, dynamic>{
        'text': text,
        'when': ArabicText.dateAt(evt.tick),
        'type': '${evt.type}',
      });
    }
    return <String, dynamic>{
      'ok': true,
      'kind': 'politics',
      'government': Governments.nameOf(player.government),
      'governmentArabic': Governments.nameArabicOf(player.government),
      'electionCost': ElectionSystem.turnoutCost,
      'canCallElection': republic,
      'stability': player.stability,
      'exhaustion': player.warExhaustion,
      'reputation': double.parse(player.reputationScore().toStringAsFixed(1)),
      'holdsElections': republic,
      'rulingParty': Parties.nameOf(player.rulingParty),
      'rulingPartyArabic': Parties.nameArabicOf(player.rulingParty),
      'nextElection': republic && player.nextElectionTick > 0
          ? ArabicText.dateAt(player.nextElectionTick)
          : '',
      'parties': parties,
      'recent': recent,
    };
  }

  /// InfrastructurePanel: what the roads, railways, ports and forts add up to,
  /// and the provinces where supply is thinnest.
  Json infrastructurePanel() {
    final Simulation? sim = _sim;
    if (sim == null) return <String, dynamic>{'ok': false};
    final NationState? player = sim.world.nation(sim.world.playerNation);
    if (player == null) return <String, dynamic>{'ok': false};
    final InfrastructureReport report = Infrastructure.of(sim, player);
    final BuildingSpec? road = Buildings.of(BuildingKind.roads);
    final BuildingSpec? rail = Buildings.of(BuildingKind.railway);
    final List<Json> weakest = <Json>[];
    for (final ProvinceState province in report.weakest) {
      weakest.add(<String, dynamic>{
        'name': province.name,
        'nameAr': province.nameArabic,
        'supply': province.supplyLevel,
        'population': province.population,
      });
    }
    return <String, dynamic>{
      'ok': true,
      'kind': 'infrastructure',
      'provinces': report.provinces,
      'roads': report.roads,
      'railways': report.railways,
      'ports': report.ports,
      'forts': report.forts,
      'supply': report.averageSupply,
      'march': report.averageMarch,
      'roadCost': road?.cost ?? 0,
      'railCost': rail?.cost ?? 0,
      'weakest': weakest,
    };
  }

  /// IndustryPanel: the factories, what they make, and what the armies ask.
  Json industryPanel() {
    final Simulation? sim = _sim;
    if (sim == null) return <String, dynamic>{'ok': false};
    final WorldState world = sim.world;
    final NationState? player = world.nation(world.playerNation);
    if (player == null) return <String, dynamic>{'ok': false};
    final IndustryReport report = Industry.of(sim, player);
    int candidate = -1;
    for (int p = 0; p < world.provinces.length; p++) {
      final ProvinceState province = world.provinces[p];
      if (province.controller != player.id) continue;
      if (province.building != BuildingKind.civilianFactory) continue;
      if (province.buildProgress < 100) continue;
      candidate = p;
      break;
    }
    final List<ResourceLine> resources = Resources.compute(world, player);
    final List<Json> plants = <Json>[];
    for (int p = 0; p < world.provinces.length && plants.length < 2; p++) {
      final ProvinceState province = world.provinces[p];
      if (province.controller != player.id) continue;
      if (province.building != BuildingKind.militaryIndustry) continue;
      plants.add(<String, dynamic>{
        'name': province.name,
        'nameAr': province.nameArabic,
        'weapons': province.weapons,
        'done': province.buildProgress >= 100,
      });
    }
    return <String, dynamic>{
      'ok': true,
      'kind': 'industry',
      'civilian': report.civilianFactories,
      'military': report.militaryFactories,
      'goods': report.goods,
      'demand': report.goodsDemand,
      'weapons': report.weapons,
      'steel': (report.steelRatio * 100).round(),
      'needed': report.weaponsNeeded,
      'stock': player.weapons,
      'convertCost': report.convertCost,
      'convertMonths': report.convertMonths,
      'treasury': player.treasury,
      'candidate': candidate,
      'candidateName': candidate >= 0 ? world.provinces[candidate].name : '',
      'candidateNameAr': candidate >= 0 ? world.provinces[candidate].nameArabic : '',
      'canConvert': candidate >= 0 && player.treasury >= report.convertCost,
      'weaponsPercent': (Resources.weaponsMultiplier(resources) * 100).round(),
      'goodsPercent': (Resources.goodsMultiplier(resources) * 100).round(),
      'plants': plants,
    };
  }

  /// CharactersPanel: the ministers and the generals, and how close each is to
  /// taking an offer.
  Json charactersPanel() {
    final Simulation? sim = _sim;
    if (sim == null) return <String, dynamic>{'ok': false};
    final WorldState world = sim.world;
    final NationState? player = world.nation(world.playerNation);
    if (player == null) return <String, dynamic>{'ok': false};
    final List<Json> ministers = <Json>[];
    for (int m = 0; m < player.ministers.length; m++) {
      final Minister minister = player.ministers[m];
      ministers.add(<String, dynamic>{
        'portfolio': m,
        'name': _ministerNameEnglish(m),
        'nameAr': Ministries.nameOf(m),
        'competence': minister.competence,
        'loyalty': minister.loyalty,
        'risk': minister.loyalty <= Betrayal.loyaltyToListen,
      });
    }
    final List<Json> generals = <Json>[];
    for (final General general in world.generals) {
      if (general.nation != player.id) continue;
      int strength = 0;
      for (final Army army in world.armies) {
        if (army.generalId == general.id) strength += army.strength;
      }
      generals.add(<String, dynamic>{
        'id': general.id,
        'name': general.nameKey,
        'skill': general.skill,
        'loyalty': general.loyalty,
        'strength': strength,
        'risk': general.loyalty <= Betrayal.loyaltyToListen,
      });
    }
    generals.sort((Json a, Json b) => (a['loyalty'] as int).compareTo(b['loyalty'] as int));
    return <String, dynamic>{
      'ok': true,
      'kind': 'characters',
      'ministers': ministers,
      'generals': generals,
      'atRisk': Betrayal.atRisk(world, player.id),
      'giftCost': Betrayal.giftCost,
      'giftLoyalty': Betrayal.giftLoyalty,
      'listenAt': Betrayal.loyaltyToListen,
      'treasury': player.treasury,
    };
  }

  String _ministerNameEnglish(int portfolio) {
    switch (portfolio) {
      case 0:
        return 'Finance';
      case 1:
        return 'Defence';
      case 2:
        return 'Interior';
      default:
        return 'Foreign Affairs';
    }
  }

  /// SocietyPanel: what the country can read, how well it lives, and what that
  /// costs a month.
  Json societyPanel() {
    final Simulation? sim = _sim;
    if (sim == null) return <String, dynamic>{'ok': false};
    final WorldState world = sim.world;
    final NationState? player = world.nation(world.playerNation);
    if (player == null) return <String, dynamic>{'ok': false};
    final List<ProvinceState> ranked = world.provinces
        .where((ProvinceState p) => p.controller == player.id)
        .toList()
      ..sort((ProvinceState a, ProvinceState b) {
        final int byPopulation = b.population.compareTo(a.population);
        return byPopulation != 0 ? byPopulation : a.id.compareTo(b.id);
      });
    final List<Json> worst = <Json>[];
    for (int i = 0; i < ranked.length && i < 3; i++) {
      worst.add(<String, dynamic>{
        'name': ranked[i].name,
        'nameAr': ranked[i].nameArabic,
        'literacy': ranked[i].literacy,
        'health': ranked[i].health,
        'population': ranked[i].population,
      });
    }
    return <String, dynamic>{
      'ok': true,
      'kind': 'society',
      'literacy': Society.literacyOf(world, player.id),
      'health': Society.healthOf(world, player.id),
      'educationSpend': player.educationSpend,
      'healthSpend': player.healthSpend,
      'maxSpend': Society.maxSpend,
      'growAt': Society.spendToGrow,
      'cost': Society.monthlyCost(world, player),
      'treasury': player.treasury,
      'research': ResearchSystem.pointsPerMonth(world, player.id),
      'worst': worst,
    };
  }

  /// EditorPanel: the province in front of the player and what it is worth now.
  Json editorPanel(int provinceId) {
    final Simulation? sim = _sim;
    if (sim == null) return <String, dynamic>{'ok': false};
    final WorldState world = sim.world;
    final NationState? player = world.nation(world.playerNation);
    if (player == null) return <String, dynamic>{'ok': false};
    int id = provinceId;
    if (id < 0 || id >= world.provinces.length) {
      id = world.selectedProvinces.isNotEmpty ? world.selectedProvinces.first : player.capitalProvince;
    }
    if (id < 0 || id >= world.provinces.length) return <String, dynamic>{'ok': false};
    final ProvinceState province = world.provinces[id];
    final NationState? owner = world.nation(province.owner);
    final List<Json> neighbours = <Json>[];
    for (final int next in _map.neighbors(id)) {
      if (neighbours.length >= 4) break;
      final ProvinceState other = world.provinces[next];
      final NationState? otherOwner = world.nation(other.owner);
      neighbours.add(<String, dynamic>{
        'name': other.name,
        'nameAr': other.nameArabic,
        'ownerName': otherOwner?.name ?? '',
        'ownerNameAr': otherOwner?.nameArabic ?? '',
      });
    }
    return <String, dynamic>{
      'ok': true,
      'kind': 'editor',
      'province': province.id,
      'name': province.name,
      'nameAr': province.nameArabic,
      'ownerTag': owner?.tag ?? '',
      'ownerName': owner?.name ?? '',
      'ownerNameAr': owner?.nameArabic ?? '',
      'population': province.population,
      'wealth': province.wealth,
      'unrest': province.unrest,
      'mine': province.owner == player.id,
      'playerTag': player.tag,
      'water': double.parse(ProductionSystem.waterOutput(sim, province).toStringAsFixed(1)),
      'waterNeed': double.parse(
          math.max(1.0, province.population / _config.peoplePerWaterUnit).toStringAsFixed(1)),
      'foodNeed': double.parse(
          math.max(1.0, province.population / _config.peoplePerFoodUnit).toStringAsFixed(1)),
      'goods': double.parse(
          math.max(1.0, province.wealth * _config.goodsPerWealth).toStringAsFixed(1)),
      'neighbours': neighbours,
      'maxPopulation': WorldEditor.maxPopulation,
      'maxWealth': WorldEditor.maxWealth,
    };
  }

  /// CustomsPanel: the ports, what they collect at the tariff set, and what that
  /// tariff costs in smuggling.
  Json customsPanel() {
    final Simulation? sim = _sim;
    if (sim == null) return <String, dynamic>{'ok': false};
    final WorldState world = sim.world;
    final NationState? player = world.nation(world.playerNation);
    if (player == null) return <String, dynamic>{'ok': false};
    final List<Json> ports = <Json>[];
    for (int i = 0; i < world.provinces.length; i++) {
      final ProvinceState province = world.provinces[i];
      if (province.controller != player.id) continue;
      if (province.building != BuildingKind.port) continue;
      if (i < _map.provinces.length && !_map.provinces[i].isCoastal) continue;
      ports.add(<String, dynamic>{
        'name': province.name,
        'nameAr': province.nameArabic,
        'wealth': province.wealth,
        'unrest': province.unrest,
      });
    }
    return <String, dynamic>{
      'ok': true,
      'kind': 'customs',
      'ports': Customs.ports(world, player.id, _map),
      'tariff': player.tariffRate,
      'max': Customs.maxTariff,
      'threshold': Customs.smugglingThreshold,
      'default': Customs.defaultTariff,
      'revenue': Customs.revenue(world, player, _map).round(),
      'portList': ports,
      'smuggling': player.tariffRate > Customs.smugglingThreshold,
    };
  }

  /// UnrestPanel: what suppression costs and does, and the eight provinces where
  /// the anger is worst.
  Json unrestPanel() {
    final Simulation? sim = _sim;
    if (sim == null) return <String, dynamic>{'ok': false};
    final WorldState world = sim.world;
    final NationState? player = world.nation(world.playerNation);
    if (player == null) return <String, dynamic>{'ok': false};
    final List<Json> rows = <Json>[];
    for (int i = 0; i < world.provinces.length; i++) {
      final ProvinceState province = world.provinces[i];
      if (province.controller != player.id || province.unrest <= 0) continue;
      rows.add(<String, dynamic>{
        'province': i,
        'name': province.name,
        'nameAr': province.nameArabic,
        'unrest': province.unrest,
      });
    }
    rows.sort((Json a, Json b) => (b['unrest'] as int).compareTo(a['unrest'] as int));
    return <String, dynamic>{
      'ok': true,
      'kind': 'unrest',
      'cost': UnrestSystem.suppressCost,
      'amount': UnrestSystem.suppressAmount,
      'threshold': UnrestSystem.riotThreshold,
      'rows': rows.length > 8 ? rows.sublist(0, 8) : rows,
    };
  }

  /// ResearchPanel: what is being researched, what it costs, and every tech with
  /// its state - done, running, open or blocked by what.
  Json researchPanel() {
    final Simulation? sim = _sim;
    if (sim == null) return <String, dynamic>{'ok': false};
    final WorldState world = sim.world;
    final NationState? player = world.nation(world.playerNation);
    if (player == null) return <String, dynamic>{'ok': false};
    final TechDefinition? running = Techs.get(player.researchTech);
    final List<Json> rows = <Json>[];
    for (final TechDefinition tech in Techs.all) {
      final TechDefinition? required = Techs.get(tech.requires);
      final bool done = ResearchSystem.has(player, tech.id);
      rows.add(<String, dynamic>{
        'id': tech.id,
        'name': tech.name,
        'nameArabic': tech.nameArabic.isNotEmpty ? tech.nameArabic : tech.name,
        'effectArabic': tech.effectArabic.isNotEmpty ? tech.effectArabic : tech.effect,
        'categoryArabic': tech.categoryArabic.isNotEmpty ? tech.categoryArabic : tech.category,
        'short': tech.short,
        'progress': player.researchTech == tech.id
            ? player.researchProgress
            : (done ? tech.cost : 0),
        'category': tech.category,
        'cost': tech.cost,
        'effect': tech.effect,
        'done': done,
        'running': player.researchTech == tech.id,
        'available': !done && ResearchSystem.canStart(player, tech),
        'needs': required?.name ?? '',
        'needsArabic': required == null
            ? ''
            : (required.nameArabic.isNotEmpty ? required.nameArabic : required.name),
      });
    }
    return <String, dynamic>{
      'ok': true,
      'kind': 'research',
      'points': ResearchSystem.pointsPerMonth(world, player.id),
      'current': player.researchTech,
      'progress': player.researchProgress,
      'currentName': running?.name ?? '',
      'currentNameArabic': running == null
          ? ''
          : (running.nameArabic.isNotEmpty ? running.nameArabic : running.name),
      'currentCost': running?.cost ?? 0,
      'techs': rows,
    };
  }

  /// BasesPanel: the base on the ground in front of the player, what a new one
  /// costs, and every base held or hosted.
  Json basesPanel(int provinceId) {
    final Simulation? sim = _sim;
    if (sim == null) return <String, dynamic>{'ok': false};
    final WorldState world = sim.world;
    final NationState? player = world.nation(world.playerNation);
    if (player == null) return <String, dynamic>{'ok': false};
    final Json result = <String, dynamic>{
      'ok': true,
      'kind': 'bases',
      'province': provinceId,
      'buildCost': BaseSystem.buildCost,
      'requestCost': BaseSystem.requestCost,
      'airPercent': BaseSystem.airSupportPercent,
      'airHops': BaseSystem.airSupportHops,
    };
    if (provinceId >= 0 && provinceId < world.provinces.length) {
      final ProvinceState province = world.provinces[provinceId];
      final NationState? owner = world.nation(province.owner);
      final MilitaryBase? standing = BaseSystem.at(world, provinceId);
      result['place'] = province.name;
      result['ownerTag'] = owner?.tag ?? '';
      result['ownerName'] = owner?.name ?? '';
      result['canBuild'] = BaseSystem.canBuildOn(world, player.id, provinceId) && standing == null;
      result['canAsk'] = owner != null && owner.id != player.id && standing == null;
      result['affordable'] = player.treasury >= BaseSystem.buildCost;
      if (standing != null) {
        result['standing'] = <String, dynamic>{
          'name': standing.name,
          'kind': BaseKind.name(standing.kind),
          'owner': world.nation(standing.owner)?.name ?? '',
          'host': world.nation(standing.host)?.name ?? '',
          'mine': standing.owner == player.id,
          'expel': standing.host == player.id && standing.owner != player.id,
        };
      }
    }
    final List<Json> kinds = <Json>[];
    for (int kind = BaseKind.army; kind <= BaseKind.air; kind++) {
      kinds.add(<String, dynamic>{'kind': kind, 'name': BaseKind.name(kind)});
    }
    result['kinds'] = kinds;
    final List<Json> held = <Json>[];
    for (final MilitaryBase site in world.bases) {
      if (site.owner != player.id && site.host != player.id) continue;
      held.add(<String, dynamic>{
        'province': site.provinceId,
        'name': site.name,
        'kind': BaseKind.name(site.kind),
        'mine': site.owner == player.id,
        'hostName': world.nation(site.host)?.name ?? '',
        'ownerName': world.nation(site.owner)?.name ?? '',
      });
    }
    result['held'] = held;
    return result;
  }

  /// DebtPanel: what the country owes, what it has lent, the rate offered, and
  /// the nations with money to lend.
  Json debtPanel() {
    final Simulation? sim = _sim;
    if (sim == null) return <String, dynamic>{'ok': false};
    final WorldState world = sim.world;
    final NationState? player = world.nation(world.playerNation);
    if (player == null) return <String, dynamic>{'ok': false};
    final List<Json> mine = <Json>[];
    final List<Json> theirs = <Json>[];
    int owed = 0;
    int lent = 0;
    for (final Loan loan in world.loans) {
      if (loan.borrower == player.id) {
        owed += loan.outstanding;
        mine.add(_loanRow(world, loan, loan.lender == 0 ? 'the IMF' : (world.nation(loan.lender)?.name ?? '')));
      } else if (loan.lender == player.id) {
        lent += loan.outstanding;
        theirs.add(_loanRow(world, loan, world.nation(loan.borrower)?.name ?? ''));
      }
    }
    Organization? fund;
    for (final Organization organization in world.organizations) {
      if (organization.id == 'IMF') fund = organization;
    }
    final List<Json> offers = <Json>[];
    for (int i = 1; i < world.nations.length && offers.length < 8; i++) {
      final NationState? other = world.nation(i);
      if (other == null || other.isDefeated || other.id == player.id) continue;
      if (other.isAtWarWith(player.id)) continue;
      if (world.countControlledBy(other.id) <= 0) continue;
      if (other.treasury < 50) continue;
      offers.add(<String, dynamic>{
        'tag': other.tag,
        'name': other.name,
        'rate': DebtSystem.offeredRate(world, other.id),
      });
    }
    return <String, dynamic>{
      'ok': true,
      'kind': 'debts',
      'owed': owed,
      'lent': lent,
      'rate': DebtSystem.offeredRate(world, player.id),
      'imfMember': fund != null && fund.contains(player.id),
      'imfFloor': DebtSystem.imfTaxFloor,
      'myLoans': mine,
      'theirLoans': theirs,
      'borrowers': offers,
    };
  }

  Json _loanRow(WorldState world, Loan loan, String counterparty) => <String, dynamic>{
        'id': loan.id,
        'who': counterparty,
        'principal': loan.principal,
        'outstanding': loan.outstanding,
        'rate': loan.ratePermille,
        'payment': loan.monthlyPayment,
        'missed': loan.missedPayments,
        'defaulted': loan.defaulted,
        'conditions': loan.conditionBreaches,
      };

  /// OrganizationPanel: the international bodies, what each is worth, and where
  /// the player stands in it.
  Json organizationPanel() {
    final Simulation? sim = _sim;
    if (sim == null) return <String, dynamic>{'ok': false};
    final WorldState world = sim.world;
    final NationState? player = world.nation(world.playerNation);
    final List<Json> rows = <Json>[];
    for (final Organization organization in world.organizations) {
      final List<Json> members = <Json>[];
      for (final int memberId in organization.members) {
        final NationState? member = world.nation(memberId);
        if (member == null) continue;
        members.add(<String, dynamic>{
          'tag': member.tag,
          'name': member.name,
          'nameArabic': member.nameArabic.isNotEmpty ? member.nameArabic : member.name,
          'suspended': organization.isSuspended(member.id),
          'sanctioned': organization.sanctioned.contains(member.id),
        });
      }
      rows.add(<String, dynamic>{
        'id': organization.id,
        'name': organization.nameArabic,
        'kind': organization.kind,
        'founded': organization.foundedNote,
        'count': organization.members.length,
        'tradeBonus': organization.tradeBonus,
        'stability': organization.stabilityBonus,
        'member': player != null && organization.contains(player.id),
        'suspended': player != null && organization.isSuspended(player.id),
        'sanctioned': player != null && organization.sanctioned.contains(player.id),
        'members': members,
      });
    }
    return <String, dynamic>{
      'ok': true,
      'kind': 'organizations',
      'rows': rows,
      'sanctioned': player != null && world.isSanctioned(player.id),
      'incomeMultiplier': player == null ? 1.0 : OrganizationSystem.incomeMultiplier(world, player.id),
    };
  }

  /// FocusPanel: the three paths, what each focus costs in months and pays, and
  /// which ones are open now.
  Json focusPanel() {
    final Simulation? sim = _sim;
    if (sim == null) return <String, dynamic>{'ok': false};
    final WorldState world = sim.world;
    final NationState? player = world.nation(world.playerNation);
    if (player == null) return <String, dynamic>{'ok': false};
    final Focus? running = FocusTree.byId(player.focusId);
    final List<Json> paths = <Json>[];
    for (int path = 0; path < 3; path++) {
      final List<Json> rows = <Json>[];
      for (final Focus focus in FocusTree.all) {
        if (focus.path != path) continue;
        String state;
        String reason = '';
        if (FocusSystem.isDone(player, focus.id)) {
          state = 'done';
        } else if (player.focusId == focus.id) {
          state = 'running';
        } else {
          final bool prereq = focus.requires == 0 || FocusSystem.isDone(player, focus.requires);
          state = prereq ? 'available' : 'locked';
          if (!prereq) {
            final Focus? before = FocusTree.byId(focus.requires);
            reason = 'لازم ${before?.nameAr ?? 'اللي قبله'} الأول';
          }
        }
        rows.add(<String, dynamic>{
          'id': focus.id,
          'name': focus.nameAr,
          'months': focus.months,
          'effect': focus.effectAr,
          'state': state,
          'reason': reason,
          'progress': player.focusId == focus.id ? player.focusProgress : 0,
        });
      }
      paths.add(<String, dynamic>{
        'path': path,
        'name': FocusTree.pathName(path),
        'rows': rows,
      });
    }
    return <String, dynamic>{
      'ok': true,
      'kind': 'focus',
      'currentId': player.focusId,
      'currentName': running?.nameAr ?? '',
      'currentProgress': player.focusProgress,
      'paths': paths,
    };
  }

  /// CoalitionPanel: the allies with what each brings and how close it is to
  /// walking out, and what the blockade is doing to each enemy.
  Json coalitionPanel() {
    final Simulation? sim = _sim;
    if (sim == null) return <String, dynamic>{'ok': false};
    final WorldState world = sim.world;
    final NationState? player = world.nation(world.playerNation);
    if (player == null) return <String, dynamic>{'ok': false};

    final List<Json> allies = <Json>[];
    final Alliance? bloc = world.allianceOf(player.id);
    if (bloc != null) {
      for (final int member in bloc.members) {
        if (member == player.id) continue;
        final NationState? ally = world.nation(member);
        if (ally == null) continue;
        int fighting = 0;
        final List<String> enemies = <String>[];
        for (final int foe in ally.atWarWith) {
          if (!player.isAtWarWith(foe)) continue;
          final NationState? other = world.nation(foe);
          if (other == null) continue;
          fighting++;
          if (enemies.length < 3) enemies.add(other.nameArabic);
        }
        allies.add(<String, dynamic>{
          'tag': member < _map.nations.length ? _map.nations[member].tag : '',
          'name': ally.name,
          'nameAr': ally.nameArabic,
          'bloc': bloc.nameArabic,
          'strength': AllyBetrayal.strength(world, member),
          'mine': AllyBetrayal.strength(world, player.id),
          'risk': AllyBetrayal.risk(world, member, player.id),
          'exhaustion': ally.warExhaustion,
          'fighting': fighting,
          'enemies': enemies,
          'aidCost': 40,
        });
      }
    }

    int myFleets = 0;
    int myBlockaders = 0;
    for (final Fleet fleet in world.fleets) {
      if (fleet.nation != player.id || fleet.ships <= 0) continue;
      myFleets++;
      if (fleet.mission == FleetMission.blockade) myBlockaders++;
    }

    final List<Json> enemiesOut = <Json>[];
    for (final int foe in player.atWarWith) {
      if (enemiesOut.length >= 6) break;
      final NationState? other = world.nation(foe);
      if (other == null) continue;
      int blockaders = 0;
      int escorts = 0;
      for (final Fleet fleet in world.fleets) {
        if (fleet.ships <= 0) continue;
        if (fleet.nation == foe) {
          if (fleet.mission == FleetMission.escort) escorts++;
          continue;
        }
        if (fleet.nation != player.id || fleet.mission != FleetMission.blockade) continue;
        if (fleet.provinceId < 0 || fleet.provinceId >= world.provinces.length) continue;
        if (world.provinces[fleet.provinceId].controller != foe) continue;
        blockaders++;
      }
      final double multiplier = NavySystem.blockadeMultiplier(world, foe);
      enemiesOut.add(<String, dynamic>{
        'tag': foe < _map.nations.length ? _map.nations[foe].tag : '',
        'name': other.name,
        'nameAr': other.nameArabic,
        'percent': ((1.0 - multiplier) * 100.0).round(),
        'blockaders': blockaders,
        'escorts': escorts,
        'coast': _coastCount(foe),
      });
    }

    return <String, dynamic>{
      'ok': true,
      'kind': 'coalition',
      'allies': allies,
      'myFleets': myFleets,
      'myBlockaders': myBlockaders,
      'enemies': enemiesOut,
    };
  }

  /// How many of a nation's provinces sit on water: the coast a blockade sits on.
  int _coastCount(int nation) {
    final Simulation? sim = _sim;
    if (sim == null) return 0;
    int coast = 0;
    for (int p = 0; p < sim.world.provinces.length; p++) {
      if (sim.world.provinces[p].owner != nation) continue;
      if (sim.sea.count(p) > 0) coast++;
    }
    return coast;
  }

  /// WhyPanel: the last hostile decision against the player, explained from the
  /// scores the AI recorded, not from a sentence written afterwards.
  Json whyPanel() {
    final Simulation? sim = _sim;
    if (sim == null) return _error('no game running');
    final WorldState world = sim.world;
    final List<DecisionRecord> records = world.decisions.all;
    Explanation? explanation;
    for (int i = records.length - 1; i >= 0 && explanation == null; i--) {
      final DecisionRecord record = records[i];
      if (record.targetNation != world.playerNation) continue;
      if (record.nation == world.playerNation) continue;
      if (record.action != ActionType.attackProvince) continue;
      explanation = ExplanationPanel.explain(world, record.nation, world.playerNation, record.action);
    }
    for (int i = records.length - 1; i >= 0 && explanation == null; i--) {
      final DecisionRecord record = records[i];
      if (record.targetNation != world.playerNation) continue;
      if (record.nation == world.playerNation) continue;
      explanation = ExplanationPanel.explain(world, record.nation, world.playerNation, record.action);
    }
    if (explanation == null) {
      return <String, dynamic>{
        'ok': true,
        'kind': 'why',
        'why': <String, dynamic>{
          'title': 'Why did it attack me?',
          'empty': true,
          'lines': <String>['No hostile decision against you yet. Every decision any nation takes is logged.'],
          'linesArabic': <String>[
            'مفيش قرار عدائي ضدك لحد دلوقتي. كل قرار أي دولة بتاخده بيتسجل، فلما يحصل هتلاقي تفاصيله هنا.'
          ],
          'factors': <Json>[],
          'alternatives': <Json>[],
          'counterfactuals': <String>[],
        },
      };
    }
    final List<Json> factors = <Json>[];
    for (final ExplainedFactor factor in explanation.factors) {
      factors.add(<String, dynamic>{
        'label': factor.label,
        'labelArabic': factor.labelArabic,
        'points': double.parse(factor.points.toStringAsFixed(1)),
      });
    }
    final List<Json> alternatives = <Json>[];
    for (final ExplainedAlternative alternative in explanation.alternatives) {
      alternatives.add(<String, dynamic>{
        'label': alternative.label,
        'labelArabic': alternative.labelArabic,
        'score': double.parse(alternative.score.toStringAsFixed(1)),
      });
    }
    return <String, dynamic>{
      'ok': true,
      'kind': 'why',
      'why': <String, dynamic>{
        'title': 'Why did it attack me?',
        'empty': false,
        'summary': explanation.summary,
        'summaryArabic': explanation.summaryArabic,
        'actor': explanation.nationName,
        'target': explanation.targetName,
        'action': explanation.actionLabel,
        'actionArabic': explanation.actionLabelArabic,
        'date': explanation.dateText,
        'score': explanation.scoreText,
        'weights': <String, dynamic>{
          'aggression': double.parse(explanation.weightAggression.toStringAsFixed(2)),
          'caution': double.parse(explanation.weightCaution.toStringAsFixed(2)),
          'trade': double.parse(explanation.weightTrade.toStringAsFixed(2)),
          'revenge': double.parse(explanation.weightRevenge.toStringAsFixed(2)),
        },
        'factors': factors,
        'alternatives': alternatives,
        'counterfactuals': explanation.counterfactuals,
        'counterfactualsArabic': explanation.counterfactualsArabic,
        'lines': <String>[explanation.summary],
        'linesArabic': <String>[explanation.summaryArabic],
      },
    };
  }

  /// Timeline: the campaign's milestones, newest first, in the player's words.
  Json timeline(int category, int before) {
    final Simulation? sim = _sim;
    if (sim == null) return _error('no game running');
    final WorldState world = sim.world;
    final (List<SimEvent> page, int next) =
        CampaignTimeline.page(world, world.playerNation, category, before);
    final List<Json> rows = <Json>[];
    for (final SimEvent event in page) {
      final (String english, String arabic) = _timelineLabel(event);
      final NationState? actor = world.nation(event.actor);
      final NationState? target = event.target != 0 ? world.nation(event.target) : null;
      String nationsAr = actor?.nameArabic ?? '';
      String nationsEn = actor?.name ?? '';
      if (target != null) {
        nationsAr += ' · ${target.nameArabic}';
        nationsEn += ' · ${target.name}';
      }
      rows.add(<String, dynamic>{
        'date': ArabicText.dateAt(event.tick),
        'dateEnglish': BridgeSupport.formatIso(GameTime.dateAt(event.tick)).substring(0, 10),
        'title': arabic,
        'titleEnglish': english,
        'nations': nationsAr,
        'nationsEnglish': nationsEn,
      });
    }
    return <String, dynamic>{'ok': true, 'kind': 'timeline', 'rows': rows, 'next': next};
  }

  (String, String) _timelineLabel(SimEvent event) {
    switch (event.type) {
      case EventType.warDeclared:
        return ('War declared', 'إعلان حرب');
      case EventType.nationDefeated:
        return ('Nation defeated', 'هزيمة دولة');
      case EventType.peaceSigned:
        return ('Peace signed', 'توقيع سلام');
      case EventType.truceSigned:
        return ('Truce signed', 'وقف إطلاق النار');
      case EventType.tradePactSigned:
        return ('Trade pact signed', 'اتفاقية تجارة');
      case EventType.treatyBroken:
        return ('Treaty broken', 'نقض معاهدة');
      case EventType.allianceFormed:
        return ('Alliance formed', 'تشكيل تحالف');
      case EventType.coalitionFormed:
        return ('Coalition formed', 'تشكيل ائتلاف');
      case EventType.coup:
        return ('Coup', 'انقلاب');
      case EventType.electionHeld:
        return ('Election', 'انتخابات');
    }
    switch (event.value) {
      case CommandType.setTaxRate:
        return ('Taxes set', 'تحديد الضرايب');
      case CommandType.setGovernment:
        return ('Government changed', 'تغيير الحكومة');
      case CommandType.appointMinister:
        return ('Minister appointed', 'تعيين وزير');
      case CommandType.activateFront:
        return ('Front activated', 'تشغيل الجبهة');
      case CommandType.startFocus:
        return ('National focus started', 'بدء تركيز وطني');
      case CommandType.claimProvince:
        return ('Province claimed', 'المطالبة بولاية');
      case CommandType.setInterestRate:
        return ('Interest rate set', 'تحديد سعر الفايدة');
      case CommandType.setTariff:
        return ('Tariff set', 'تحديد الجمارك');
      case CommandType.setSocietySpend:
        return ('Social spending set', 'تحديد الإنفاق الاجتماعي');
      case CommandType.suppressUnrest:
        return ('Unrest suppressed', 'قمع الاضطرابات');
      default:
        return ('Decision taken', 'اتخاذ قرار');
    }
  }

  /// Log: the campaign log the player reads, newest first. It never advances the
  /// simulation, unlike the away report.
  Json campaignLog(int limit) {
    final Simulation? sim = _sim;
    if (sim == null) return _error('no game running');
    final WorldState world = sim.world;
    int count = limit;
    if (count < 1) count = 1;
    if (count > 200) count = 200;
    final int from = math.max(0, world.tick - GameTime.ticksPerDay * 30);
    final List<DigestLine> lines =
        EventProse.digest(world, from, world.tick, world.playerNation, count);
    final List<Json> items = <Json>[];
    for (int i = lines.length - 1; i >= 0; i--) {
      items.add(<String, dynamic>{
        'when': ArabicText.dateAt(lines[i].tick),
        'text': lines[i].text,
        'kind': lines[i].kind,
        'province': lines[i].provinceId,
      });
    }
    return <String, dynamic>{'ok': true, 'kind': 'log', 'items': items, 'count': items.length};
  }

  /// AirPanel: the wings, the runways they fly from, the mission each one flies,
  /// and what stands between the player and a new wing.
  Json airPanel(int provinceId) {
    final Simulation? sim = _sim;
    if (sim == null) return <String, dynamic>{'ok': false};
    final WorldState world = sim.world;
    final NationState? player = world.nation(world.playerNation);
    if (player == null) return <String, dynamic>{'ok': false};
    int runways = 0;
    for (final MilitaryBase site in world.bases) {
      if (site.owner == player.id && site.kind == BaseKind.air) runways++;
    }
    final List<Json> wings = <Json>[];
    for (final AirWing wing in world.airWings) {
      if (wing.nation != player.id) continue;
      final MilitaryBase? runway = BaseSystem.at(world, wing.provinceId);
      wings.add(<String, dynamic>{
        'id': wing.id,
        'place': world.provinces[wing.provinceId].name,
        'planes': wing.planes,
        'mission': AirMission.name(wing.mission),
        'base': runway?.name ?? '',
      });
    }
    final Json result = <String, dynamic>{
      'ok': true,
      'kind': 'air',
      'buildCost': AirSystem.planeCost * AirSystem.planesPerBuild,
      'planesPerBuild': AirSystem.planesPerBuild,
      'combatPercent': AirSystem.combatPercent,
      'supplyCut': AirSystem.interdictionSupplyCut,
      'reach': AirSystem.reachHops,
      'airbases': runways,
      'wings': wings,
    };
    if (provinceId >= 0 && provinceId < world.provinces.length) {
      result['place'] = world.provinces[provinceId].name;
      result['runway'] = AirSystem.hasRunway(world, provinceId, player.id);
      result['affordable'] = player.treasury >= AirSystem.planeCost * AirSystem.planesPerBuild;
      for (final AirWing wing in world.airWings) {
        if (wing.provinceId == provinceId && wing.nation == player.id) result['wingHere'] = wing.id;
      }
    }
    return result;
  }

  /// SeaZonePanel: the water itself. What it is called, which fleets are in it,
  /// the ports it touches that the player holds, and which water is next to it.
  Json seaZonePanel(int zoneId) {
    final Simulation? sim = _sim;
    if (sim == null) return _error('no game running');
    if (zoneId < 0 || zoneId >= SeaZones.count) return _error('no such water');
    final WorldState world = sim.world;
    final NationState? player = world.nation(world.playerNation);
    final SeaZone zone = SeaZones.byId(zoneId);
    final List<Json> fleets = <Json>[];
    for (final Fleet fleet in world.fleets) {
      if (fleet.seaZone != zoneId) continue;
      final NationState? owner = world.nation(fleet.nation);
      fleets.add(<String, dynamic>{
        'id': fleet.id,
        'tag': owner?.tag ?? '',
        'nameArabic': owner?.nameArabic ?? '',
        'ships': fleet.ships,
        'mine': fleet.nation == world.playerNation,
      });
    }
    final List<int> ports = SeaZones.portsOfZone(_map, zoneId);
    ports.sort((int a, int b) {
      final double da = SeaZones.degreesBetween(
          _map.provinces[a].centerLon, _map.provinces[a].centerLat, zone.lon, zone.lat);
      final double db = SeaZones.degreesBetween(
          _map.provinces[b].centerLon, _map.provinces[b].centerLat, zone.lon, zone.lat);
      final int c = da.compareTo(db);
      return c != 0 ? c : a.compareTo(b);
    });
    final List<Json> portRows = <Json>[];
    for (final int port in ports) {
      if (portRows.length >= 8) break;
      if (player == null || world.provinces[port].controller != player.id) continue;
      portRows.add(<String, dynamic>{
        'province': port,
        'name': world.provinces[port].nameArabic,
      });
    }
    final List<int> neighbours = <int>[];
    for (final SeaZone other in SeaZones.all) {
      if (SeaZones.adjacent(zoneId, other.id)) neighbours.add(other.id);
    }
    return <String, dynamic>{
      'ok': true,
      'kind': 'seazone',
      'zone': zoneId,
      'name': zone.nameArabic,
      'nameEnglish': zone.name,
      'ocean': zone.ocean,
      'oceanName': SeaOceans.nameArabic(zone.ocean),
      'lon': zone.lon,
      'lat': zone.lat,
      'fleets': fleets,
      'ports': portRows,
      'neighbours': neighbours,
      'neighbourNames': <String>[for (final int id in neighbours) SeaZones.byId(id).nameArabic],
    };
  }

  /// FleetsPanel: the navy, what each fleet is doing, who is blockading whom, and
  /// where a new fleet could be laid down.
  Json fleetsPanel(int provinceId) {
    final Simulation? sim = _sim;
    if (sim == null) return <String, dynamic>{'ok': false};
    final WorldState world = sim.world;
    final NationState? player = world.nation(world.playerNation);
    if (player == null) return <String, dynamic>{'ok': false};
    int navalBases = 0;
    for (final MilitaryBase site in world.bases) {
      if (site.owner == player.id && site.kind == BaseKind.naval) navalBases++;
    }
    int coastalHeld = 0;
    for (int i = 0; i < world.provinces.length; i++) {
      if (world.provinces[i].controller != player.id) continue;
      if (i < _map.provinces.length && _map.provinces[i].isCoastal) coastalHeld++;
    }
    final List<Json> mine = <Json>[];
    for (final Fleet fleet in world.fleets) {
      if (fleet.nation != player.id) continue;
      mine.add(<String, dynamic>{
        'id': fleet.id,
        'province': fleet.provinceId,
        'place': fleet.seaZone >= 0
            ? SeaZones.byId(fleet.seaZone).nameArabic
            : world.provinces[fleet.provinceId].name,
        'seaZone': fleet.seaZone,
        'atSea': fleet.seaZone >= 0,
        'ships': fleet.ships,
        'strength': fleet.strength,
        'mission': FleetMission.name(fleet.mission),
        'moving': fleet.moveTarget >= 0,
        'target': fleet.moveTarget >= 0 ? world.provinces[fleet.moveTarget].name : '',
      });
    }
    final List<Json> targets = <Json>[];
    final Json result = <String, dynamic>{
      'ok': true,
      'kind': 'fleets',
      'buildCost': NavySystem.shipCost * NavySystem.shipsPerBuild,
      'shipsPerBuild': NavySystem.shipsPerBuild,
      'blockade': double.parse(
          ((1.0 - NavySystem.blockadeMultiplier(world, player.id)) * 100.0).toStringAsFixed(1)),
      'seaControl': NavySystem.of(world, player.id).length,
      'navalBases': navalBases,
      'coastalHeld': coastalHeld,
      'fleets': mine,
    };
    if (provinceId >= 0 && provinceId < world.provinces.length) {
      for (final int reachable in NavySystem.reachable(sim, provinceId)) {
        if (targets.length >= 8) break;
        targets.add(<String, dynamic>{
          'province': reachable,
          'place': world.provinces[reachable].name,
        });
      }
      result['coastal'] = provinceId < _map.provinces.length && _map.provinces[provinceId].isCoastal;
      result['mine'] = world.provinces[provinceId].controller == player.id;
    }
    result['targets'] = targets;
    final List<Json> blockading = <Json>[];
    for (final Fleet fleet in world.fleets) {
      if (fleet.nation == player.id || fleet.mission != FleetMission.blockade) continue;
      if (!player.isAtWarWith(fleet.nation)) continue;
      if (world.provinces[fleet.provinceId].controller != player.id) continue;
      blockading.add(<String, dynamic>{
        'place': world.provinces[fleet.provinceId].name,
        'nation': world.nation(fleet.nation)?.name ?? '',
      });
    }
    result['blockaders'] = blockading;
    return result;
  }

  /// CardPanel: the decision card waiting for an answer, with every option and
  /// what it does, and how many months are left to answer it.
  Json cardPanel() {
    final Simulation? sim = _sim;
    if (sim == null) return <String, dynamic>{'ok': false};
    final WorldState world = sim.world;
    final NationState? player = world.nation(world.playerNation);
    final Card? card = DecisionCards.byId(world.pendingCard);
    final Json result = <String, dynamic>{
      'ok': true,
      'kind': 'card',
      'pending': card != null,
      'treasury': player?.treasury ?? 0,
    };
    if (card == null) return result;
    final List<Json> options = <Json>[];
    for (int i = 0; i < card.options.length; i++) {
      final CardOption option = card.options[i];
      options.add(<String, dynamic>{
        'index': i,
        'text': option.textEnglish,
        'textAr': option.textArabic,
        'result': option.resultArabic,
        'treasury': option.treasury,
        'stability': option.stability,
        'unrest': option.unrest,
        'literacy': option.literacy,
        'health': option.health,
      });
    }
    final int months =
        (world.tick - world.pendingCardSince) ~/ math.max(1, sim.config.economyTicks);
    result['id'] = card.id;
    result['title'] = card.titleEnglish;
    result['titleAr'] = card.titleArabic;
    result['body'] = card.bodyEnglish;
    result['bodyAr'] = card.bodyArabic;
    result['options'] = options;
    result['expiry'] = DecisionCards.expiryMonths;
    result['expiresIn'] = math.max(0, DecisionCards.expiryMonths - months);
    return result;
  }

  /// CatchUp: the away report, from the real event log, with the counters and the
  /// lines taken from the same window so they always agree.
  Json catchUp(int hours) {
    final Simulation? sim = _sim;
    if (sim == null) return _error('no game running');
    int span = hours;
    if (span < 1) span = 1;
    if (span > 240) span = 240;
    final CatchUpReport report = CatchUpRunner.run(sim, sim.world.tick + span, GameTime.ticksPerDay);
    final List<Json> items = <Json>[];
    for (final CatchUpItem item in report.items) {
      items.add(<String, dynamic>{
        'when': item.when,
        'type': '${item.type}',
        'text': item.text,
        'actor': item.actorName,
        'target': item.targetName,
        'value': item.value,
      });
    }
    return <String, dynamic>{
      'ok': true,
      'kind': 'catchup',
      'report': <String, dynamic>{
        'title': 'Away report',
        'hours': span,
        'fromDate': ArabicText.dateAt(report.fromTick),
        'toDate': ArabicText.dateAt(report.toTick),
        'wars': report.warsDeclared,
        'provinces': report.provincesTaken,
        'battles': report.battlesFought,
        'treaties': report.treatiesBroken,
        'defeated': report.nationsDefeated,
        'elapsed': report.elapsedMilliseconds,
        'items': items,
      },
    };
  }

  /// Book: the campaign book the player can read end to end.
  Json book() {
    final Simulation? sim = _sim;
    if (sim == null) return _error('no game running');
    return <String, dynamic>{
      'ok': true,
      'kind': 'book',
      'text': CampaignBook.build(sim.world, sim.world.playerNation),
    };
  }

  /// Score: the campaign score as the player reads it, every number in digits.
  Json score() {
    final Simulation? sim = _sim;
    if (sim == null) return _error('no game running');
    final WorldState world = sim.world;
    final NationState? player = world.nation(world.playerNation);
    final List<Json> rows = <Json>[];
    if (player != null) {
      rows.add(_scoreRow('Provinces', ArabicText.digits(world.countProvincesOf(player.id))));
      rows.add(_scoreRow('Treasury', ArabicText.digits(player.treasury)));
      rows.add(_scoreRow('Manpower', ArabicText.digits(player.manpower)));
      rows.add(_scoreRow('Reputation',
          '${ArabicText.digits((player.reputationScore() * 100).round())}%'));
      rows.add(_scoreRow('Wars declared', ArabicText.digits(player.warsDeclared)));
      rows.add(_scoreRow('Provinces taken', ArabicText.digits(player.provincesTaken)));
      rows.add(_scoreRow('Treaties broken', ArabicText.digits(player.treatyBreaks)));
    }
    return <String, dynamic>{
      'ok': true,
      'kind': 'score',
      'rows': rows,
      'title': 'Campaign score',
    };
  }

  Json _scoreRow(String label, String value) => <String, dynamic>{'label': label, 'value': value};

  /// Memory: what the province remembers, in the game's own words.
  Json memory(int provinceId) {
    final Simulation? sim = _sim;
    if (sim == null) return _error('no game running');
    final List<String> lines = <String>[];
    if (provinceId >= 0) {
      for (final ProvinceHistoryLine line in ProvinceMemoryService.history(sim.world, provinceId)) {
        lines.add(line.text);
      }
    }
    return <String, dynamic>{
      'ok': true,
      'kind': 'memory',
      'title': 'Province memory',
      'lines': lines,
    };
  }

  /// AlliancePanel: the player's bloc - its mark, level and power, every member
  /// with what it brings, and the neighbours close enough to be asked in.
  Json alliancePanel() {
    final Simulation? sim = _sim;
    if (sim == null) return <String, dynamic>{'ok': false};
    final WorldState world = sim.world;
    final NationState? player = world.nation(world.playerNation);
    final Alliance? bloc = world.allianceOf(world.playerNation);
    if (player == null || bloc == null) {
      return <String, dynamic>{'ok': true, 'kind': 'alliancescreen', 'has': false};
    }
    final int power = Alliances.power(world, bloc);
    final List<Json> members = <Json>[];
    for (final int memberId in bloc.members) {
      final NationState? member = world.nation(memberId);
      if (member == null) continue;
      int strength = 0;
      for (final Army army in world.armies) {
        if (army.nation == member.id) strength += army.strength;
      }
      members.add(<String, dynamic>{
        'tag': member.tag,
        'name': member.name,
        'provinces': world.countControlledBy(member.id),
        'strength': strength,
        'mine': member.id == player.id,
        'atWar': member.atWarWith.isNotEmpty,
      });
    }
    final List<Json> candidates = <Json>[];
    for (int i = 1; i < world.nations.length; i++) {
      final NationState? other = world.nation(i);
      if (other == null || other.isDefeated || other.id == player.id) continue;
      if (bloc.contains(other.id) || world.allianceOf(other.id) != null) continue;
      if (player.isAtWarWith(other.id)) continue;
      final int provinces = world.countControlledBy(other.id);
      if (provinces <= 0) continue;
      if (other.grievances[player.id] > 60) continue;
      candidates.add(<String, dynamic>{
        'tag': other.tag,
        'name': other.name,
        'provinces': provinces,
        'grievance': other.grievances[player.id],
        'affordable': player.treasury >= DiplomacySystem.allianceInviteCost,
      });
    }
    candidates.sort((Json a, Json b) => (b['provinces'] as int).compareTo(a['provinces'] as int));
    return <String, dynamic>{
      'ok': true,
      'kind': 'alliancescreen',
      'has': true,
      'name': bloc.nameArabic,
      'emblem': bloc.emblem,
      'emblemTag': bloc.leadTag.isNotEmpty ? bloc.leadTag : _strongestMemberTag(world, bloc),
      'power': power,
      'level': Alliances.level(power),
      'inviteCost': DiplomacySystem.allianceInviteCost,
      'members': members,
      'candidates': candidates.length > 12 ? candidates.sublist(0, 12) : candidates,
    };
  }

  /// MissilesPanel: what the arsenal holds, what one costs, and the enemy
  /// provinces inside its reach.
  Json missilesPanel() {
    final Simulation? sim = _sim;
    if (sim == null) return <String, dynamic>{'ok': false};
    final WorldState world = sim.world;
    final NationState? player = world.nation(world.playerNation);
    if (player == null) return <String, dynamic>{'ok': false};
    final List<Json> targets = <Json>[];
    if (player.missilesShort + player.missilesLong > 0) {
      final int reach =
          player.missilesLong > 0 ? Missiles.longRangeHops : Missiles.shortRangeHops;
      for (int i = 0; i < world.provinces.length && targets.length < 8; i++) {
        final ProvinceState province = world.provinces[i];
        if (province.controller == player.id || province.controller == 0) continue;
        if (!player.isAtWarWith(province.controller)) continue;
        final int hops = Missiles.hopsFromOwnGround(sim, player.id, i, reach);
        if (hops < 0 || hops > reach) continue;
        targets.add(<String, dynamic>{
          'province': i,
          'name': province.name,
          'owner': world.nation(province.controller)?.name ?? '',
          'hops': hops,
        });
      }
    }
    return <String, dynamic>{
      'ok': true,
      'kind': 'missiles',
      'short': player.missilesShort,
      'long': player.missilesLong,
      'shortCost': Missiles.shortRangeCost,
      'longCost': Missiles.longRangeCost,
      'shortRange': Missiles.shortRangeHops,
      'longRange': Missiles.longRangeHops,
      'targets': targets,
    };
  }

  /// PeopleMemoryPanel: what the country remembers living through, and the anger
  /// that memory carries.
  Json peopleMemoryPanel() {
    final Simulation? sim = _sim;
    if (sim == null) return <String, dynamic>{'ok': false};
    final WorldState world = sim.world;
    final NationState? player = world.nation(world.playerNation);
    if (player == null) return <String, dynamic>{'ok': false};
    final PeopleMemoryReport report = PeopleMemory.of(sim, player);
    final List<Json> lines = <Json>[];
    for (final dynamic recent in report.recent) {
      lines.add(<String, dynamic>{
        'text': recent.text,
        'province': recent.provinceName,
        'provinceAr': recent.provinceNameArabic,
      });
    }
    if (lines.isEmpty) {
      final int from = math.max(0, world.tick - GameTime.ticksPerDay * 30);
      final List<DigestLine> digest =
          EventProse.digest(world, from, world.tick, player.id, 3);
      for (int i = digest.length - 1; i >= 0; i--) {
        lines.add(<String, dynamic>{'text': digest[i].text, 'province': '', 'provinceAr': ''});
      }
    }
    final List<Json> grievances = <Json>[];
    for (int i = 0; i < report.grievances.length && i < 3; i++) {
      final NationState key = report.grievances[i].key;
      grievances.add(<String, dynamic>{
        'name': key.name,
        'nameAr': key.nameArabic,
        'value': report.grievances[i].value,
      });
    }
    return <String, dynamic>{
      'ok': true,
      'kind': 'memory-people',
      'occupied': report.occupiedProvinces,
      'unrest': report.unrestFromMemory,
      'floor': PeopleMemory.unrestFloor,
      'months': PeopleMemory.monthsOfLivingMemory,
      'lines': lines,
      'grievances': grievances,
    };
  }

  /// Perf: the port has no per-system profiler, so this says so rather than
  /// reporting zeros that look like a measurement.
  Json perfProbe(bool on) => <String, dynamic>{
        'ok': false,
        'kind': 'perf',
        'message': 'the port has no profiling probe yet: Simulation.Profiling was not ported',
        'on': on,
      };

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
    if (army.tanks <= 0 && army.planes <= 0) return 'مفيش';
    String text = '';
    if (army.tanks > 0) text += 'دبابات ${ArabicText.digits(army.tanks)}';
    if (army.planes > 0) {
      text += (text.isNotEmpty ? ' · ' : '') + 'طائرات ${ArabicText.digits(army.planes)}';
    }
    return text;
  }

  String _armyTypeArabic(Army army) {
    if (army.tanks > 0 && army.planes > 0) return 'مدرعة وجوية';
    if (army.tanks > 0) return 'مدرعة';
    if (army.planes > 0) return 'جوية';
    return 'مشاة';
  }

  String _buildingLabel(int building) {
    if (building == BuildingKind.none) return 'Nothing';
    return Buildings.of(building)?.nameArabic ?? 'Nothing';
  }

  /// SupplyWords: the card says it in Arabic, like the WebView build does.
  String _supplyWords(int level) {
    if (level >= 80) return 'التموين واصل';
    if (level >= 50) return 'التموين ضعيف';
    if (level >= 25) return 'التموين شحيح';
    return 'مقطوع عن الإمداد';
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

// Kept outside GameBridge so the isolate closure captures only the simulation.
Future<Simulation> _resolveMonth(Simulation simulation) => Isolate.run(() {
      GameTime.useEra(simulation.map.era);
      simulation.advanceTo(simulation.world.tick + GameTime.ticksPerMonth, false);
      return simulation;
    });
