// Port of src/GrandStrategy.Sim/Simulation/Simulation.cs.
import 'dart:math' as math;
import 'dart:typed_data';

import '../core/deterministic_random.dart';
import '../core/game_time.dart';
import '../map/province_map.dart';
import 'ai/utility_brain.dart';
import 'commands.dart';
import 'diplomacy/ally_betrayal.dart';
import 'diplomacy/claims.dart';
import 'diplomacy/cyber_system.dart';
import 'diplomacy/diplomacy_system.dart';
import 'diplomacy/espionage_system.dart';
import 'diplomacy/international_court.dart';
import 'diplomacy/subjugation.dart';
import 'diplomacy/war_score.dart';
import 'economy/auto_builder.dart';
import 'economy/buildings.dart';
import 'economy/central_bank.dart';
import 'economy/customs.dart';
import 'economy/debt.dart';
import 'economy/industry.dart';
import 'economy/resources.dart';
import 'economy/trade_system.dart';
import 'military/air_force.dart';
import 'military/combat_system.dart';
import 'military/front_system.dart';
import 'military/missiles.dart';
import 'military/movement_system.dart';
import 'military/navy.dart';
import 'military/sea_routes.dart';
import 'military/supply_system.dart';
import 'narrative/decision_cards.dart';
import 'narrative/people_memory.dart';
import 'politics/province_orders.dart';
import 'politics/betrayal.dart';
import 'politics/faction_system.dart';
import 'politics/focus_system.dart';
import 'politics/press_system.dart';
import 'save_codec.dart';
import 'science/research.dart';
import 'sim_events.dart';
import 'sim_model.dart';
import 'sim_systems/economy_system.dart';
import 'sim_systems/election_system.dart';
import 'sim_systems/politics_system.dart';
import 'sim_systems/situation_system.dart';
import 'sim_systems/unrest_system.dart';
import 'simulation_config.dart';
import 'world/base_system.dart';
import 'world/cheats.dart';
import 'world/government.dart';
import 'world/ministry.dart';
import 'world/nuclear.dart';
import 'world/organization_system.dart';
import 'world/society.dart';
import 'world/subject.dart';
import 'world/world_editor.dart';
import 'world_factory.dart';
import 'military/occupation_resistance.dart' as occupation;
import 'world/armament.dart';

class Simulation {
  ProvinceMap map;
  WorldState world;
  SimulationConfig config;
  SeaRoutes sea;
  DeterministicRandom rng;

  Simulation(this.map, this.world, this.config)
      : sea = SeaRoutes(map, config.seaLinkDegrees, config.maxSeaLinks),
        rng = DeterministicRandom(world.rngState == 0 ? world.seed : world.rngState);

  static Simulation createNew(ProvinceMap map, int seed, SimulationConfig config,
      [int playerNation = 1]) {
    GameTime.useEra(map.era);
    final WorldState world = WorldFactory.create(map, seed, config, playerNation);
    final Simulation simulation = Simulation(map, world, config);
    SupplySystem.recalculate(simulation);
    return simulation;
  }

  Uint8List save() => SaveCodec.write(world);

  static Simulation load(Uint8List bytes, ProvinceMap map, SimulationConfig config) {
    GameTime.useEra(map.era);
    final WorldState world = SaveCodec.readWorld(bytes, map);
    return Simulation(map, world, config);
  }

  // ------------------------------------------------------------------ commands

  CommandResult apply(SimCommand command) {
    final int firstEvent = world.events.count;
    final CommandResult result = _applyCore(command);
    if (result.accepted &&
        command.actor == world.playerNation &&
        _isCampaignDecision(command.type)) {
      world.events.append(SimEvent(
          world.tick,
          EventType.campaignDecision,
          command.actor,
          command.targetNation,
          command.provinceId,
          command.armyId,
          command.type,
          -1,
          Visibility.forNation(command.actor)));
    }
    if (result.accepted && command.actor != world.playerNation) _autoPaused(firstEvent);
    return result;
  }

  static bool _isCampaignDecision(int type) {
    switch (type) {
      case CommandType.setTaxRate:
      case CommandType.setGovernment:
      case CommandType.appointMinister:
      case CommandType.activateFront:
      case CommandType.answerCard:
      case CommandType.startFocus:
      case CommandType.claimProvince:
      case CommandType.setInterestRate:
      case CommandType.setTariff:
      case CommandType.setSocietySpend:
      case CommandType.suppressUnrest:
        return true;
      default:
        return false;
    }
  }

