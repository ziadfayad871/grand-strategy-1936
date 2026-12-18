// Port of src/GrandStrategy.Sim/Economy/Resources.cs.
import 'dart:math' as math;

import '../sim_events.dart';
import '../sim_model.dart';
import '../simulation.dart';

class ResourceKind {
  static const int oil = 0;
  static const int coal = 1;
  static const int iron = 2;
  static const int rubber = 3;
}

class ResourceLine {
  int kind;
  double output = 0;
  double need = 0;

  ResourceLine(this.kind);

  double get balance => output - need;

  double get ratio => need <= 0.0001 ? 1.0 : math.min(1.0, output / need);
}

class Resources {
  static const int kindCount = 4;
  static const List<String> namesEn = ['Oil', 'Coal', 'Iron', 'Rubber'];
  static const List<String> namesAr = ['بترول', 'فحم', 'حديد', 'مطاط'];

  static const List<double> pricePerThousand = [0.020, 0.0012, 0.006, 0.030];

  static const double coalUnrestBelow = 0.75;
  static const double oilStrengthLoss = 0.06;

  static final Map<String, List<double>> _table = _build();
  static final Map<String, String> _modernAlias = _buildAlias();

  static double annualOutput(String tag, int kind) {
    if (tag.isEmpty || kind < 0 || kind >= kindCount) return 0;
    List<double>? row = _table[tag];
    if (row == null) {
      final String? alias = _modernAlias[tag];
      if (alias == null) return 0;
      row = _table[alias];
      if (row == null) return 0;
    }
    return row[kind];
  }

  static List<ResourceLine> compute(WorldState world, NationState nation) {
    final List<ResourceLine> lines =
        List<ResourceLine>.generate(kindCount, (int k) => ResourceLine(k));
    double owned = 0, held = 0, strength = 0;
    for (int p = 0; p < world.provinces.length; p++) {
      final ProvinceState province = world.provinces[p];
      if (province.owner == nation.id) {
        owned += province.population;
        if (province.controller == nation.id) held += province.population;
      } else if (province.controller == nation.id) {
        held += province.population;
      }
    }
    for (int a = 0; a < world.armies.length; a++) {
      if (world.armies[a].nation == nation.id) strength += world.armies[a].strength;
    }

    final double share = owned <= 0 ? 1.0 : math.min(1.0, held / owned);
    final double populationMillions = held / 1000.0;
    for (int k = 0; k < kindCount; k++) {
      lines[k].output = annualOutput(nation.tag, k) / 12.0 * share;
      lines[k].need = needOf(k, populationMillions, strength);
    }
    return lines;
  }

  static double needOf(int kind, double populationMillions, double armyStrength) {
    switch (kind) {
      case ResourceKind.oil:
        return populationMillions * 0.5 + armyStrength / 4000.0;
      case ResourceKind.coal:
        return populationMillions * 1.5;
      case ResourceKind.iron:
        return populationMillions * 0.8;
      default:
        return populationMillions * 0.2 + armyStrength / 8000.0;
    }
  }

  static double ratioOf(List<ResourceLine> lines, int kind) {
    return kind < 0 || kind >= lines.length ? 1.0 : lines[kind].ratio;
  }

  static double weaponsMultiplier(List<ResourceLine> lines) {
    final double worst = math.min(
        ratioOf(lines, ResourceKind.iron), ratioOf(lines, ResourceKind.coal));
    return 0.55 + 0.45 * worst;
  }

  static double goodsMultiplier(List<ResourceLine> lines) {
    return 0.70 + 0.30 * ratioOf(lines, ResourceKind.coal);
  }

  static int biggestProducer(WorldState world, NationState nation, int kind) {
    if (annualOutput(nation.tag, kind) <= 0) return -1;
    int best = -1;
    int bestPopulation = -1;
    for (int p = 0; p < world.provinces.length; p++) {
      final ProvinceState province = world.provinces[p];
      if (province.controller != nation.id) continue;
      if (province.population > bestPopulation) {
        bestPopulation = province.population;
        best = p;
      }
    }
    return best;
  }

