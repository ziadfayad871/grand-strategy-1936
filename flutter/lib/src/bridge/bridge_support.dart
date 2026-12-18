// Small helpers the bridge needs that the simulation port did not carry across.
// Each one is a port of a C# helper the WebView bridge calls; the shapes matter,
// because the screens read them by name.
import 'dart:math' as math;

import '../core/game_time.dart';
import '../map/province_definition.dart' show ProvinceDefinition, ReligionSlot;
import '../map/province_map.dart';
import '../sim/commands.dart';
import '../sim/military/front_system.dart';
import '../sim/military/movement_system.dart';
import '../sim/narrative/arabic_text.dart';
import '../sim/sim_model.dart';
import '../sim/simulation.dart';

class BridgeSupport {
  /// GameTime.FormatIso: yyyy-MM-ddTHH:00, the form the save file names and the
  /// date line print.
  static String formatIso(GameDate date) {
    String two(int v) => v < 10 ? '0$v' : '$v';
    return '${date.year.toString().padLeft(4, '0')}-${two(date.month)}-${two(date.day)}T${two(date.hour)}:00';
  }

  /// MovementSystem.PositionOf: where an army is *now*, between the province it
  /// left and the one it marches to. Returns null when the army has no province.
  static List<double>? positionOf(Simulation simulation, Army army) {
    final ProvinceMap map = simulation.map;
    final int here = army.provinceId;
    if (here < 0 || here >= map.provinces.length) return null;
    final ProvinceDefinition from = map.provinces[here];
    double lon = from.centerLon;
    double lat = from.centerLat;
    final int target = army.moveTarget;
    if (target < 0 || target >= map.provinces.length) return <double>[lon, lat];
    final ProvinceDefinition to = map.provinces[target];
    double t = army.moveProgress / 100.0;
    if (t > 1) t = 1;
    if (t > 0) {
      lon = from.centerLon + (to.centerLon - from.centerLon) * t;
      lat = from.centerLat + (to.centerLat - from.centerLat) * t;
    }
    return <double>[lon, lat];
  }

  /// FrontSystem.Covered: how many of the nation's front tiles are actually held
  /// by one of its armies standing still on them.
  static int frontCovered(WorldState world, NationState nation) {
    final Set<int> held = <int>{};
    for (final Army army in world.armies) {
      if (army.nation != nation.id || army.isMoving) continue;
      if (!nation.frontTiles.contains(army.provinceId)) continue;
      if (army.provinceId < 0 || army.provinceId >= world.provinces.length) continue;
      if (world.provinces[army.provinceId].controller != nation.id) continue;
      held.add(army.provinceId);
    }
    return held.length;
  }

  /// ReligionLine: the two largest faiths with their share, then the rest as a
  /// count. Arabic text, so it is built here and not in the widget.
  static String religionLine(ProvinceState province) {
    int total = 0;
    for (int i = 0; i < province.religion.length; i++) {
      total += province.religion[i];
    }
    if (total <= 0) return '';
    final List<int> order = <int>[];
    for (int slot = 0; slot < province.religion.length; slot++) {
      if (province.religion[slot] > 0) order.add(slot);
    }
    order.sort((int a, int b) => province.religion[b].compareTo(province.religion[a]));
    String text = '';
    for (int i = 0; i < order.length && i < 2; i++) {
      if (i > 0) text += ' · ';
      text += '${ReligionSlot.nameArabic[order[i]]} ${ArabicText.digits(province.religion[order[i]] * 100 ~/ total)}%';
    }
    if (order.length > 2) text += ' · others ${ArabicText.digits(order.length - 2)} faiths';
    return text;
  }

  /// OutcomeText: the sentence a refused order shows on the order bar.
  static String outcomeText(int outcome) {
    switch (outcome) {
      case CommandOutcome.accepted:
        return '';
      case CommandOutcome.rejectedInvalidActor:
        return 'That order is not from your nation';
      case CommandOutcome.rejectedInvalidTarget:
        return 'No such target';
      case CommandOutcome.rejectedInsufficientFunds:
        return 'The treasury cannot pay for that';
      case CommandOutcome.rejectedNoSupply:
        return 'No supply reaches there';
      case CommandOutcome.rejectedNoSuchArmy:
        return 'No army there';
      case CommandOutcome.rejectedAtWar:
        return 'You are already at war with them';
      case CommandOutcome.rejectedNotAtWar:
        return 'You are not at war with them';
      case CommandOutcome.rejectedNotAllowed:
        return 'Not possible right now';
      default:
        return 'That order was refused';
    }
  }

  static double round4(double value) => (value * 10000).roundToDouble() / 10000;

  static int clampInt(int value, int low, int high) => value < low ? low : (value > high ? high : value);

  static double clampDouble(double value, double low, double high) =>
      value < low ? low : (value > high ? high : value);

  static double maxDouble(double a, double b) => math.max(a, b);
}
