// Port of src/GrandStrategy.Sim/World/Parties.cs.
class Parties {
  static const List<String> names = ['Unity', 'Reform', 'Order', 'Labour'];
  static const List<String> arabic = ['الوحدة', 'الإصلاح', 'النظام', 'العمال'];

  static int get count => names.length;

  static String nameArabicOf(int index) => index >= 0 && index < arabic.length ? arabic[index] : '-';

  static String nameOf(int index) => index >= 0 && index < names.length ? names[index] : '-';

  static double taxMultiplier(int index) {
    switch (index) {
      case 1:
        return 1.04;
      case 2:
        return 1.07;
      case 3:
        return 0.98;
      default:
        return 1.0;
    }
  }

  static int stabilityPerMonth(int index) {
    switch (index) {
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
}