  CommandResult _applyCore(SimCommand command) {
    final NationState? actor = world.nation(command.actor);
    if (actor == null || command.actor == 0) {
      return CommandResult(CommandOutcome.rejectedInvalidActor, command);
    }

    switch (command.type) {
      case CommandType.selectProvince:
        return _select(command);
      case CommandType.pauseClock:
        world.paused = true;
        world.events.append(SimEvent(world.tick, EventType.clockPaused, command.actor, 0, -1, -1,
            0, -1, Visibility.publicAll));
        return CommandResult(CommandOutcome.accepted, command);
      case CommandType.resumeClock:
        world.paused = false;
        world.events.append(SimEvent(world.tick, EventType.clockResumed, command.actor, 0, -1, -1,
            0, -1, Visibility.publicAll));
        return CommandResult(CommandOutcome.accepted, command);
      case CommandType.setSpeed:
        if (command.amount < 1 || command.amount > 5) {
          return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
        }
        world.speed = command.amount;
        world.events.append(SimEvent(world.tick, EventType.speedChanged, command.actor, 0, -1, -1,
            command.amount, -1, Visibility.publicAll));
        return CommandResult(CommandOutcome.accepted, command);
      case CommandType.recruitArmy:
        return _recruit(command, actor);
      case CommandType.festival:
        return ProvinceOrders.festival(this, command, actor);
      case CommandType.assimilate:
        return ProvinceOrders.assimilate(this, command, actor);
      case CommandType.investEconomy:
        return ProvinceOrders.invest(this, command, actor, infrastructure: false);
      case CommandType.investInfrastructure:
        return ProvinceOrders.invest(this, command, actor, infrastructure: true);
      case CommandType.plunder:
        return ProvinceOrders.plunder(this, command, actor);
      case CommandType.genocide:
        return ProvinceOrders.genocide(this, command, actor);
      case CommandType.abandonProvince:
        return ProvinceOrders.abandon(this, command, actor);
      case CommandType.recruitQueue:
        return ProvinceOrders.enqueueRecruit(this, command, actor);
      case CommandType.cancelRecruit:
        return ProvinceOrders.cancelRecruit(this, command, actor);
      case CommandType.moveArmy:
        return _orderMove(command, actor);
      case CommandType.addFrontTile:
      case CommandType.activateFront:
      case CommandType.clearFront:
        return FrontSystem.edit(this, command, actor);
      case CommandType.stopArmy:
        return MovementSystem.stop(this, command, actor.id);
      case CommandType.setPace:
        return MovementSystem.setPace(this, command, actor.id);
      case CommandType.setRoads:
        return MovementSystem.setRoads(this, command, actor.id);
      case CommandType.suppressUnrest:
        final CommandResult suppressed = UnrestSystem.suppress(this, command, actor.id);
        if (suppressed.outcome == CommandOutcome.accepted) {
          FactionSystem.onUnrestSuppressed(actor);
        }
        return suppressed;
      case CommandType.splitArmy:
        return _splitArmy(command, actor);
      case CommandType.mergeArmies:
        return _mergeArmies(command, actor);
      case CommandType.disbandArmy:
        return _disband(command, actor);
      case CommandType.fileCourtCase:
        return InternationalCourt.file(this, command, actor.id);
      case CommandType.imposeSanctions:
        return TradeSystem.impose(this, command, actor.id);
      case CommandType.liftSanctions:
        return TradeSystem.lift(this, command, actor.id);
      case CommandType.signTradePact:
        return TradeSystem.signPact(this, command, actor.id);
      case CommandType.buildMissile:
        return Missiles.build(this, command, actor.id);
      case CommandType.launchMissile:
        return Missiles.launch(this, command, actor.id);
      case CommandType.assignGeneral:
        return _assignGeneral(command, actor);
      case CommandType.setStance:
        return _setStance(command, actor);
      case CommandType.setTaxRate:
        if (command.amount < 0 || command.amount > 100) {
          return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
        }
        if (actor.taxRate != command.amount) {
          FactionSystem.onTaxSet(actor, command.amount);
        }
        actor.taxRate = command.amount;
        return CommandResult(CommandOutcome.accepted, command);
      case CommandType.buildFortification:
        return _buildFort(command, actor);
      case CommandType.buildBuilding:
        return _buildStructure(command, actor);
      case CommandType.toggleSelectProvince:
        return _toggleSelection(command, actor);
      case CommandType.clearSelection:
        world.selectedProvinces.clear();
        return CommandResult(CommandOutcome.accepted, command);
      case CommandType.batchBuild:
        return _batchBuild(command, actor);
      case CommandType.fundNuclearProgramme:
        return _fundNuclear(command, actor);
      case CommandType.nuclearStrike:
        return _nuclearStrike(command, actor);
      case CommandType.acceptSubmission:
        return _answerDemand(command, actor, true);
      case CommandType.refuseSubmission:
        return _answerDemand(command, actor, false);
      case CommandType.applyCheat:
        return _applyCheat(command, actor);
      case CommandType.refusePeace:
        return _answerPeaceOffer(command, actor, false);
      case CommandType.toggleAutomation:
        if (command.amount == 1) {
          actor.autoBuild = !actor.autoBuild;
        } else if (command.amount == 2) {
          actor.autoArmy = !actor.autoArmy;
        } else {
          return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
        }
        return CommandResult(CommandOutcome.accepted, command);
      case CommandType.buyTanks:
        return _buyEquipment(command, actor, true);
      case CommandType.buyPlanes:
        return _buyEquipment(command, actor, false);
      case CommandType.setGovernment:
        return _setGovernment(command, actor);
      case CommandType.appointMinister:
        return _appointMinister(command, actor);
      case CommandType.declareWar:
        final CommandResult war = DiplomacySystem.declareWar(this, command, actor);
        if (war.outcome == CommandOutcome.accepted) FactionSystem.onWarDeclared(actor);
        return war;
      case CommandType.improveRelations:
        return DiplomacySystem.improveRelations(this, command, actor);
      case CommandType.propaganda:
        return DiplomacySystem.propaganda(this, command, actor);
      case CommandType.openEmbassy:
        return DiplomacySystem.openEmbassy(this, command, actor);
      case CommandType.closeEmbassy:
        return DiplomacySystem.closeEmbassy(this, command, actor);
      case CommandType.mediate:
        return DiplomacySystem.mediate(this, command, actor);
      case CommandType.callElection:
        return ElectionSystem.callEarly(this, command, actor);
      case CommandType.addressPress:
        return PressSystem.address(this, command, actor);
      case CommandType.muzzlePress:
        return PressSystem.muzzle(this, command, actor);
      case CommandType.setInterestRate:
        return CentralBank.setRate(this, command, actor);
      case CommandType.setTariff:
        return Customs.setTariff(this, command, actor);
      case CommandType.setProvinceOwner:
        return WorldEditor.setOwner(this, command, actor);
      case CommandType.setProvinceStats:
        return WorldEditor.setStats(this, command, actor);
      case CommandType.setSocietySpend:
        return Society.setSpend(this, command, actor);
      case CommandType.giftCharacter:
        return Betrayal.gift(this, command, actor);
      case CommandType.convertFactory:
        return Industry.convert(this, command, actor);
      case CommandType.answerCard:
        return DecisionCards.answer(this, command, actor);
      case CommandType.cyberAttack:
        return CyberSystem.attack(this, command, actor);
      case CommandType.offerPeace:
        return DiplomacySystem.offerPeace(this, command, actor);
      case CommandType.claimProvince:
        return Claims.declare(this, command, actor);
      case CommandType.startFocus:
        return FocusSystem.start(this, command, actor);
      case CommandType.acceptPeace:
        if (actor.pendingPeaceFrom != Subjects.noOverlord) {
          return _answerPeaceOffer(command, actor, true);
        }
        return DiplomacySystem.acceptPeace(this, command, actor);
      case CommandType.proposeAlliance:
        return DiplomacySystem.proposeAlliance(this, command, actor);
      case CommandType.acceptAlliance:
        return DiplomacySystem.acceptAlliance(this, command, actor);
      case CommandType.breakTreaty:
        return DiplomacySystem.breakTreaty(this, command, actor);
      case CommandType.offerTribute:
        return DiplomacySystem.offerTribute(this, command, actor);
      case CommandType.demandSubmission:
        return DiplomacySystem.demandSubmission(this, command, actor);
      case CommandType.inviteAlliance:
        return DiplomacySystem.inviteToAlliance(this, command, actor);
      case CommandType.establishTradeRoute:
        return _establishTradeRoute(command, actor);
      case CommandType.dissolveTradeRoute:
        return _dissolveTradeRoute(command, actor);
      case CommandType.aidAlly:
        return DiplomacySystem.aidAlly(this, command, actor);
      case CommandType.lendToNation:
        return DebtSystem.lend(this, command, actor);
      case CommandType.takeImfLoan:
        return DebtSystem.imfLoan(this, command, actor);
      case CommandType.buildBase:
        return BaseSystem.build(this, command, actor.id);
      case CommandType.requestBase:
        return BaseSystem.request(this, command, actor.id);
      case CommandType.closeBase:
        return BaseSystem.close(this, command, actor.id);
      case CommandType.buildFleet:
        return NavySystem.build(this, command, actor.id);
      case CommandType.buildAirWing:
        return AirSystem.build(this, command, actor.id);
      case CommandType.startResearch:
        return ResearchSystem.start(this, command, actor.id);
      case CommandType.setAirMission:
        return AirSystem.setMission(this, command, actor.id);
      case CommandType.disbandAirWing:
        return AirSystem.disband(this, command, actor.id);
      case CommandType.moveFleet:
        return NavySystem.move(this, command, actor.id);
      case CommandType.setFleetMission:
        return NavySystem.setMission(this, command, actor.id);
      case CommandType.sailFleet:
        return NavySystem.sail(this, command, actor.id);
      case CommandType.unloadFleet:
        return NavySystem.unload(this, command, actor.id);
      case CommandType.disbandFleet:
        return NavySystem.disband(this, command, actor.id);
      case CommandType.fundRebels:
        return EspionageSystem.fundRebels(this, command, actor);
      case CommandType.runSpyMission:
        return EspionageSystem.runMission(this, command, actor);
      case CommandType.setStandingOrders:
        return _setStandingOrders(command, actor);
      case CommandType.claimNation:
        world.playerNation = command.actor;
        world.events.append(SimEvent(world.tick, EventType.nationClaimed, command.actor, 0, -1, -1,
            command.actor, -1, Visibility.publicAll));
        return CommandResult(CommandOutcome.accepted, command);
      case CommandType.setScenarioGoal:
        actor.goal = ScenarioGoal(
            math.max(0, math.min(255, command.textId)), command.amount, -1);
        return CommandResult(CommandOutcome.accepted, command);
      default:
        return CommandResult(CommandOutcome.rejectedUnknownType, command);
    }
  }

