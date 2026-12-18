// Port of src/GrandStrategy.Sim/Science/Research.cs.
import '../commands.dart';
import '../economy/buildings.dart';
import '../sim_events.dart';
import '../sim_model.dart';
import '../simulation.dart';
import '../world/society.dart';

class Techs {
  static const int infantryWeapons = 1;
  static const int artilleryDoctrine = 2;
  static const int armour = 3;
  static const int fighterAircraft = 4;
  static const int radar = 5;
  static const int assemblyLine = 6;
  static const int syntheticFuel = 7;
  static const int logistics = 8;
  static const int motorisedInfantry = 9;
  static const int navalDoctrine = 10;
  static const int tradeNetworks = 11;
  static const int publicSchools = 12;
  static const int universities = 13;
  static const int researchCouncil = 14;

  static const List<TechDefinition> all = [
    TechDefinition(id: infantryWeapons, name: 'Improved Infantry Weapons', nameArabic: 'تسليح المشاة', category: 'Army', categoryArabic: 'الجيش', cost: 60, requires: 0, effect: '+6% army power', effectArabic: '+6% قوة الجيش', short: 'Infantry'),
    TechDefinition(id: artilleryDoctrine, name: 'Artillery Doctrine', nameArabic: 'عقيدة المدفعية', category: 'Army', categoryArabic: 'الجيش', cost: 90, requires: infantryWeapons, effect: '+8% army power', effectArabic: '+8% قوة الجيش', short: 'Artillery'),
    TechDefinition(id: armour, name: 'Armour', nameArabic: 'المدرعات', category: 'Army', categoryArabic: 'الجيش', cost: 130, requires: artilleryDoctrine, effect: '+10% army power', effectArabic: '+10% قوة الجيش', short: 'Armour'),
    TechDefinition(id: motorisedInfantry, name: 'Motorised Infantry', nameArabic: 'مشاة آليات', category: 'Army', categoryArabic: 'الجيش', cost: 110, requires: infantryWeapons, effect: '+5% army power', effectArabic: '+5% قوة الجيش', short: 'Motorised'),
    TechDefinition(id: fighterAircraft, name: 'Fighter Aircraft', nameArabic: 'طائرات مقاتلة', category: 'Air', categoryArabic: 'الجو', cost: 100, requires: 0, effect: '+4% army power, +10% in the air', effectArabic: '+4% قوة الجيش، +10% في الجو', short: 'Fighters'),
    TechDefinition(id: radar, name: 'Radar', nameArabic: 'الرادار', category: 'Air', categoryArabic: 'الجو', cost: 110, requires: fighterAircraft, effect: '+5% army power', effectArabic: '+5% قوة الجيش', short: 'Radar'),
    TechDefinition(id: navalDoctrine, name: 'Naval Doctrine', nameArabic: 'عقيدة بحرية', category: 'Navy', categoryArabic: 'البحر', cost: 120, requires: 0, effect: '+6% navy power', effectArabic: '+6% قوة البحرية', short: 'Navy'),
    TechDefinition(id: assemblyLine, name: 'Assembly Line', nameArabic: 'خط التجميع', category: 'Industry', categoryArabic: 'الاقتصاد', cost: 100, requires: 0, effect: '+8% income', effectArabic: '+8% الدخل', short: 'Assembly Line'),
    TechDefinition(id: syntheticFuel, name: 'Synthetic Fuel', nameArabic: 'وقود صناعي', category: 'Industry', categoryArabic: 'الاقتصاد', cost: 140, requires: assemblyLine, effect: '+6% income', effectArabic: '+6% الدخل', short: 'Synthetic Fuel'),
    TechDefinition(id: tradeNetworks, name: 'Trade Networks', nameArabic: 'شبكات التجارة', category: 'Industry', categoryArabic: 'الاقتصاد', cost: 120, requires: assemblyLine, effect: '+6% income', effectArabic: '+6% الدخل', short: 'Trade'),
    TechDefinition(id: publicSchools, name: 'Public Schools', nameArabic: 'مدارس عامة', category: 'Civilian', categoryArabic: 'مدني', cost: 70, requires: 0, effect: '+1 research point a month', effectArabic: '+1 نقطة بحث شهريًا', short: 'Schools'),
    TechDefinition(id: universities, name: 'Universities', nameArabic: 'جامعات', category: 'Civilian', categoryArabic: 'مدني', cost: 150, requires: publicSchools, effect: '+2 research points a month', effectArabic: '+2 نقطة بحث شهريًا', short: 'Universities'),
    TechDefinition(id: logistics, name: 'Logistics', nameArabic: 'الإمداد', category: 'Civilian', categoryArabic: 'مدني', cost: 120, requires: 0, effect: '+1 supply hop', effectArabic: '+1 خط إمداد', short: 'Logistics'),
    TechDefinition(id: researchCouncil, name: 'National Research Council', nameArabic: 'مجلس البحث القومي', category: 'Science', categoryArabic: 'العلوم', cost: 260, requires: universities, effect: '+5% income, +4% army power, +2 research points a month', effectArabic: '+5% الدخل، +4% قوة الجيش، +2 نقطة بحث شهريًا', short: 'Council'),
  ];

  static TechDefinition? get(int id) {
    for (int i = 0; i < all.length; i++) {
      if (all[i].id == id) return all[i];
    }
    return null;
  }

  static int get count => all.length;
}

class TechDefinition {
  final int id;
  final String name;
  final String category;
  final int cost;
  final int requires;
  final String effect;
  final String short;
  final String nameArabic;
  final String effectArabic;
  final String categoryArabic;

