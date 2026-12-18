// Port of src/GrandStrategy.Sim/World/Cheats.cs.
class Cheats {
  static const int money = 1;
  static const int manpower = 2;
  static const int stability = 3;
  static const int finishBuilds = 4;
  static const int count = 4;
  static const int maxMoney = 100000;
  static const int maxManpower = 10000000;

  static const List<String> names = [
    'Add to the treasury', 'Add manpower', 'Set stability', 'Finish construction in some provinces'
  ];

  static const List<String> namesArabic = [
    'أضف للخزانة', 'أضف قوى بشرية', 'اضبط الاستقرار', 'أكمل البناء في ولايات'
  ];

  static const List<String> hints = [
    'Enter the amount you want', 'Enter the number of men', 'from 0 to 100', 'Pick how many provinces'
  ];

  static const List<String> hintArabic = [
    'اكتب المبلغ اللي عايزه', 'اكتب عدد الجنود', 'من 0 لـ 100', 'اختار عدد الولايات'
  ];

  static bool isValid(int cheat) => cheat >= 1 && cheat <= count;

  static String nameOf(int cheat) => isValid(cheat) ? names[cheat - 1] : '?';

  static String nameArabicOf(int cheat) => isValid(cheat) ? namesArabic[cheat - 1] : '?';

  static String hintOf(int cheat) => isValid(cheat) ? hints[cheat - 1] : '';

  static String hintArabicOf(int cheat) => isValid(cheat) ? hintArabic[cheat - 1] : '';

  static bool valueValid(int cheat, int value) {
    if (!isValid(cheat)) return false;
    switch (cheat) {
      case money:
        return value > 0 && value <= maxMoney;
      case manpower:
        return value > 0 && value <= maxManpower;
      case stability:
        return value >= 0 && value <= 100;
      case finishBuilds:
        return value > 0;
      default:
        return false;
    }
  }
}