  CommandResult _setGovernment(SimCommand command, NationState actor) {
    if (!Governments.isValid(command.amount)) {
      return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
    }
    final int wanted = command.amount;
    if (actor.government == wanted) {
      return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
    }
    if (actor.treasury < Governments.changeCost) {
      return CommandResult(CommandOutcome.rejectedInsufficientFunds, command);
    }
    actor.treasury -= Governments.changeCost;
    actor.government = wanted;
    actor.stability = math.max(0, actor.stability - Governments.changeStabilityHit);
    world.events.append(SimEvent(world.tick, EventType.governmentChanged, actor.id, 0, -1, -1,
        command.amount, -1, Visibility.forNation(actor.id)));
    return CommandResult(CommandOutcome.accepted, command);
  }

  CommandResult _appointMinister(SimCommand command, NationState actor) {
    if (!Ministries.isValid(command.amount)) {
      return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
    }
    if (actor.treasury < Ministries.appointCost) {
      return CommandResult(CommandOutcome.rejectedInsufficientFunds, command);
    }
    actor.treasury -= Ministries.appointCost;
    actor.ministers[command.amount] =
        Minister(20 + rng.nextUInt() % 75, 30 + rng.nextUInt() % 65);
    world.events.append(SimEvent(world.tick, EventType.ministerAppointed, actor.id, 0, -1, -1,
        command.amount, -1, Visibility.forNation(actor.id)));
    return CommandResult(CommandOutcome.accepted, command);
  }

