// Port of src/GrandStrategy.Sim/Economy/Infrastructure.cs.
import '../sim_model.dart';
import '../simulation.dart';
import 'buildings.dart';

class InfrastructureReport {
  int provinces = 0;
  int roads = 0;
  int railways = 0;
  int ports = 0;
  int forts = 0;
  int averageSupply = 0;
  int averageMarch = 0;
  final List<ProvinceState> weakest = [];
}

class Infrastructure {
  static InfrastructureReport of(Simulation simulation, NationState nation) {
    final InfrastructureReport report = InfrastructureReport();
    final WorldState world = simulation.world;
    final List<MapEntry<int, ProvinceState>> supply = [];
    int supplySum = 0;
    double marchSum = 0;
    for (int p = 0; p < world.provinces.length; p++) {
      final ProvinceState province = world.provinces[p];
      if (province.controller != nation.id) continue;
      report.provinces++;
      if (province.buildProgress >= 100) {
        if (province.building == BuildingKind.roads) {
          report.roads++;
        } else if (province.building == BuildingKind.railway) {
          report.railways++;
        } else if (province.building == BuildingKind.port) {
          report.ports++;
        } else if (province.building == BuildingKind.walls) {
          report.forts++;
        }
      }
      supplySum += province.supplyLevel;
      marchSum += Buildings.movementBonus(province.building);
      supply.add(MapEntry<int, ProvinceState>(province.supplyLevel, province));
    }
    report.averageSupply = report.provinces == 0 ? 0 : supplySum ~/ report.provinces;
    report.averageMarch =
        report.provinces == 0 ? 0 : _roundHalfEven(marchSum * 100 / report.provinces);
    supply.sort((MapEntry<int, ProvinceState> a, MapEntry<int, ProvinceState> b) {
      final int byLevel = a.key.compareTo(b.key);
      return byLevel != 0 ? byLevel : a.value.id.compareTo(b.value.id);
    });
    for (int i = 0; i < supply.length && i < 3; i++) {
      report.weakest.add(supply[i].value);
    }
    return report;
  }

  static int _roundHalfEven(double value) {
    final double floor = value.floorToDouble();
    final double diff = value - floor;
    if (diff > 0.5) return floor.toInt() + 1;
    if (diff < 0.5) return floor.toInt();
    return floor.toInt().isEven ? floor.toInt() : floor.toInt() + 1;
  }
}