  static void monthly(Simulation simulation) {
    final WorldState world = simulation.world;
    for (int n = 1; n < world.nations.length; n++) {
      final NationState nation = world.nations[n];
      if (nation.isDefeated) continue;
      final List<ResourceLine> lines = compute(world, nation);

      double income = 0;
      for (int k = 0; k < kindCount; k++) {
        if (lines[k].output > lines[k].need) {
          income += (lines[k].output - lines[k].need) * pricePerThousand[k];
        }
      }
      if (income >= 1) {
        nation.treasury = math.min(0x7fffffff, nation.treasury + _roundHalfEven(income));
      }

      final double oil = ratioOf(lines, ResourceKind.oil);
      if (oil < 1) {
        for (int a = 0; a < world.armies.length; a++) {
          final Army army = world.armies[a];
          if (army.nation != nation.id) continue;
          army.strength = math.max(
              1, _roundHalfEven(army.strength * (1.0 - (1.0 - oil) * oilStrengthLoss)));
        }
      }

      if (ratioOf(lines, ResourceKind.coal) < coalUnrestBelow) {
        for (int p = 0; p < world.provinces.length; p++) {
          final ProvinceState province = world.provinces[p];
          if (province.controller != nation.id) continue;
          province.unrest = math.min(100, province.unrest + 1);
        }
      }
    }
  }

  static int _roundHalfEven(double value) {
    final double floor = value.floorToDouble();
    final double diff = value - floor;
    if (diff > 0.5) return floor.toInt() + 1;
    if (diff < 0.5) return floor.toInt();
    return floor.toInt().isEven ? floor.toInt() : floor.toInt() + 1;
  }

  static Map<String, List<double>> _build() {
    final Map<String, List<double>> t = {};
    void add(String tag, double oil, double coal, double iron, double rubber) {
      t[tag] = [oil, coal, iron, rubber];
    }

    add('USA', 148000, 440000, 40000, 0);
    add('CAN', 1000, 12000, 2000, 0);
    add('MEX', 5600, 400, 300, 5);
    add('BRA', 0, 500, 1500, 15);
    add('ARG', 2400, 200, 0, 0);
    add('CHL', 0, 1500, 1500, 0);
    add('PER', 300, 100, 100, 3);
    add('COL', 2000, 500, 100, 2);
    add('VEN', 22500, 0, 100, 0);
    add('BOL', 100, 0, 0, 0);
    add('GTM', 0, 0, 0, 0);
    add('HND', 0, 0, 0, 0);
    add('SLV', 0, 0, 0, 0);
    add('NIC', 0, 0, 0, 0);
    add('CRI', 0, 0, 0, 0);
    add('PAN', 0, 0, 0, 0);
    add('CUB', 0, 0, 0, 0);
    add('HTI', 0, 0, 0, 0);
    add('DOM', 0, 0, 0, 0);
    add('ECU', 0, 0, 0, 0);
    add('PRY', 0, 0, 0, 0);
    add('URY', 0, 0, 0, 0);
    add('GBR', 0, 232000, 12000, 460);
    add('IRE', 0, 100, 0, 0);
    add('FRA', 70, 45000, 38000, 5);
    add('BEL', 0, 28000, 0, 0);
    add('NLD', 6000, 12000, 0, 350);
    add('LUX', 0, 0, 2000, 0);
    add('CHE', 0, 0, 0, 0);
    add('ESP', 0, 7000, 5000, 0);
    add('POR', 0, 300, 100, 0);
    add('ITA', 100, 1000, 500, 0);
    add('DEU', 400, 350000, 10000, 0);
    add('AUT', 0, 300, 200, 0);
    add('CZS', 50, 25000, 1500, 0);
    add('POL', 500, 40000, 500, 0);
    add('HUN', 100, 1000, 300, 0);
    add('ROM', 7100, 1000, 200, 0);
    add('BGR', 0, 200, 100, 0);
    add('YUG', 0, 1500, 500, 0);
    add('ALB', 100, 0, 0, 0);
    add('GRC', 0, 100, 100, 0);
    add('TUR', 0, 2500, 200, 0);
    add('SUN', 27400, 130000, 26000, 0);
    add('EST', 0, 0, 0, 0);
    add('LVA', 0, 0, 0, 0);
    add('LTU', 0, 0, 0, 0);
    add('FIN', 0, 0, 100, 0);
    add('SWE', 0, 500, 11000, 0);
    add('NOR', 0, 300, 1000, 0);
    add('DNK', 0, 0, 0, 0);
    add('ISL', 0, 0, 0, 0);
    add('EGY', 200, 0, 100, 0);
    add('ETH', 0, 0, 0, 0);
    add('YEM', 0, 0, 0, 0);
    add('SAU', 0, 0, 0, 0);
    add('IRQ', 4000, 0, 0, 0);
    add('IRN', 8300, 200, 0, 0);
    add('AFG', 0, 0, 0, 0);
    add('RAJ', 300, 25000, 2000, 10);
    add('NPL', 0, 0, 0, 0);
    add('BTN', 0, 0, 0, 0);
    add('MNG', 0, 0, 0, 0);
    add('CHI', 300, 35000, 3000, 0);
    add('JAP', 400, 40000, 1000, 0);
    add('SIA', 0, 0, 0, 45);
    add('OMN', 0, 0, 0, 0);
    add('LBR', 0, 0, 0, 5);
    add('ZAF', 0, 12000, 500, 0);
    add('AUS', 0, 12000, 1000, 0);
    add('NZL', 0, 2000, 0, 0);
    add('AND', 0, 0, 0, 0);
    add('LIE', 0, 0, 0, 0);
    add('MCO', 0, 0, 0, 0);
    add('SMR', 0, 0, 0, 0);
    add('VAT', 0, 0, 0, 0);
    return t;
  }