  CommandResult _select(SimCommand command) {
    if (command.provinceId < 0 || command.provinceId >= map.provinceCount) {
      return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
    }
    world.selectedProvince = command.provinceId;
    world.events.append(SimEvent(world.tick, EventType.provinceSelected, command.actor, 0,
        command.provinceId, -1, world.provinces[command.provinceId].controller, -1,
        Visibility.forPlayer(command.actor)));
    return CommandResult(CommandOutcome.accepted, command);
  }

  static (int, int) recruitQuote(SimulationConfig config, int strength) {
    int size = strength > 0 ? strength : config.startingArmyStrength;
    if (size > config.maxRecruitPerOrder) size = config.maxRecruitPerOrder;
    return (size * config.recruitCostPerThousand, size);
  }

  CommandResult _recruit(SimCommand command, NationState actor) {
    final int province =
        command.provinceId >= 0 ? command.provinceId : actor.capitalProvince;
    if (province < 0 || province >= map.provinceCount) {
      return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
    }
    final ProvinceState state = world.provinces[province];
    if (state.controller != actor.id) {
      return CommandResult(CommandOutcome.rejectedNotAllowed, command);
    }
    int strength = math.max(1, command.amount > 0 ? command.amount : config.startingArmyStrength);
    if (strength > config.maxRecruitPerOrder) strength = config.maxRecruitPerOrder;
    final (int cost, int manpowerCost) = recruitQuote(config, strength);
    if (actor.treasury < cost || actor.manpower < manpowerCost) {
      return CommandResult(CommandOutcome.rejectedInsufficientFunds, command);
    }

    actor.treasury -= cost;
    actor.manpower -= manpowerCost;
    int generalId = -1;
    if (command.textId > 0) {
      bool mine = false;
      for (int g = 0; g < world.generals.length; g++) {
        if (world.generals[g].id == command.textId && world.generals[g].nation == actor.id) {
          mine = true;
        }
      }
      bool taken = false;
      for (int a = 0; a < world.armies.length; a++) {
        if (world.armies[a].generalId == command.textId) taken = true;
      }
      if (mine && !taken) generalId = command.textId;
    }
    final Army army = Army()
      ..id = world.nextArmyId++
      ..nation = actor.id
      ..provinceId = province
      ..strength = strength
      ..morale = 70
      ..supply = state.supplyLevel
      ..stance = ArmyStance.defensive
      ..moveTarget = -1
      ..generalId = generalId
      ..fuel = Army.fuelCapacity
      ..createdTick = world.tick;
    world.armies.add(army);
    actor.armyIds.add(army.id);
    world.events.append(SimEvent(world.tick, EventType.armyRecruited, actor.id, 0, province,
        army.id, strength, -1, Visibility.publicAll));
    return CommandResult(CommandOutcome.accepted, command, army.id);
  }

  CommandResult _splitArmy(SimCommand command, NationState actor) {
    final Army? army = world.armyById(command.armyId);
    if (army == null || army.nation != actor.id) {
      return CommandResult(CommandOutcome.rejectedNoSuchArmy, command);
    }
    final int share = command.amount;
    if (share <= 0 || share >= 100) {
      return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
    }
    final int take = army.strength * share ~/ 100;
    if (take < 1 || army.strength - take < 1) {
      return CommandResult(CommandOutcome.rejectedNotAllowed, command);
    }
    final ProvinceState province = world.provinces[army.provinceId];
    final Army detachment = Army()
      ..id = world.nextArmyId++
      ..nation = actor.id
      ..provinceId = army.provinceId
      ..strength = take
      ..morale = army.morale
      ..supply = army.supply
      ..stance = army.stance
      ..moveTarget = -1
      ..generalId = -1
      ..createdTick = world.tick
      ..tanks = army.tanks * share ~/ 100
      ..planes = 0;
    army.strength -= take;
    army.tanks -= detachment.tanks;
    world.armies.add(detachment);
    actor.armyIds.add(detachment.id);
    world.events.append(SimEvent(world.tick, EventType.armyRecruited, actor.id, 0, province.id,
        detachment.id, take, -1, Visibility.publicAll));
    return CommandResult(CommandOutcome.accepted, command, detachment.id);
  }

