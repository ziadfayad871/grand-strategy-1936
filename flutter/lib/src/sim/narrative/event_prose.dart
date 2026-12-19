// Port of src/GrandStrategy.Sim/Narrative/EventProse.cs.
import '../sim_events.dart';
import '../sim_model.dart';
import '../world/focus_tree.dart';
import 'arabic_text.dart';

class DigestLine {
  int tick = 0;
  int kind = 0;
  int provinceId = -1;
  int actor = 0;
  int target = 0;
  int casualties = 0;
  int rounds = 0;
  bool open = false;
  bool occupied = false;
  int occupations = 0;
  int lastActor = 0;
  int lastTarget = 0;
  int holder = 0;
  String text = '';
}

class CampaignStats {
  int warsDeclared = 0;
  int provincesTaken = 0;
  int battlesFought = 0;
  int treatiesBroken = 0;
  int nationsDefeated = 0;
}

class EventProse {
  static CampaignStats stats(List<DigestLine> lines) {
    final CampaignStats stats = CampaignStats();
    for (int i = 0; i < lines.length; i++) {
      switch (lines[i].kind) {
        case EventType.warDeclared:
          stats.warsDeclared++;
          break;
        case EventType.provinceOccupied:
          stats.provincesTaken++;
          break;
        case EventType.battleFought:
          stats.battlesFought++;
          break;
        case EventType.treatyBroken:
          stats.treatiesBroken++;
          break;
        case EventType.nationDefeated:
          stats.nationsDefeated++;
          break;
      }
    }
    return stats;
  }

  static List<DigestLine> digest(
      WorldState world, int fromTick, int toTick, int nation, int maxLines) {
    final List<DigestLine> lines = [];
    final Map<int, DigestLine> battlesByProvince = {};
    final List<SimEvent> events = world.events.between(fromTick, toTick);

    for (int i = 0; i < events.length; i++) {
      final SimEvent evt = events[i];
      if (!evt.visibility.isVisibleTo(nation)) continue;

      if (evt.type == EventType.battleFought) {
        DigestLine? line = battlesByProvince[evt.provinceId];
        if (line == null) {
          line = DigestLine()
            ..tick = evt.tick
            ..kind = EventType.battleFought
            ..provinceId = evt.provinceId
            ..actor = evt.actor
            ..target = evt.target;
          battlesByProvince[evt.provinceId] = line;
          lines.add(line);
        }
        line.rounds++;
        line.casualties += evt.value;
        line.lastActor = evt.actor;
        line.lastTarget = evt.target;
        continue;
      }

      if (evt.type == EventType.provinceOccupied) {
        final DigestLine? battle = battlesByProvince[evt.provinceId];
        if (battle != null && battle.actor == evt.actor) {
          battle.occupied = true;
          battle.occupations++;
          battle.holder = evt.actor;
          continue;
        }
      }

      if (lines.length >= maxLines) continue;
      final String? text = line(world, evt);
      if (text == null) continue;
      lines.add(DigestLine()
        ..tick = evt.tick
        ..kind = evt.type
        ..provinceId = evt.provinceId
        ..actor = evt.actor
        ..target = evt.target
        ..text = text);
    }

    final List<DigestLine> kept = [];
    for (int i = 0; i < lines.length; i++) {
      final DigestLine line = lines[i];
      if (line.kind == EventType.battleFought) {
        if (!line.occupied) continue;
        line.text = _battleText(world, line);
      }
      kept.add(line);
    }
    return kept;
  }

  static String? line(WorldState world, SimEvent evt) {
    final NationState? actor = world.nation(evt.actor);
    final NationState? target = world.nation(evt.target);
    final String actorName = actor != null ? actor.nameArabic : '';
    final String targetName = target != null ? target.nameArabic : '';
    switch (evt.type) {
      case EventType.warDeclared:
        return '$actorName أعلنت الحرب على $targetName';
      case EventType.peaceSigned:
        return 'سلام بين $actorName و$targetName';
      case EventType.allianceFormed:
        return 'حلف بين $actorName و$targetName';
      case EventType.treatyBroken:
        return '$actorName نقضت معاهدة مع $targetName';
      case EventType.provinceOccupied:
        return '$actorName احتلت ${provinceName(world, evt.provinceId)} من $targetName';
      case EventType.provinceClaimed:
        return '$actorName طالبت بـ${provinceName(world, evt.provinceId)} اللي في إيد $targetName';
      case EventType.truceSigned:
        return 'وقف إطلاق نار بين $actorName و$targetName';
      case EventType.focusCompleted:
        final Focus? focus = FocusTree.byId(evt.value);
        return '${focus != null ? focus.nameAr : 'تركيز وطني'} خلص في $actorName';
      case EventType.allianceBroken:
        return '$actorName خرجت من الحلف وسابت $targetName';
      case EventType.provinceRevolted:
        return '${provinceName(world, evt.provinceId)} قامت ضد $targetName ورجعت لـ$actorName';
      case EventType.battleFought:
        return 'معركة في ${provinceName(world, evt.provinceId)}: $actorName بتهجم على $targetName';
      case EventType.nationDefeated:
        return 'عاصمة $targetName وقعت في إيد $actorName';
      case EventType.coalitionFormed:
        return 'تحالف دولي ضد $targetName';
      case EventType.coup:
        return 'انقلاب في $actorName';
      case EventType.strike:
        return 'إضرابات في $actorName';
      case EventType.spyExposed:
        return 'جاسوس لـ$actorName اتكشف في $targetName';
      default:
        return null;
    }
  }

  /// A count of rounds said the way Arabic counts them: one, two, three to ten,
  /// and eleven and up each take a different word.
  static String rounds(int count) {
    if (count == 1) return 'جولة واحدة';
    if (count == 2) return 'جولتين';
    if (count <= 10) return '${ArabicText.digits(count)} جولات';
    return '${ArabicText.digits(count)} جولة';
  }

  static String provinceName(WorldState world, int provinceId) {
    if (provinceId < 0 || provinceId >= world.provinces.length) return 'أرض مجهولة';
    final ProvinceState province = world.provinces[provinceId];
    if (province.nameArabic.isNotEmpty) return province.nameArabic;
    return 'ولاية ${ArabicText.digits(provinceId)}';
  }

  static String _battleText(WorldState world, DigestLine line) {
    final NationState? attacker = world.nation(line.actor);
    final NationState? defender = world.nation(line.target);
    final String attackerName = attacker != null ? attacker.nameArabic : '';
    final String defenderName = defender != null ? defender.nameArabic : '';
    String text =
        'معركة في ${provinceName(world, line.provinceId)}: $attackerName بتهجم على $defenderName';
    if (line.rounds > 1) text += ' على مدى ${rounds(line.rounds)}';
    text += '، والخساير ${ArabicText.digits(line.casualties)}';
    if (line.occupations > 1) {
      final NationState? holder = world.nation(line.holder);
      text +=
          '، وتبدلت الإيد ${ArabicText.digits(line.occupations)} مرات وانتهت في إيد ${holder != null ? holder.nameArabic : ''}';
    } else if (line.occupied) {
      final NationState? holder = world.nation(line.holder);
      text += '، و${holder != null ? holder.nameArabic : attackerName} احتلها';
    } else {
      text += '، و$defenderName صمدت';
    }
    return text;
  }
}