  static Map<String, String> _buildAlias() {
    final Map<String, String> a = {};
    const List<String> soviet = [
      'RUS', 'UKR', 'BLR', 'KAZ', 'UZB', 'TKM', 'KGZ', 'TJK', 'GEO', 'ARM', 'AZE', 'MDA', 'LVA',
      'LTU', 'EST'
    ];
    for (final String t in soviet) {
      a[t] = 'SUN';
    }
    const List<String> yugoslav = ['SRB', 'HRV', 'BIH', 'SVN', 'MKD', 'MNE', 'XKX'];
    for (final String t in yugoslav) {
      a[t] = 'YUG';
    }
    const List<String> czech = ['CZE', 'SVK'];
    for (final String t in czech) {
      a[t] = 'CZS';
    }
    const List<String> raj = ['IND', 'PAK', 'BGD', 'LKA', 'MMR'];
    for (final String t in raj) {
      a[t] = 'RAJ';
    }
    a['THA'] = 'SIA';
    a['JPN'] = 'JAP';
    a['CHN'] = 'CHI';
    a['TWN'] = 'CHI';
    a['KOR'] = 'JAP';
    a['PRK'] = 'JAP';
    a['DEU'] = 'DEU';
    a['GBR'] = 'GBR';
    a['NLD'] = 'NLD';
    a['IRN'] = 'IRN';
    a['TUR'] = 'TUR';
    a['SYR'] = 'FRA';
    a['LBN'] = 'FRA';
    a['DZA'] = 'FRA';
    a['MAR'] = 'FRA';
    a['TUN'] = 'FRA';
    a['VNM'] = 'FRA';
    a['IDN'] = 'NLD';
    a['MYS'] = 'GBR';
    a['SGP'] = 'GBR';
    a['NGA'] = 'GBR';
    a['GHA'] = 'GBR';
    a['KEN'] = 'GBR';
    a['SDN'] = 'GBR';
    a['IRL'] = 'IRE';
    a['SAU'] = 'SAU';
    a['ARE'] = 'GBR';
    a['KWT'] = 'GBR';
    a['QAT'] = 'GBR';
    a['ISR'] = 'GBR';
    a['JOR'] = 'GBR';
    a['PSE'] = 'GBR';
    a['LBY'] = 'ITA';
    a['ERI'] = 'ITA';
    a['SOM'] = 'ITA';
    a['ETH'] = 'ETH';
    a['GRC'] = 'GRC';
    a['BGR'] = 'BGR';
    a['ROU'] = 'ROM';
    a['HUN'] = 'HUN';
    a['AUT'] = 'AUT';
    a['CHE'] = 'CHE';
    a['BEL'] = 'BEL';
    a['LUX'] = 'LUX';
    a['DNK'] = 'DNK';
    a['NOR'] = 'NOR';
    a['SWE'] = 'SWE';
    a['FIN'] = 'FIN';
    a['ISL'] = 'ISL';
    a['ESP'] = 'ESP';
    a['PRT'] = 'POR';
    a['BRA'] = 'BRA';
    a['ARG'] = 'ARG';
    a['CHL'] = 'CHL';
    a['PER'] = 'PER';
    a['COL'] = 'COL';
    a['VEN'] = 'VEN';
    a['MEX'] = 'MEX';
    a['CUB'] = 'CUB';
    a['ZAF'] = 'ZAF';
    a['AUS'] = 'AUS';
    a['NZL'] = 'NZL';
    a['EGY'] = 'EGY';
    a['IRQ'] = 'IRQ';
    a['AFG'] = 'AFG';
    a['NPL'] = 'NPL';
    a['LBR'] = 'LBR';
    return a;
  }
}