  CommandResult _orderMove(SimCommand command, NationState actor) {
    final Army? army = world.armyById(command.armyId);
    if (army == null || army.nation != actor.id) {
      return CommandResult(CommandOutcome.rejectedNoSuchArmy, command);
    }
    final General? refusing = _generalOf(army);
    if (refusing != null && refusing.refused) {
      world.events.append(SimEvent(world.tick, EventType.generalRefused, actor.id, 0,
          army.provinceId, army.id, refusing.id, -1, Visibility.forNation(actor.id)));
      return CommandResult(CommandOutcome.rejectedNotAllowed, command);
    }
    final int target = command.provinceId;
    if (target < 0 || target >= map.provinceCount) {
      return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
    }
    if (!MovementSystem.canReach(this, army.provinceId, target)) {
      return CommandResult(CommandOutcome.rejectedNotAllowed, command);
    }
    if (!map.areAdjacent(army.provinceId, target) &&
        !NavySystem.seaControl(this, target, actor.id)) {
      return CommandResult(CommandOutcome.rejectedNotAllowed, command);
    }
    if (!MovementSystem.mayEnter(world, actor.id, target)) {
      return CommandResult(CommandOutcome.rejectedNotAtWar, command);
    }
    army.frontTile = -1;
    army.moveTarget = target;
    army.moveProgress = 0;
    return CommandResult(CommandOutcome.accepted, command, army.id);
  }

  General? _generalOf(Army army) {
    if (army.generalId <= 0) return null;
    for (int i = 0; i < world.generals.length; i++) {
      if (world.generals[i].id == army.generalId) return world.generals[i];
    }
    return null;
  }

  CommandResult _mergeArmies(SimCommand command, NationState actor) {
    final Army? first = world.armyById(command.armyId);
    final Army? second = world.armyById(command.textId);
    if (first == null ||
        second == null ||
        first.nation != actor.id ||
        second.nation != actor.id) {
      return CommandResult(CommandOutcome.rejectedNoSuchArmy, command);
    }
    if (first.provinceId != second.provinceId) {
      return CommandResult(CommandOutcome.rejectedNotAllowed, command);
    }
    first.strength += second.strength;
    first.morale = math.max(first.morale, second.morale);
    world.armies.remove(second);
    actor.armyIds.remove(second.id);
    world.events.append(SimEvent(world.tick, EventType.armyMerged, actor.id, 0, first.provinceId,
        first.id, second.strength, -1, Visibility.publicAll));
    return CommandResult(CommandOutcome.accepted, command, first.id);
  }

  CommandResult _disband(SimCommand command, NationState actor) {
    final Army? army = world.armyById(command.armyId);
    if (army == null || army.nation != actor.id) {
      return CommandResult(CommandOutcome.rejectedNoSuchArmy, command);
    }
    world.armies.remove(army);
    actor.armyIds.remove(army.id);
    actor.manpower += army.strength ~/ 2;
    world.events.append(SimEvent(world.tick, EventType.armyDisbanded, actor.id, 0,
        army.provinceId, army.id, army.strength, -1, Visibility.publicAll));
    return CommandResult(CommandOutcome.accepted, command);
  }

  CommandResult _assignGeneral(SimCommand command, NationState actor) {
    final Army? army = world.armyById(command.armyId);
    if (army == null || army.nation != actor.id) {
      return CommandResult(CommandOutcome.rejectedNoSuchArmy, command);
    }
    General? general;
    for (int i = 0; i < world.generals.length; i++) {
      if (world.generals[i].id == command.textId && world.generals[i].nation == actor.id) {
        general = world.generals[i];
        break;
      }
    }
    if (general == null) {
      return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
    }
    army.generalId = general.id;
    world.events.append(SimEvent(world.tick, EventType.generalAppointed, actor.id, 0,
        army.provinceId, army.id, general.id, -1, Visibility.publicAll));
    return CommandResult(CommandOutcome.accepted, command, army.id);
  }

  CommandResult _setStance(SimCommand command, NationState actor) {
    final Army? army = world.armyById(command.armyId);
    if (army == null || army.nation != actor.id) {
      return CommandResult(CommandOutcome.rejectedNoSuchArmy, command);
    }
    army.stance = math.max(0, math.min(3, command.amount));
    return CommandResult(CommandOutcome.accepted, command, army.id);
  }

  CommandResult _buildStructure(SimCommand command, NationState actor) {
    final int provinceId = command.provinceId;
    if (provinceId < 0 || provinceId >= world.provinces.length) {
      return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
    }
    final ProvinceState province = world.provinces[provinceId];
    if (province.controller != actor.id) {
      return CommandResult(CommandOutcome.rejectedNotAllowed, command);
    }
    final int kind = command.amount;
    final BuildingSpec? spec = Buildings.of(kind);
    if (spec == null) return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
    if (province.building != 0 && province.buildProgress < 100) {
      return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
    }
    if (spec.needsCoast && !map.provinces[provinceId].isCoastal) {
      return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
    }
    if (actor.treasury < spec.cost) {
      return CommandResult(CommandOutcome.rejectedInsufficientFunds, command);
    }
    actor.treasury -= spec.cost;
    province.building = kind;
    province.buildProgress = 0;
    world.events.append(SimEvent(world.tick, EventType.buildingStarted, actor.id, 0, provinceId,
        -1, kind, -1, Visibility.publicAll));
    return CommandResult(CommandOutcome.accepted, command);
  }

