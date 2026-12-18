// Port of src/GrandStrategy.Sim/World/Alliances.cs and Organizations.cs.
import '../map/province_map.dart';
import 'sim_model.dart';

class Alliances {
  static const List<List<String>> blocs1936 = [
    ['Axis', '⚔', 'DEU', 'DEU', 'ITA'],
    ['Anti-Comintern Pact', '🜲', 'DEU', 'DEU', 'JAP'],
    ['Comintern', '☭', 'SUN', 'SUN', 'MNG'],
    ['Little Entente', '🕊', 'CZS', 'CZS', 'YUG', 'ROM'],
    ['Balkan Pact', '⛰', 'YUG', 'YUG', 'ROM', 'GRC', 'TUR'],
    ['Franco-British Entente', '🌐', 'GBR', 'GBR', 'FRA'],
  ];

  static const List<List<String>> blocs2026 = [
    [
      'NATO', '🛡', 'USA', 'USA', 'CAN', 'GBR', 'FRA', 'DEU', 'ITA', 'ESP', 'POL', 'NLD', 'BEL', 'DNK', 'NOR',
      'PRT', 'GRC', 'TUR', 'CZE', 'SVK', 'HUN', 'ROU', 'BGR', 'EST', 'LVA', 'LTU', 'SVN', 'HRV',
      'ALB', 'MNE', 'MKD', 'ISL', 'LUX', 'FIN', 'SWE'
    ],
    ['CSTO', '★', 'RUS', 'RUS', 'BLR', 'ARM', 'KAZ', 'KGZ', 'TJK'],
    ['Shanghai Cooperation Organisation', '🐉', 'CHN', 'CHN', 'RUS', 'IND', 'PAK', 'IRN', 'KAZ', 'KGZ', 'TJK', 'UZB'],
    ['AUKUS', '⚓', 'USA', 'USA', 'GBR', 'AUS'],
  ];

  static List<Alliance> build(ProvinceMap map) {
    final List<Alliance> result = [];
    final List<List<String>> table = _is1936(map) ? blocs1936 : blocs2026;
    for (final List<String> row in table) {
      final Alliance alliance = Alliance()
        ..id = result.length + 1
        ..nameArabic = row[0]
        ..emblem = row[1]
        ..leadTag = row[2];
      for (int m = 3; m < row.length; m++) {
        final int id = map.findNationByTag(row[m]);
        if (id <= 0) continue;
        if (!alliance.members.contains(id)) alliance.members.add(id);
      }
      if (alliance.members.length >= 2) result.add(alliance);
    }
    return result;
  }

  static int power(WorldState world, Alliance? alliance) {
    if (alliance == null) return 0;
    int power = 0;
    for (final int id in alliance.members) {
      final NationState? member = world.nation(id);
      if (member == null || member.isDefeated) continue;
      power += world.countControlledBy(member.id) * 3;
      for (final Army a in world.armiesOf(member.id)) {
        power += a.strength;
      }
    }
    return power;
  }

  static int level(int power) {
    if (power >= 1200) return 5;
    if (power >= 600) return 4;
    if (power >= 250) return 3;
    if (power >= 90) return 2;
    return 1;
  }

  static bool _is1936(ProvinceMap map) => map.era.isNotEmpty && map.era.contains('1936');
}

class OrganizationKind {
  static const int universal = 1;
  static const int financial = 2;
  static const int trade = 3;
  static const int regional = 4;
  static const int commodity = 5;
  static const int political = 6;
  static const int historical = 7;
}

class Organizations {
  static const List<String> notSovereign2026 = [
    'ABW', 'AIA', 'ALD', 'ASM', 'ATF', 'BLM', 'BMU', 'COK', 'CUW', 'CYM', 'CYN', 'FLK', 'FRO', 'GGY',
    'GIB', 'GRL', 'GUM', 'HKG', 'IMN', 'JEY', 'MAC', 'MAF', 'MNP', 'MSR', 'NCL', 'NFK', 'NIU', 'PCN',
    'PRI', 'PYF', 'SHN', 'SPM', 'SXM', 'TCA', 'VGB', 'VIR', 'WLF', 'KOS', 'TWN', 'PSX', 'SAH', 'SOL'
  ];

