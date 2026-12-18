// M18 from the C# suite: the wider catalogue - every building is grouped, and the
// ones that promise a road or a wall give the effect they promise. Ported case for
// case from M18_BuildCatalogueTests.cs.
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/sim/economy/buildings.dart';

void main() {
  test('EveryBuildingHasACategoryAndAName', () {
    for (final BuildingSpec spec in Buildings.all) {
      expect(spec.nameArabic.trim(), isNotEmpty, reason: 'building ${spec.kind} has no Arabic name');
      expect(Buildings.categoryName(spec.category).trim(), isNotEmpty);
      expect(spec.cost, greaterThan(0));
      expect(spec.months, greaterThan(0));
    }
  });

  test('RoadsAndRailwaysCarryAnArmyFasterThanOpenGround', () {
    expect(Buildings.movementBonus(BuildingKind.none), closeTo(0.0, 0.001));
    expect(Buildings.movementBonus(BuildingKind.farm), closeTo(0.0, 0.001));
    expect(Buildings.movementBonus(BuildingKind.roads), greaterThan(0));
    expect(Buildings.movementBonus(BuildingKind.railway),
        greaterThan(Buildings.movementBonus(BuildingKind.roads)));
  });

  test('WallsAndBarracksAreWorthFortification', () {
    expect(Buildings.of(BuildingKind.walls)!.defense, greaterThan(0));
    expect(Buildings.of(BuildingKind.barracks)!.defense, greaterThan(0));
    expect(Buildings.of(BuildingKind.farm)!.defense, 0);
  });

  test('ARailwayNeedsAPopulationToServe', () {
    expect(Buildings.of(BuildingKind.railway)!.needsPopulation, greaterThan(0));
    expect(Buildings.of(BuildingKind.roads)!.needsPopulation, 0);
  });
}
