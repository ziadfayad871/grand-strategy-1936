// Port of src/GrandStrategy.Sim/World/Government.cs.
class Governments {
  static const int changeCost = 120;
  static const int changeStabilityHit = 5;
  static const List<String> arabic = ['Monarchy', 'Republic', 'Dictatorship', 'Theocracy'];

  static int get count => arabic.length;

  static String nameArabicOf(int kind) {
    switch (kind) {
      case 0:
        return 'ملكية';
      case 1:
        return 'جمهورية';
      case 2:
        return 'ديكتاتورية';
      case 3:
        return 'دينية';
      default:
        return 'ملكية';
    }
  }

  static bool isValid(int kind) => kind >= 0 && kind < count;

  static String nameOf(int government) =>
      government >= 0 && government < arabic.length ? arabic[government] : '—';

  static double taxMultiplier(int government) {
    switch (government) {
      case 1:
        return 1.05;
      case 2:
        return 1.12;
      case 3:
        return 0.95;
      default:
        return 1.0;
    }
  }

  static int stabilityPerMonth(int government) {
    switch (government) {
      case 1:
        return 1;
      case 2:
        return -1;
      case 3:
        return 1;
      default:
        return 0;
    }
  }

  static String explain(int government) {
    switch (government) {
      case 1:
        return 'Taxes +5% · stability +1 a month';
      case 2:
        return 'Taxes +12% · stability −1 a month';
      case 3:
        return 'Taxes −5% · stability +1 a month';
      default:
        return 'Taxes unchanged · stability steady';
    }
  }
}
