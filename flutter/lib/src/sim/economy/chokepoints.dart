// Port of src/GrandStrategy.Sim/Economy/Chokepoints.cs.
import 'dart:math' as math;

import '../../map/province_map.dart';
import '../sim_model.dart';
import '../simulation.dart';

class ChokepointPoint {
  final String nameArabic;
  final double lon;
  final double lat;
  final int traffic;

  const ChokepointPoint(this.nameArabic, this.lon, this.lat, this.traffic);
}

class ChokepointStatus {
  String nameArabic = '';
  int provinceId = -1;
  int holder = 0;
  bool open = false;
  int income = 0;
}

class Chokepoints {
  static const List<ChokepointPoint> all = [
    ChokepointPoint('Suez Canal', 32.55, 29.97, 10),
    ChokepointPoint('Bosphorus Strait', 29.05, 41.05, 8),
    ChokepointPoint('Strait of Gibraltar', -5.40, 36.05, 7),
    ChokepointPoint('Strait of Hormuz', 56.50, 26.60, 10),
    ChokepointPoint('Bab-el-Mandeb', 43.50, 12.40, 7),
    ChokepointPoint('Panama Canal', -79.60, 9.15, 6),
    ChokepointPoint('Danish Straits', 12.75, 55.70, 4),
  ];

  static List<int> resolve(ProvinceMap map) {
    final List<int> ids = List<int>.filled(all.length, 0);
    for (int i = 0; i < all.length; i++) {
      ids[i] = map.findProvinceAt(all[i].lon, all[i].lat, 1.5);
    }
    return ids;
  }

  static List<ChokepointStatus> snapshot(Simulation simulation, List<int>? provinceIds) {
    final WorldState world = simulation.world;
    final List<ChokepointStatus> result = [];
    int goodsTotal = 0;
    for (int i = 1; i < world.nations.length; i++) {
      goodsTotal += world.nations[i].goods;
    }

    for (int i = 0; i < all.length; i++) {
      final int provinceId = provinceIds != null && i < provinceIds.length ? provinceIds[i] : -1;
      final ChokepointStatus status = ChokepointStatus()
        ..nameArabic = all[i].nameArabic
        ..provinceId = provinceId;
      if (provinceId < 0 || provinceId >= world.provinces.length) {
        result.add(status);
        continue;
      }
      final ProvinceState province = world.provinces[provinceId];
      status.holder = province.owner;
      final NationState? holder = world.nation(province.owner);
      final bool occupied = province.controller != province.owner;
      final bool atWar = holder != null && holder.atWarWith.isNotEmpty;
      status.open = holder != null && !occupied && !atWar;
      status.income = status.open ? _share(all[i].traffic, goodsTotal) : 0;
      result.add(status);
    }
    return result;
  }

  static int _share(int traffic, int goodsTotal) {
    final int share = (traffic * (10 + goodsTotal ~/ 400)) ~/ 20;
    return math.max(1, math.min(40, share));
  }

  static void monthly(Simulation simulation) {
    final WorldState world = simulation.world;
    final config = simulation.config;
    final List<int> provinceIds = resolve(simulation.map);
    final List<ChokepointStatus> statuses = snapshot(simulation, provinceIds);

    bool anyClosed = false;
    for (int i = 0; i < statuses.length; i++) {
      final ChokepointStatus status = statuses[i];
      if (status.provinceId < 0) continue;
      if (!status.open) {
        anyClosed = true;
        continue;
      }
      final NationState? holder = world.nation(status.holder);
      if (holder == null || holder.isDefeated) continue;
      holder.treasury += status.income;
      if (holder.treasury > config.maxTreasury) holder.treasury = config.maxTreasury;
      holder.tradeIncome += status.income;
    }

    if (anyClosed) {
      for (int i = 1; i < world.nations.length; i++) {
        final NationState nation = world.nations[i];
        if (nation.isDefeated || nation.goods <= 0) continue;
        nation.treasury = math.max(0, nation.treasury - 1);
        nation.tradeIncome -= 1;
      }
    }
  }

  static ChokepointPoint? at(int provinceId, List<int>? provinceIds) {
    if (provinceIds == null) return null;
    for (int i = 0; i < provinceIds.length; i++) {
      if (provinceIds[i] == provinceId) return all[i];
    }
    return null;
  }
}
