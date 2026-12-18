// Port of src/GrandStrategy.Sim/World/Ministry.cs (Minister is in sim_model.dart).
import 'dart:math' as math;

class Portfolio {
  static const int finance = 0;
  static const int defence = 1;
  static const int interior = 2;
  static const int foreign = 3;
}

class Ministries {
  static const int appointCost = 40;
  static const List<String> arabic = ['المالية', 'الدفاع', 'الداخلية', 'الخارجية'];

  static int get count => arabic.length;

  static bool isValid(int portfolio) => portfolio >= 0 && portfolio < count;

  static String nameOf(int portfolio) => isValid(portfolio) ? arabic[portfolio] : '—';

  static String explain(int portfolio) {
    switch (portfolio) {
      case 0:
        return 'Taxes rise with the minister\'s competence';
      case 1:
        return 'Recruitment grows with the minister\'s competence';
      case 2:
        return 'Stability holds when the minister is competent';
      default:
        return 'Anger falls faster with a competent minister';
    }
  }

  static double competenceMultiplier(int competence) => 0.75 + math.min(100, competence) / 200.0;
}
