// Port of src/GrandStrategy.Sim/CatchUp/CatchUpRunner.cs: the away report.
//
// The world is simulated in fixed chunks from the last checkpoint, so a nine hour
// absence gives exactly the same world as nine hours of watching, and every line
// the player reads is an event that really happened, in order, with its date.
import 'dart:math' as math;

import '../narrative/arabic_text.dart';
import '../narrative/event_prose.dart';
import '../sim_events.dart';
import '../sim_model.dart';
import '../simulation.dart';

class CatchUpItem {
  int tick = 0;
  int type = 0;
  int actor = 0;
  int target = 0;
  int provinceId = -1;
  int value = 0;
  String when = '';
  String actorName = '';
  String targetName = '';
  String text = '';
}

class CatchUpReport {
  int fromTick = 0;
  int toTick = 0;
  int chunks = 0;
  int elapsedMilliseconds = 0;
  int warsDeclared = 0;
  int provincesTaken = 0;
  int battlesFought = 0;
  int treatiesBroken = 0;
  int nationsDefeated = 0;
  final List<CatchUpItem> items = <CatchUpItem>[];

  int get ticksSimulated => toTick - fromTick;
}

class CatchUpRunner {
  static CatchUpReport run(Simulation simulation, int targetTick, int chunkTicks,
      [int maxReportEvents = 40]) {
    final Stopwatch watch = Stopwatch()..start();
    final WorldState world = simulation.world;
    final CatchUpReport report = CatchUpReport()
      ..fromTick = world.tick
      ..toTick = targetTick;
    int chunk = chunkTicks;
    if (chunk <= 0) chunk = 240;

    while (world.tick < targetTick) {
      final int next = math.min(targetTick, world.tick + chunk);
      simulation.advanceTo(next, false);
      report.chunks++;
      world.events.append(SimEvent(world.tick, EventType.catchUpChunk, world.playerNation, 0, -1, -1,
          report.chunks, -1, Visibility(VisibilityScope.playerOnly, world.playerNation)));
      world.lastCheckpointTick = world.tick;
    }

    report.toTick = world.tick;
    report.elapsedMilliseconds = watch.elapsedMilliseconds;

    // The counters and the lines come from the same window and the same
    // visibility filter, so the summary always adds up to the list under it.
    final List<DigestLine> lines =
        EventProse.digest(world, report.fromTick, report.toTick, world.playerNation, maxReportEvents);
    final CampaignStats stats = EventProse.stats(lines);
    report.warsDeclared = stats.warsDeclared;
    report.provincesTaken = stats.provincesTaken;
    report.battlesFought = stats.battlesFought;
    report.treatiesBroken = stats.treatiesBroken;
    report.nationsDefeated = stats.nationsDefeated;

    for (final DigestLine line in lines) {
      final NationState? actor = world.nation(line.actor);
      final NationState? target = world.nation(line.target);
      report.items.add(CatchUpItem()
        ..tick = line.tick
        ..type = line.kind
        ..actor = line.actor
        ..target = line.target
        ..provinceId = line.provinceId
        ..when = ArabicText.dateAt(line.tick)
        ..actorName = actor?.nameArabic ?? ''
        ..targetName = target?.nameArabic ?? ''
        ..text = line.text);
    }

    world.events.append(SimEvent(world.tick, EventType.catchUpCompleted, world.playerNation, 0, -1, -1,
        report.ticksSimulated, -1, Visibility(VisibilityScope.playerOnly, world.playerNation)));
    return report;
  }
}