  const TechDefinition({
    required this.id,
    required this.name,
    required this.nameArabic,
    required this.category,
    required this.categoryArabic,
    required this.cost,
    required this.requires,
    required this.effect,
    required this.effectArabic,
    required this.short,
  });
}

class ResearchSystem {
  static const int basePointsPerMonth = 4;
  static const int maxPointsPerMonth = 40;

  static int pointsPerMonth(WorldState world, int nation) {
    int factories = 0, provinces = 0;
    for (int i = 0; i < world.provinces.length; i++) {
      final ProvinceState province = world.provinces[i];
      if (province.controller != nation) continue;
      provinces++;
      if (province.building == BuildingKind.civilianFactory) factories++;
    }
    final int literacy = Society.literacyOf(world, nation);
    final int points = basePointsPerMonth + factories + provinces ~/ 20 + researchPoints(world, nation) + literacy ~/ 25;
    return points > maxPointsPerMonth ? maxPointsPerMonth : points;
  }

  static int researchPoints(WorldState world, int nation) {
    final NationState? state = world.nation(nation);
    if (state == null) return 0;
    int points = 0;
    if (has(state, Techs.publicSchools)) points += 1;
    if (has(state, Techs.universities)) points += 2;
    if (has(state, Techs.researchCouncil)) points += 2;
    return points;
  }

  static bool has(NationState? nation, int techId) {
    if (nation == null) return false;
    for (int i = 0; i < nation.techs.length; i++) {
      if (nation.techs[i] == techId) return true;
    }
    return false;
  }

  static bool canStart(NationState? nation, TechDefinition? tech) {
    if (nation == null || tech == null) return false;
    if (has(nation, tech.id)) return false;
    if (tech.requires != 0 && !has(nation, tech.requires)) return false;
    return true;
  }

  static CommandResult start(Simulation simulation, SimCommand command, int actor) {
    final WorldState world = simulation.world;
    final NationState? nation = world.nation(actor);
    if (nation == null) return CommandResult(CommandOutcome.rejectedInvalidActor, command);
    final TechDefinition? tech = Techs.get(command.amount);
    if (tech == null) return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
    if (!canStart(nation, tech)) return CommandResult(CommandOutcome.rejectedNotAllowed, command);
    nation.researchTech = tech.id;
    nation.researchProgress = 0;
    return CommandResult(CommandOutcome.accepted, command);
  }

  static void monthly(Simulation simulation) {
    final WorldState world = simulation.world;
    for (int n = 1; n < world.nations.length; n++) {
      final NationState nation = world.nations[n];
      if (nation.isDefeated) continue;
      TechDefinition? current = Techs.get(nation.researchTech);
      if (current == null || has(nation, current.id)) {
        nation.researchTech = 0;
        nation.researchProgress = 0;
        current = null;
      }
      if (current == null) {
        if (nation.id == world.playerNation) continue;
        final TechDefinition? next = cheapestAvailable(nation);
        if (next == null) continue;
        nation.researchTech = next.id;
        nation.researchProgress = 0;
        current = next;
      }
      nation.researchProgress += pointsPerMonth(world, nation.id);
      if (nation.researchProgress < current.cost) continue;
      nation.techs.add(current.id);
      nation.researchTech = 0;
      nation.researchProgress = 0;
      world.events.append(SimEvent(world.tick, EventType.techCompleted, nation.id, 0, -1, -1, current.id, -1,
          nation.id == world.playerNation ? Visibility.publicAll : Visibility.forNation(nation.id)));
    }
  }

  static TechDefinition? cheapestAvailable(NationState nation) {
    TechDefinition? best;
    for (int i = 0; i < Techs.all.length; i++) {
      final TechDefinition tech = Techs.all[i];
      if (!canStart(nation, tech)) continue;
      if (best == null || tech.cost < best.cost) best = tech;
    }
    return best;
  }

  static double armyMultiplier(WorldState world, int nation) {
    final NationState? state = world.nation(nation);
    if (state == null || state.techs.isEmpty) return 1.0;
    double bonus = 0;
    if (has(state, Techs.infantryWeapons)) bonus += 0.06;
    if (has(state, Techs.artilleryDoctrine)) bonus += 0.08;
    if (has(state, Techs.armour)) bonus += 0.10;
    if (has(state, Techs.fighterAircraft)) bonus += 0.04;
    if (has(state, Techs.radar)) bonus += 0.05;
    if (has(state, Techs.motorisedInfantry)) bonus += 0.05;
    if (has(state, Techs.researchCouncil)) bonus += 0.04;
    return 1.0 + bonus;
  }

  static double airMultiplier(WorldState world, int nation) {
    final NationState? state = world.nation(nation);
    if (state == null) return 1.0;
    return has(state, Techs.fighterAircraft) ? 1.10 : 1.0;
  }

  static double incomeMultiplier(WorldState world, int nation) {
    final NationState? state = world.nation(nation);
    if (state == null || state.techs.isEmpty) return 1.0;
    double bonus = 0;
    if (has(state, Techs.assemblyLine)) bonus += 0.08;
    if (has(state, Techs.syntheticFuel)) bonus += 0.06;
    if (has(state, Techs.tradeNetworks)) bonus += 0.06;
    if (has(state, Techs.researchCouncil)) bonus += 0.05;
    return 1.0 + bonus;
  }

  static double navyMultiplier(WorldState world, int nation) {
    final NationState? state = world.nation(nation);
    if (state == null) return 1.0;
    return has(state, Techs.navalDoctrine) ? 1.06 : 1.0;
  }

  static int extraSupplyHops(WorldState world, int nation) {
    final NationState? state = world.nation(nation);
    return state != null && has(state, Techs.logistics) ? 1 : 0;
  }
}