  CommandResult _toggleSelection(SimCommand command, NationState actor) {
    final int provinceId = command.provinceId;
    if (provinceId < 0 || provinceId >= world.provinces.length) {
      return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
    }
    if (world.provinces[provinceId].controller != actor.id) {
      return CommandResult(CommandOutcome.rejectedNotAllowed, command);
    }
    if (!world.selectedProvinces.remove(provinceId)) world.selectedProvinces.add(provinceId);
    world.selectedProvinces.sort();
    return CommandResult(CommandOutcome.accepted, command);
  }

  CommandResult _batchBuild(SimCommand command, NationState actor) {
    final BuildingSpec? spec = Buildings.of(command.amount);
    if (spec == null) return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
    if (world.selectedProvinces.isEmpty) {
      return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
    }
    CommandResult? firstRefusal;
    bool any = false;
    for (int i = 0; i < world.selectedProvinces.length; i++) {
      final int provinceId = world.selectedProvinces[i];
      if (provinceId < 0 || provinceId >= world.provinces.length) continue;
      final ProvinceState province = world.provinces[provinceId];
      if (province.controller != actor.id) continue;
      if (province.building != 0 && province.buildProgress < 100) continue;
      if (spec.needsCoast && !map.provinces[provinceId].isCoastal) continue;
      if (actor.treasury < spec.cost) {
        firstRefusal ??= CommandResult(CommandOutcome.rejectedInsufficientFunds, command);
        continue;
      }
      actor.treasury -= spec.cost;
      province.building = spec.kind;
      province.buildProgress = 0;
      world.events.append(SimEvent(world.tick, EventType.buildingStarted, actor.id, 0, provinceId,
          -1, spec.kind, -1, Visibility.publicAll));
      any = true;
    }
    if (any) return CommandResult(CommandOutcome.accepted, command);
    return firstRefusal ?? CommandResult(CommandOutcome.rejectedInvalidTarget, command);
  }

  void _tradeRoutesMonthly(Simulation simulation) {
    final WorldState world = simulation.world;
    for (int n = 1; n < world.nations.length; n++) {
      final NationState nation = world.nations[n];
      int routeIncome = 0;
      for (final int targetNation in nation.tradeRoutes) {
        if (targetNation >= world.nations.length) continue;
        final NationState target = world.nations[targetNation];
        if (target.isDefeated) continue;
        if (nation.isAtWarWith(targetNation)) {
          // Route disrupted by war
          nation.tradeRoutes.remove(targetNation);
          continue;
        }
        // Fixed income per route
        routeIncome += 10;
      }
      // tradeIncome is the chokepoints' money, as in the C# NationState; the
      // route money is its own figure so it cannot overwrite it
      nation.routeIncome = routeIncome;
    }
  }

  CommandResult _applyCheat(SimCommand command, NationState actor) {
    if (!world.cheatsEnabled) {
      return CommandResult(CommandOutcome.rejectedNotAllowed, command);
    }
    final int value = command.textId;
    if (!Cheats.valueValid(command.amount, value)) {
      return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
    }
    switch (command.amount) {
      case Cheats.money:
        actor.treasury = math.min(config.maxTreasury, actor.treasury + value);
        break;
      case Cheats.manpower:
        actor.manpower += math.max(1, value ~/ 1000);
        break;
      case Cheats.stability:
        actor.stability = math.max(0, math.min(100, value));
        break;
      case Cheats.finishBuilds:
        int left = value;
        for (int i = 0; i < world.provinces.length && left > 0; i++) {
          final ProvinceState province = world.provinces[i];
          if (province.controller != actor.id) continue;
          if (province.building == 0) continue;
          if (province.buildProgress >= 100) continue;
          province.buildProgress = 100;
          left--;
        }
        break;
      default:
        return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
    }
    world.events.append(SimEvent(world.tick, EventType.cheatApplied, actor.id, 0, -1, -1,
        command.amount, -1, Visibility.forNation(actor.id)));
    return CommandResult(CommandOutcome.accepted, command);
  }

  CommandResult _answerPeaceOffer(SimCommand command, NationState actor, bool accept) {
    if (actor.pendingPeaceFrom == Subjects.noOverlord) {
      return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
    }
    final NationState? offerer = world.nation(actor.pendingPeaceFrom);
    actor.pendingPeaceFrom = Subjects.noOverlord;
    actor.peaceExpiresTick = 0;
    if (offerer == null || offerer.isDefeated) {
      return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
    }
    if (accept && actor.isAtWarWith(offerer.id)) {
      DiplomacySystem.signPeace(this, actor.id, offerer.id);
    } else if (!accept) {
      offerer.grievances[actor.id] = math.min(255, offerer.grievances[actor.id] + 30);
      world.events.append(SimEvent(world.tick, EventType.peaceRefused, actor.id, offerer.id, -1,
          -1, 0, -1, Visibility.publicAll));
    } else {
      return CommandResult(CommandOutcome.rejectedNotAtWar, command);
    }
    return CommandResult(CommandOutcome.accepted, command);
  }

