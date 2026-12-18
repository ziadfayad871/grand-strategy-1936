// Port of src/GrandStrategy.Sim/Narrative/CampaignTimeline.cs.
import 'dart:math' as math;

import '../sim_events.dart';
import '../sim_model.dart';

class CampaignTimeline {
  static const int pageSize = 4;

  static int category(int type) {
    switch (type) {
      case EventType.warDeclared:
      case EventType.nationDefeated:
        return 1;
      case EventType.peaceSigned:
      case EventType.truceSigned:
      case EventType.tradePactSigned:
      case EventType.treatyBroken:
      case EventType.allianceFormed:
      case EventType.allianceBroken:
      case EventType.coalitionFormed:
        return 2;
      case EventType.campaignDecision:
      case EventType.factionRevolt:
      case EventType.coup:
      case EventType.electionHeld:
      case EventType.focusCompleted:
        return 3;
      default:
        return 0;
    }
  }

  static (List<SimEvent>, int) page(WorldState world, int viewer, int category, int before) {
    final List<SimEvent> rows = [];
    int next = -1;
    final int start = before < 0 ? world.events.count - 1 : math.min(before, world.events.count - 1);
    for (int i = start; i >= 0; i--) {
      final SimEvent evt = world.events[i];
      final int kind = CampaignTimeline.category(evt.type);
      if (kind == 0 ||
          (category != 0 && category != kind) ||
          !evt.visibility.isVisibleTo(viewer)) {
        continue;
      }
      if (rows.length == pageSize) {
        next = i;
        break;
      }
      rows.add(evt);
    }
    return (rows, next);
  }
}
