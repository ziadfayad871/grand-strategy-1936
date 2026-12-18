// Port of src/GrandStrategy.Sim/Economy/Buildings.cs.
class BuildingKind {
  static const int none = 0;
  static const int farm = 1;
  static const int waterWorks = 2;
  static const int civilianFactory = 3;
  static const int militaryIndustry = 4;
  static const int port = 5;
  static const int market = 6;
  static const int administration = 7;
  static const int walls = 8;
  static const int roads = 9;
  static const int railway = 10;
  static const int barracks = 11;
  static const int dam = 12;
}

class BuildingCategory {
  static const int economy = 0;
  static const int military = 1;
  static const int infrastructure = 2;
  static const int civic = 3;
}

class BuildingSpec {
  final int kind;
  final String nameArabic;
  final String nameEn;
  final int cost;
  final int months;
  final double food;
  final double water;
  final double goods;
  final double weapons;
  final double trade;
  final double tax;
  final bool needsCoast;
  final int category;
  final String categoryEn;
  final double movement;
  final int defense;
  final int needsPopulation;

  const BuildingSpec({
    required this.kind,
    required this.nameArabic,
    required this.nameEn,
    required this.cost,
    required this.months,
    this.food = 0,
    this.water = 0,
    this.goods = 0,
    this.weapons = 0,
    this.trade = 0,
    this.tax = 0,
    this.needsCoast = false,
    required this.category,
    required this.categoryEn,
    this.movement = 0,
    this.defense = 0,
    this.needsPopulation = 0,
  });
}

class Buildings {
  static const List<BuildingSpec> all = [
    BuildingSpec(kind: BuildingKind.farm, nameArabic: 'مزرعة', nameEn: 'Farm', cost: 40, months: 4, food: 0.6, category: BuildingCategory.economy, categoryEn: 'Economy'),
    BuildingSpec(kind: BuildingKind.waterWorks, nameArabic: 'محطة مياه', nameEn: 'Water Works', cost: 45, months: 5, water: 0.6, category: BuildingCategory.economy, categoryEn: 'Economy'),
    BuildingSpec(kind: BuildingKind.civilianFactory, nameArabic: 'مصنع مدني', nameEn: 'Civilian Factory', cost: 70, months: 6, goods: 0.8, category: BuildingCategory.economy, categoryEn: 'Economy'),
    BuildingSpec(kind: BuildingKind.market, nameArabic: 'سوق', nameEn: 'Market', cost: 55, months: 5, goods: 0.15, trade: 0.4, category: BuildingCategory.economy, categoryEn: 'Economy'),
    BuildingSpec(kind: BuildingKind.port, nameArabic: 'ميناء', nameEn: 'Port', cost: 90, months: 8, goods: 0.2, trade: 0.6, needsCoast: true, category: BuildingCategory.economy, categoryEn: 'Economy'),
    BuildingSpec(kind: BuildingKind.militaryIndustry, nameArabic: 'صناعة عسكرية', nameEn: 'Military Industry', cost: 85, months: 7, weapons: 0.8, category: BuildingCategory.military, categoryEn: 'Military'),
    BuildingSpec(kind: BuildingKind.barracks, nameArabic: 'ثكنة', nameEn: 'Barracks', cost: 60, months: 5, defense: 3, category: BuildingCategory.military, categoryEn: 'Military'),
    BuildingSpec(kind: BuildingKind.roads, nameArabic: 'طرق', nameEn: 'Roads', cost: 45, months: 4, movement: 0.5, category: BuildingCategory.infrastructure, categoryEn: 'Infrastructure'),
    BuildingSpec(kind: BuildingKind.railway, nameArabic: 'سكة حديد', nameEn: 'Railway', cost: 80, months: 8, movement: 1.0, needsPopulation: 500, category: BuildingCategory.infrastructure, categoryEn: 'Infrastructure'),
    BuildingSpec(kind: BuildingKind.dam, nameArabic: 'سد', nameEn: 'Dam', cost: 130, months: 10, goods: 0.5, needsPopulation: 300, category: BuildingCategory.infrastructure, categoryEn: 'Infrastructure'),
    BuildingSpec(kind: BuildingKind.walls, nameArabic: 'أسوار', nameEn: 'Walls', cost: 65, months: 6, defense: 5, category: BuildingCategory.civic, categoryEn: 'Civic'),
    BuildingSpec(kind: BuildingKind.administration, nameArabic: 'Local Administration', nameEn: 'Local Administration', cost: 50, months: 5, tax: 0.25, category: BuildingCategory.civic, categoryEn: 'Civic'),
  ];

  static BuildingSpec? of(int kind) {
    for (int i = 0; i < all.length; i++) {
      if (all[i].kind == kind) return all[i];
    }
    return null;
  }

  static String categoryName(int category) {
    switch (category) {
      case BuildingCategory.economy:
        return 'اقتصاد';
      case BuildingCategory.military:
        return 'عسكري';
      case BuildingCategory.infrastructure:
        return 'بنية تحتية';
      default:
        return 'مدني';
    }
  }

  static double movementBonus(int building) {
    final BuildingSpec? spec = of(building);
    return spec == null ? 0 : spec.movement;
  }

  static String nameOf(int kind) {
    final BuildingSpec? spec = of(kind);
    return spec == null ? 'Nothing' : spec.nameArabic;
  }
}