  CommandResult _answerDemand(SimCommand command, NationState actor, bool accept) {
    if (actor.pendingDemandFrom == Subjects.noOverlord) {
      return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
    }
    final NationState? demander = world.nation(actor.pendingDemandFrom);
    actor.pendingDemandFrom = Subjects.noOverlord;
    actor.demandExpiresTick = 0;
    if (demander == null || demander.isDefeated) {
      return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
    }
    if (accept) {
      actor.subject = SubjectKind.vassal;
      actor.overlord = demander.id;
      actor.grievances[demander.id] = math.min(255, actor.grievances[demander.id] + 40);
      if (actor.isAtWarWith(demander.id)) {
        DiplomacySystem.signPeace(this, actor.id, demander.id);
      }
    } else {
      demander.grievances[actor.id] = math.min(255, demander.grievances[actor.id] + 60);
      actor.stability = math.max(0, actor.stability - 5);
    }
    world.events.append(SimEvent(world.tick, EventType.submissionAnswered, actor.id, demander.id,
        -1, -1, accept ? SubjectKind.vassal : 0, -1, Visibility.publicAll));
    return CommandResult(CommandOutcome.accepted, command);
  }

  CommandResult _establishTradeRoute(SimCommand command, NationState actor) {
    final targetNation = command.targetNation;
    if (targetNation <= 0 || targetNation >= world.nations.length) {
      return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
    }
    final NationState target = world.nations[targetNation];
    if (target.isDefeated) {
      return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
    }
    if (actor.isAtWarWith(targetNation)) {
      return CommandResult(CommandOutcome.rejectedAtWar, command);
    }
    if (target.isAtWarWith(actor.id)) {
      return CommandResult(CommandOutcome.rejectedAtWar, command);
    }
    actor.addTradeRoute(targetNation);
    target.addTradeRoute(actor.id);
    world.events.append(SimEvent(world.tick, EventType.tradeRouteEstablished, actor.id, targetNation,
        -1, -1, actor.id, -1, Visibility.forNation(actor.id)));
    return CommandResult(CommandOutcome.accepted, command);
  }

  CommandResult _dissolveTradeRoute(SimCommand command, NationState actor) {
    final targetNation = command.targetNation;
    if (targetNation <= 0 || targetNation >= world.nations.length) {
      return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
    }
    actor.removeTradeRoute(targetNation);
    world.events.append(SimEvent(world.tick, EventType.tradeRouteDissolved, actor.id, targetNation,
        -1, -1, actor.id, -1, Visibility.forNation(actor.id)));
    return CommandResult(CommandOutcome.accepted, command);
  }

  CommandResult _buyEquipment(SimCommand command, NationState actor, bool tanks) {
    final Army? army = world.armyById(command.armyId);
    if (army == null || army.nation != actor.id) {
      return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
    }
    final int cost = tanks ? Armament.tankCost : Armament.planeCost;
    final int max = tanks ? Armament.maxTanks : Armament.maxPlanes;
    if ((tanks ? army.tanks : army.planes) >= max) {
      return CommandResult(CommandOutcome.rejectedNotAllowed, command);
    }
    if (!Armament.hasMilitaryIndustry(world, actor.id)) {
      return CommandResult(CommandOutcome.rejectedNotAllowed, command);
    }
    if (actor.treasury < cost) {
      return CommandResult(CommandOutcome.rejectedInsufficientFunds, command);
    }
    actor.treasury -= cost;
    if (tanks) {
      army.tanks++;
    } else {
      army.planes++;
    }
    world.events.append(SimEvent(world.tick, EventType.equipmentPurchased, actor.id, 0,
        army.provinceId, army.id, tanks ? army.tanks : army.planes, -1,
        Visibility.forNation(actor.id)));
    return CommandResult(CommandOutcome.accepted, command);
  }

  CommandResult _fundNuclear(SimCommand command, NationState actor) {
    final (bool ok, String _) = Nuclear.prerequisiteMet(world, actor);
    if (!ok) return CommandResult(CommandOutcome.rejectedNotAllowed, command);
    if (actor.treasury < Nuclear.fundCost) {
      return CommandResult(CommandOutcome.rejectedInsufficientFunds, command);
    }
    actor.treasury -= Nuclear.fundCost;
    final int before = actor.nuclearProgress;
    actor.nuclearProgress =
        math.min(Nuclear.readyAt, actor.nuclearProgress + Nuclear.progressPerFunding);
    if (before < Nuclear.readyAt && actor.nuclearProgress >= Nuclear.readyAt) {
      actor.hasWarhead = true;
      world.events.append(SimEvent(world.tick, EventType.nuclearProgrammeFunded, actor.id, 0, -1,
          -1, Nuclear.readyAt, -1, Visibility.publicAll));
    } else {
      world.events.append(SimEvent(world.tick, EventType.nuclearProgrammeFunded, actor.id, 0, -1,
          -1, actor.nuclearProgress, -1, Visibility.forNation(actor.id)));
    }
    return CommandResult(CommandOutcome.accepted, command);
  }

  CommandResult _nuclearStrike(SimCommand command, NationState actor) {
    final int provinceId = command.provinceId;
    if (provinceId < 0 || provinceId >= world.provinces.length) {
      return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
    }
    if (!actor.hasWarhead) return CommandResult(CommandOutcome.rejectedNotAllowed, command);
    final ProvinceState province = world.provinces[provinceId];
    final NationState? victim = world.nation(province.controller);
    if (victim == null || victim.id == actor.id) {
      return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
    }
    if (!actor.isAtWarWith(victim.id)) {
      return CommandResult(CommandOutcome.rejectedNotAtWar, command);
    }

    actor.hasWarhead = false;
    actor.nuclearProgress = 0;
    province.building = 0;
    province.buildProgress = 0;
    province.fortification = 0;
    province.population = math.max(1, province.population ~/ 2);
    province.unrest = math.min(100, province.unrest + 50);
    victim.grievances[actor.id] = 255;
    victim.stability = math.max(0, victim.stability - 20);
    for (int i = 1; i < world.nations.length; i++) {
      final NationState other = world.nations[i];
      if (other.id == actor.id) continue;
      other.grievances[actor.id] = math.min(255, other.grievances[actor.id] + 60);
    }
    world.events.append(SimEvent(world.tick, EventType.nuclearStrike, actor.id, victim.id,
        provinceId, -1, province.population, -1, Visibility.publicAll));
    return CommandResult(CommandOutcome.accepted, command);
  }

