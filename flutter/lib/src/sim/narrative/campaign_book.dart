// Port of src/GrandStrategy.Sim/Narrative/CampaignBook.cs.
import '../sim_events.dart';
import '../sim_model.dart';
import 'arabic_text.dart';
import 'event_prose.dart';

class CampaignBook {
  static String build(WorldState world, int nation, [int fromTick = 0]) {
    final NationState? self = world.nation(nation);
    final StringBuffer text = StringBuffer();
    text.writeln('Campaign book: ${self != null ? self.nameArabic : ''}');
    text.writeln('From ${ArabicText.dateAt(fromTick)} to ${ArabicText.dateAt(world.tick)}');

    final List<DigestLine> lines = EventProse.digest(world, fromTick, world.tick, nation, 80);
    final CampaignStats stats = EventProse.stats(lines);
    text.writeln('Wars ${ArabicText.digits(stats.warsDeclared)}'
        ' · Provinces taken ${ArabicText.digits(stats.provincesTaken)}'
        ' · Battles ${ArabicText.digits(stats.battlesFought)}'
        ' · Treaties broken ${ArabicText.digits(stats.treatiesBroken)}');
    text.writeln();

    for (int i = 0; i < lines.length; i++) {
      final DigestLine line = lines[i];
      text.writeln('• ${ArabicText.dateAt(line.tick)}: ${line.text}');
    }
    if (lines.isEmpty) text.writeln('Nothing worth recording happened in this period.');
    text.writeln();
    text.writeln(_turningPoint(world, nation, fromTick));
    return text.toString();
  }

  static String _turningPoint(WorldState world, int nation, int fromTick) {
    final List<SimEvent> events = world.events.between(fromTick, world.tick);
    SimEvent? biggest;
    int biggestValue = -1;
    for (int i = 0; i < events.length; i++) {
      final SimEvent evt = events[i];
      if (evt.type != EventType.battleFought && evt.type != EventType.provinceOccupied) {
        continue;
      }
      if (evt.actor != nation && evt.target != nation) continue;
      if (evt.value <= biggestValue) continue;
      biggestValue = evt.value;
      biggest = evt;
    }
    if (biggestValue < 0) return 'مفيش نقطة تحول لسه.';
    final String? line = EventProse.line(world, biggest!);
    if (line == null) return 'مفيش نقطة تحول لسه.';
    return 'نقطة التحول: ${ArabicText.dateAt(biggest.tick)}، $line.';
  }
}