  static const List<String> notImf = ['CUB', 'PRK'];
  static const List<String> notWorldBank = ['CUB', 'PRK', 'MCO', 'LIE', 'AND'];
  static const List<String> worldBankExtra = ['KOS'];

  static const List<String> eu27 = [
    'AUT', 'BEL', 'BGR', 'HRV', 'CYP', 'CZE', 'DNK', 'EST', 'FIN', 'FRA', 'DEU', 'GRC', 'HUN', 'IRL',
    'ITA', 'LVA', 'LTU', 'LUX', 'MLT', 'NLD', 'POL', 'PRT', 'ROU', 'SVK', 'SVN', 'ESP', 'SWE'
  ];

  static const List<String> opec11 = [
    'DZA', 'COG', 'GNQ', 'GAB', 'IRN', 'IRQ', 'KWT', 'LBY', 'NGA', 'SAU', 'VEN'
  ];

  static const List<String> brics11 = [
    'BRA', 'CHN', 'EGY', 'ETH', 'IND', 'IDN', 'IRN', 'RUS', 'SAU', 'ZAF', 'ARE'
  ];

  static const List<String> g20Countries = [
    'ARG', 'AUS', 'BRA', 'CAN', 'CHN', 'FRA', 'DEU', 'IND', 'IDN', 'ITA', 'JPN', 'KOR', 'MEX', 'RUS',
    'SAU', 'ZAF', 'TUR', 'GBR', 'USA'
  ];

  static const List<String> asean11 = [
    'BRN', 'KHM', 'IDN', 'LAO', 'MYS', 'MMR', 'PHL', 'SGP', 'THA', 'VNM', 'TLS'
  ];

  static const List<String> arabLeague22 = [
    'DZA', 'BHR', 'COM', 'DJI', 'EGY', 'IRQ', 'JOR', 'KWT', 'LBN', 'LBY', 'MRT', 'MAR', 'OMN', 'PSX',
    'QAT', 'SAU', 'SOM', 'SDN', 'SYR', 'TUN', 'ARE', 'YEM'
  ];

  static const List<String> africanUnion55 = [
    'AGO', 'BDI', 'BEN', 'BFA', 'BWA', 'CAF', 'CIV', 'CMR', 'COD', 'COG', 'COM', 'CPV', 'DJI', 'DZA',
    'EGY', 'ERI', 'ETH', 'GAB', 'GHA', 'GIN', 'GMB', 'GNB', 'GNQ', 'KEN', 'LBR', 'LBY', 'LSO', 'MAR',
    'MDG', 'MLI', 'MRT', 'MUS', 'MWI', 'MOZ', 'NAM', 'NER', 'NGA', 'RWA', 'SDN', 'SDS', 'SEN', 'SLE',
    'SOM', 'STP', 'SWZ', 'SYC', 'TCD', 'TGO', 'TUN', 'TZA', 'UGA', 'SAH', 'ZAF', 'ZMB', 'ZWE'
  ];

  static const List<String> africanUnionSuspended2026 = ['MLI', 'SDN', 'BFA', 'NER', 'MDG', 'GNB'];

  static const List<String> leagueOfNations1936 = [
    'AFG', 'ALB', 'AUS', 'AUT', 'BEL', 'BGR', 'BOL', 'CAN', 'CHE', 'CHI', 'CHL', 'COL', 'CUB', 'CZS',
    'DNK', 'DOM', 'ECU', 'ESP', 'EST', 'ETH', 'FIN', 'FRA', 'GBR', 'GRC', 'HTI', 'HUN', 'RAJ', 'IRN',
    'IRQ', 'IRE', 'ITA', 'LVA', 'LBR', 'LTU', 'LUX', 'MEX', 'NLD', 'NOR', 'NZL', 'PAN', 'PER', 'POL',
    'POR', 'ROM', 'SIA', 'SLV', 'SUN', 'SWE', 'TUR', 'URY', 'VEN', 'YUG', 'ZAF'
  ];

  static const List<String> bis1936 = ['BEL', 'FRA', 'DEU', 'ITA', 'GBR', 'JAP', 'CHE', 'SWE', 'NLD'];