  CommandResult _buildFort(SimCommand command, NationState actor) {
    const int cost = 30;
    if (command.provinceId < 0 || command.provinceId >= map.provinceCount) {
      return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
    }
    final ProvinceState province = world.provinces[command.provinceId];
    if (province.controller != actor.id) {
      return CommandResult(CommandOutcome.rejectedNotAllowed, command);
    }
    if (province.fortification >= 10) {
      return CommandResult(CommandOutcome.rejectedNotAllowed, command);
    }
    if (actor.treasury < cost) {
      return CommandResult(CommandOutcome.rejectedInsufficientFunds, command);
    }
    actor.treasury -= cost;
    province.fortification++;
    world.events.append(SimEvent(world.tick, EventType.fortificationBuilt, actor.id, 0,
        province.id, -1, province.fortification, -1, Visibility.publicAll));
    return CommandResult(CommandOutcome.accepted, command);
  }

  CommandResult _setStandingOrders(SimCommand command, NationState actor) {
    actor.standing.attackWhenStronger = (command.amount & 1) != 0;
    actor.standing.recruitWhenRich = (command.amount & 2) != 0;
    actor.standing.defend = (command.amount & 4) != 0;
    actor.standing.aggressionOverride = (command.amount >> 8) & 0xFF;
    world.events.append(SimEvent(world.tick, EventType.standingOrdersUpdated, actor.id, 0, -1,
        -1, command.amount, -1, Visibility.forNation(actor.id)));
    return CommandResult(CommandOutcome.accepted, command);
  }

  // ------------------------------------------------------------------ the clock

  int advanceTo(int targetTick, [bool respectAutoPause = true]) {
    int simulated = 0;
    while (world.tick < targetTick) {
      if (respectAutoPause && world.paused) break;
      final int before = world.events.count;
      advanceOneTick();
      simulated++;
      if (respectAutoPause && _autoPaused(before)) break;
    }
    return simulated;
  }

  bool _autoPaused(int firstEventOfTick) {
    for (int i = firstEventOfTick; i < world.events.count; i++) {
      final SimEvent evt = world.events[i];
      if (!evt.visibility.isVisibleTo(world.playerNation)) continue;
      switch (evt.type) {
        case EventType.warDeclared:
          if (evt.target == world.playerNation) {
            world.paused = true;
            return true;
          }
          break;
        case EventType.provinceOccupied:
        case EventType.nationDefeated:
        case EventType.coup:
          if (evt.target == world.playerNation) {
            world.paused = true;
            return true;
          }
          break;
      }
    }
    return false;
  }

  void advanceOneTick() {
    world.tick++;
    MovementSystem.tick(this);
    if (world.tick % GameTime.ticksPerDay == 0) FrontSystem.tick(this);
    NavySystem.tick(this);
    AirSystem.tick(this);
    CombatSystem.tick(this);
    if (world.tick % config.supplyRecalcTicks == 0) SupplySystem.recalculate(this);
    if (world.tick % config.aiDecisionTicks == 0) UtilityBrain.runAll(this);
    if (world.tick % config.economyTicks == 0) EconomySystem.monthly(this);
    if (world.tick % config.economyTicks == 0) _tradeRoutesMonthly(this);
    if (world.tick % config.economyTicks == 0) ResearchSystem.monthly(this);
    if (world.tick % config.economyTicks == 0) DiplomacySystem.monthlyDrift(this);
    if (world.tick % config.economyTicks == 0) PressSystem.monthly(world);
    if (world.tick % config.economyTicks == 0) CentralBank.monthly(world);
    if (world.tick % config.economyTicks == 0) Customs.monthly(world, map);
    if (world.tick % config.economyTicks == 0) Resources.monthly(this);
    if (world.tick % config.economyTicks == 0) Society.monthly(this);
    if (world.tick % config.economyTicks == 0) ProvinceOrders.monthly(this);
    if (world.tick % config.economyTicks == 0) Betrayal.monthly(this);
    if (world.tick % config.economyTicks == 0) AllyBetrayal.monthly(this);
    if (world.tick % config.economyTicks == 0) FocusSystem.monthly(this);
    if (world.tick % config.economyTicks == 0) FactionSystem.tick(this);
    if (world.tick % config.economyTicks == 0) {
      DecisionCards.monthly(this);
      PeopleMemory.monthly(this);
    }
    if (world.tick % config.situationCheckTicks == 0) SituationSystem.check(this);
    PoliticsSystem.tick(this);
    UnrestSystem.daily(this);
    if (world.tick % GameTime.ticksPerDay == 0) occupation.OccupationResistance.daily(this);
    for (int e = 1; e < world.nations.length; e++) {
      ElectionSystem.step(this, world.nations[e]);
    }
    world.rngState = rng.state;
  }
}
