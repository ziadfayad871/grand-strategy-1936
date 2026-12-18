// Port of src/GrandStrategy.Sim/World/FocusTree.cs.
class Focus {
  int id = 0;
  String nameAr = '';
  int path = 0;
  int months = 0;
  int requires = 0;
  String effectAr = '';
  int treasury = 0;
  int manpower = 0;
  int weapons = 0;
  int stability = 0;
  int armyMorale = 0;
  int armyStrength = 0;
  int relation = 0;
  int research = 0;

  Focus({
    required this.id,
    required this.nameAr,
    required this.path,
    required this.months,
    this.requires = 0,
    this.effectAr = '',
    this.treasury = 0,
    this.manpower = 0,
    this.weapons = 0,
    this.stability = 0,
    this.armyMorale = 0,
    this.armyStrength = 0,
    this.relation = 0,
    this.research = 0,
  });
}

class FocusTree {
  static const int industrial = 0;
  static const int military = 1;
  static const int diplomatic = 2;

  static final List<Focus> all = [
    Focus(id: 1, nameAr: 'خطة التصنيع', path: industrial, months: 3, effectAr: '+120 خزانة و+2 قوة بشرية', treasury: 120, manpower: 2000),
    Focus(id: 2, nameAr: 'مصانع الأسلحة', path: industrial, months: 3, requires: 1, effectAr: '+40 سلاح', weapons: 40),
    Focus(id: 3, nameAr: 'السكك والطرق', path: industrial, months: 4, requires: 2, effectAr: '+250 خزانة', treasury: 250),
    Focus(id: 4, nameAr: 'التجنيد العام', path: military, months: 3, effectAr: '+4 قوة بشرية', manpower: 4000),
    Focus(id: 5, nameAr: 'تدريب مكثف', path: military, months: 3, requires: 4, effectAr: 'معنويات كل جيش +10', armyMorale: 10),
    Focus(id: 6, nameAr: 'قيادة أركان', path: military, months: 4, requires: 5, effectAr: 'قوة كل جيش +2', armyStrength: 2000),
    Focus(id: 7, nameAr: 'دبلوماسية نشطة', path: diplomatic, months: 3, effectAr: 'العلاقات مع الكل +8', relation: 8),
    Focus(id: 8, nameAr: 'قروض خارجية', path: diplomatic, months: 3, requires: 7, effectAr: '+200 خزانة', treasury: 200),
    Focus(id: 9, nameAr: 'التحالفات', path: diplomatic, months: 4, requires: 8, effectAr: '+10 استقرار', stability: 10),
  ];

  static Focus? byId(int id) {
    for (final Focus f in all) {
      if (f.id == id) return f;
    }
    return null;
  }

  static String pathName(int path) {
    if (path == military) return 'عسكري';
    if (path == diplomatic) return 'دبلوماسي';
    return 'صناعي';
  }
}
