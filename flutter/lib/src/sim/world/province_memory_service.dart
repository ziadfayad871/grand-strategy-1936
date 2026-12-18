// Port of src/GrandStrategy.Sim/World/ProvinceMemoryService.cs.
import '../narrative/arabic_text.dart';
import '../sim_model.dart';

class ProvinceHistoryLine {
  int tick = 0;
  String dateText = '';
  String text = '';
  int kind = 0;
  int actor = 0;
  int victim = 0;
}

class ProvinceMemoryService {
  static List<ProvinceHistoryLine> history(WorldState world, int provinceId) {
    final List<ProvinceHistoryLine> lines = [];
    if (provinceId < 0 || provinceId >= world.provinces.length) return lines;
    final ProvinceState province = world.provinces[provinceId];
    for (int i = 0; i < province.memory.length; i++) {
      final ProvinceMemoryEntry entry = province.memory[i];
      final NationState? actor = world.nation(entry.actor);
      final NationState? victim = world.nation(entry.victim);
      lines.add(ProvinceHistoryLine()
        ..tick = entry.tick
        ..dateText = ArabicText.dateAt(entry.tick)
        ..kind = entry.kind
        ..actor = entry.actor
        ..victim = entry.victim
        ..text = _describe(entry.kind, actor, victim, entry.value));
    }
    return lines;
  }

  static String _describe(int kind, NationState? actor, NationState? victim, int value) {
    final String actorName = actor != null ? actor.nameArabic : '';
    final String victimName = victim != null ? victim.nameArabic : '';
    switch (kind) {
      case ProvinceMemoryKind.occupied:
        return 'Occupied by $actorName from $victimName';
      case ProvinceMemoryKind.liberated:
        return 'Liberated from $actorName';
      case ProvinceMemoryKind.battle:
        return 'Battle, ${ArabicText.digits(value)}k dead';
      case ProvinceMemoryKind.massacred:
        return 'Massacre: ${ArabicText.digits(value)} of the population';
      case ProvinceMemoryKind.starved:
        return 'Famine';
      case ProvinceMemoryKind.fortified:
        return 'New fortifications';
      case ProvinceMemoryKind.capitalHeld:
        return 'The capital fell to $actorName';
      default:
        return 'Event';
    }
  }

  static double reputation(WorldState world, int nation) {
    final NationState? state = world.nation(nation);
    if (state == null) return 1.0;
    double score = 1.0 - (state.treatyBreaks * 0.18 + state.allyBetrayals * 0.30);
    for (int i = 0; i < world.nations.length; i++) {
      final NationState? other = world.nations[i];
      if (other == null || other.id == nation) continue;
      score -= other.grievances[nation] / 2000.0;
    }
    return score < 0 ? 0 : (score > 1 ? 1 : score);
  }
}
