// Port of src/GrandStrategy.Sim/Diplomacy/PeaceTerms.cs.
import 'dart:math' as math;

import '../sim_model.dart';
import '../simulation.dart';

class PeaceTerm {
  static const int white = 0;
  static const int tribute = 1;
  static const int cedeProvince = 2;
  static const int truce = 3;
}

class PeaceTerms {
  static const int offerWindowTicks = 24 * 30;

  static bool isValid(int term) => term >= 0 && term <= PeaceTerm.truce;

  static String nameArabic(int term) {
    if (term == PeaceTerm.tribute) return 'سلام بفلوس';
    if (term == PeaceTerm.cedeProvince) return 'سلام بمحافظة';
    if (term == PeaceTerm.truce) return 'وقف إطلاق نار';
    return 'سلام بدون شروط';
  }

  static double appeal(Simulation simulation, NationState responder, NationState offerer, int term,
      int tribute, int provinceId) {
    final WorldState world = simulation.world;
    final int mine = world.countControlledBy(responder.id);
    final int theirs = world.countControlledBy(offerer.id);
    double pressure = responder.warExhaustion / 100.0;
    if (mine * 3 < theirs) pressure += 0.6;
    if (responder.treasury <= 0) pressure += 0.2;
    double value = 0;
    if (term == PeaceTerm.white) {
      value = 0;
    } else if (term == PeaceTerm.tribute) {
      value = math.min(1.2, tribute / 100.0);
    } else if (term == PeaceTerm.cedeProvince) {
      value = 1.4;
    }
    return pressure + value;
  }

  static bool wouldAccept(Simulation simulation, NationState responder, NationState offerer,
      int term, int tribute, int provinceId) {
    final double appeal =
        PeaceTerms.appeal(simulation, responder, offerer, term, tribute, provinceId);
    if (term == PeaceTerm.truce) return appeal >= 0.3;
    if (term == PeaceTerm.white) return appeal >= 0.55;
    if (term == PeaceTerm.tribute) return appeal >= 0.4;
    return appeal >= 0.3;
  }

  static String refusalArabic(Simulation simulation, NationState responder, NationState offerer,
      int term) {
    final WorldState world = simulation.world;
    final int mine = world.countControlledBy(responder.id);
    final int theirs = world.countControlledBy(offerer.id);
    if (mine > theirs && responder.warExhaustion < 40) {
      return 'شايفين نفسهم كسبانين ومش هيقبلوا سلام من غير أرض أو فلوس';
    }
    if (term == PeaceTerm.truce) return 'لسه مش مستعدين يوقفوا القتال من غير مقابل';
    if (term == PeaceTerm.white) return 'السلام من غير مقابل مش كفاية، عايزين جزية أو محافظة';
    return 'الشروط مش كفاية عندهم';
  }
}