  static List<Organization> build(ProvinceMap map) {
    final List<Organization> result = [];
    if (_is1936(map)) {
      _add(result, map, 'LON', 'League of Nations', OrganizationKind.historical, 'Founded 1920', 0.05, 1, false,
          leagueOfNations1936, null);
      _add(result, map, 'BIS', 'Bank for International Settlements', OrganizationKind.financial, 'Founded 1930', 0.0, 1,
          false, bis1936, null);
      return result;
    }
    final List<String> sovereigns = _sovereigns(map);
    _add(result, map, 'UN', 'United Nations', OrganizationKind.universal, 'Founded 1945', 0.0, 1, true,
        sovereigns, null);
    _add(result, map, 'IMF', 'International Monetary Fund', OrganizationKind.financial, 'Founded 1944', 0.0, 1, false,
        _without(sovereigns, notImf), null);
    _add(result, map, 'WB', 'World Bank', OrganizationKind.financial, 'Founded 1944', 0.0, 1, false,
        _without(sovereigns, notWorldBank), null, worldBankExtra);
    _add(result, map, 'EU', 'European Union', OrganizationKind.regional, 'Founded 1993', 0.12, 1, false, eu27, null);
    _add(result, map, 'OPEC', 'OPEC', OrganizationKind.commodity, 'Founded 1960', 0.10, 0, false, opec11, null);
    _add(result, map, 'BRICS', 'BRICS', OrganizationKind.political, 'Founded 2009', 0.04, 0, false, brics11, null);
    _add(result, map, 'G20', 'G20', OrganizationKind.political, 'Founded 1999', 0.05, 0, false, g20Countries, null);
    _add(result, map, 'ASEAN', 'ASEAN', OrganizationKind.regional, 'Founded 1967', 0.05, 0, false, asean11, null);
    _add(result, map, 'AL', 'Arab League', OrganizationKind.regional, 'Founded 1945', 0.05, 0, false, arabLeague22, null);
    _add(result, map, 'AU', 'African Union', OrganizationKind.regional, 'Founded 2002', 0.05, 0, false, africanUnion55,
        africanUnionSuspended2026);
    return result;
  }

  static List<String> _sovereigns(ProvinceMap map) {
    final List<String> result = [];
    for (int i = 1; i < map.nations.length; i++) {
      final String tag = map.nations[i].tag;
      if (tag.isEmpty) continue;
      final String lower = tag.toLowerCase();
      bool territory = false;
      for (final String t in notSovereign2026) {
        if (t.toLowerCase() == lower) {
          territory = true;
          break;
        }
      }
      if (!territory) result.add(tag);
    }
    return result;
  }

  static List<String> _without(List<String> from, List<String> excluded) {
    final List<String> result = [];
    for (final String s in from) {
      bool skip = false;
      for (final String e in excluded) {
        if (e.toLowerCase() == s.toLowerCase()) {
          skip = true;
          break;
        }
      }
      if (!skip) result.add(s);
    }
    return result;
  }

  static void _add(List<Organization> into, ProvinceMap map, String id, String name, int kind, String founded,
      double tradeBonus, int stabilityBonus, bool canSanction, List<String> tags, List<String>? suspendedTags,
      [List<String>? extraTags]) {
    final Organization organization = Organization()
      ..id = id
      ..nameArabic = name
      ..kind = kind
      ..foundedNote = founded
      ..tradeBonus = tradeBonus
      ..stabilityBonus = stabilityBonus
      ..canSanction = canSanction;
    for (final String tag in tags) {
      final int nation = map.findNationByTag(tag);
      if (nation <= 0) continue;
      if (!organization.members.contains(nation)) organization.members.add(nation);
    }
    if (extraTags != null) {
      for (final String tag in extraTags) {
        final int nation = map.findNationByTag(tag);
        if (nation <= 0) continue;
        if (!organization.members.contains(nation)) organization.members.add(nation);
      }
    }
    if (suspendedTags != null) {
      for (final String tag in suspendedTags) {
        final int nation = map.findNationByTag(tag);
        if (nation <= 0) continue;
        if (organization.members.contains(nation) && !organization.suspended.contains(nation)) {
          organization.suspended.add(nation);
        }
      }
    }
    if (organization.members.length >= 2) into.add(organization);
  }

  static bool _is1936(ProvinceMap map) => map.era.isNotEmpty && map.era.contains('1936');
}

class OrganizationSystem {
  static const int sanctionReputationFloor = 40;
  static const int sanctionWarMonths = 3;
  static const double sanctionIncomeFactor = 0.75;
  static const int sanctionStabilityDrain = 2;
}
