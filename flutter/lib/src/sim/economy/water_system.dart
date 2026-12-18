// Port of src/GrandStrategy.Sim/Economy/WaterSystem.cs.
import 'dart:math' as math;

import '../sim_model.dart';
import '../simulation.dart';
import 'buildings.dart';
import 'production_system.dart';

class WaterReport {
  double supply = 0;
  double need = 0;
  final List<ProvinceState> dams = [];
  final List<ProvinceState> stressed = [];

  double get percent => need <= 0 ? 100 : math.min(100.0, supply / need * 100.0);
}

class WaterSystem {
  static WaterReport of(Simulation simulation, NationState nation) {
    final WaterReport report = WaterReport();
    final WorldState world = simulation.world;
    final config = simulation.config;
    final List<MapEntry<double, ProvinceState>> ratios = [];
    for (int p = 0; p < world.provinces.length; p++) {
      final ProvinceState province = world.provinces[p];
      if (province.controller != nation.id) continue;
      final double need =
          math.max(1.0, province.population / config.peoplePerWaterUnit.toDouble());
      final double supply = ProductionSystem.waterOutput(simulation, province);
      report.need += need;
      report.supply += supply;
      if (province.building == BuildingKind.dam) report.dams.add(province);
      ratios.add(MapEntry<double, ProvinceState>(supply - need, province));
    }
    ratios.sort((MapEntry<double, ProvinceState> a, MapEntry<double, ProvinceState> b) {
      final int byRatio = a.key.compareTo(b.key);
      return byRatio != 0 ? byRatio : a.value.id.compareTo(b.value.id);
    });
    for (int i = 0; i < ratios.length && i < 3; i++) {
      report.stressed.add(ratios[i].value);
    }
    return report;
  }
}
