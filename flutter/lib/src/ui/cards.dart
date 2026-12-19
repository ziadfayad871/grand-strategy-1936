// The cards that open over the map. Each one prints only what the bridge sent,
// in the order the WebView build prints it.
import 'package:flutter/material.dart';

import '../bridge/game_bridge.dart' show Json;
import '../map/sea_zones.dart';
import '../sim/economy/buildings.dart';
import 'army_arabic.dart';
import 'game_controller.dart';
import 'screens.dart';
import 'strings.dart';

Json _asJson(Object? value) => value is Json ? value : <String, dynamic>{};

/// A province's name the way the map is labelled: Arabic first when the UI is
/// Arabic and the engine knows the Arabic name, the Latin map name otherwise.
String _provinceName(Json? card, L text) {
  if (card == null) return '';
  final String arabic = '${card['titleArabic'] ?? ''}';
  if (text.arabic && arabic.isNotEmpty) return arabic;
  return '${card['title'] ?? ''}';
}

/// The engine names religions in English (`ReligionSlot.NameArabic` holds English
/// words in the C# reference), so the card says the known ones in Arabic and lets
/// anything it does not know through as it came.
const Map<String, String> kReligionArabic = <String, String>{
  'Muslims': 'مسلمون',
  'Christians': 'مسيحيون',
  'Jews': 'يهود',
  'Hindus': 'هندوس',
  'Buddhists': 'بوذيون',
  'Folk religions': 'ديانات شعبية',
  'No religion': 'بلا دين',
  'Others': 'أخرى',
};

/// The engine writes some faiths in lower case and with a bare count, so the
/// lookup ignores case and knows the plurals it uses.
String _religionName(String raw) {
  final String key = raw.trim();
  final String? exact = kReligionArabic[key];
  if (exact != null) return exact;
  final String lower = key.toLowerCase();
  for (final MapEntry<String, String> e in kReligionArabic.entries) {
    if (e.key.toLowerCase() == lower) return e.value;
  }
  const Map<String, String> extra = <String, String>{
    'other': 'أخرى',
    'others': 'أخرى',
    'faiths': 'أديان أخرى',
    'folk religion': 'ديانات شعبية',
    'irreligion': 'بلا دين',
    'no religion': 'بلا دين',
    'spiritism': 'روحانية',
  };
  return extra[lower] ?? key;
}

/// "Muslims 90% · Christians 10%" -> "مسلمون 90% · مسيحيون 10%", with each
/// figure embedded left-to-right so Arabic does not push the % in front of it.
String religionLineArabic(String raw, bool arabic) {
  if (!arabic) return raw;
  final List<String> parts = <String>[];
  for (final String segment in raw.split('·')) {
    final String trimmed = segment.trim();
    if (trimmed.isEmpty) continue;
    // The engine can pack two faiths into one segment ("others 1 faiths 18%"),
    // so every name/number pair is read out, not just the last one.
    final List<RegExpMatch> pairs =
        RegExp(r'([A-Za-z][A-Za-z ]*?)\s+(\d+)\s*%?').allMatches(trimmed).toList();
    if (pairs.isEmpty) {
      parts.add(_religionName(trimmed));
      continue;
    }
    for (final RegExpMatch pair in pairs) {
      final String name = pair.group(1)!.trim();
      parts.add('${_religionName(name)} \u202A${pair.group(2)}%\u202C');
    }
  }
  return parts.join(' · ');
}

class _Sheet extends StatelessWidget {
  const _Sheet({
    required this.child,
    required this.onClose,
    required this.closeLabel,
  });
  final Widget child;
  final VoidCallback onClose;
  final String closeLabel;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: kPanel,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFB08A3E)),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: Color(0x66000000),
            blurRadius: 18,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              const Spacer(),
              IconButton(
                onPressed: onClose,
                icon: const Icon(Icons.close, size: 16, color: kInkDim),
                tooltip: closeLabel,
              ),
            ],
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
              child: child,
            ),
          ),
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.label, required this.value, this.accent = false});
  final String label;
  final String value;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    final TextStyle style = ink(
      13,
      weight: FontWeight.w600,
      color: accent ? kAccent : kInk,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SizedBox(
            width: 110,
            child: Text(label, style: ink(12, color: kInkDim)),
          ),
          Expanded(child: Text(value, style: style)),
        ],
      ),
    );
  }
}

class _CardButton extends StatelessWidget {
  const _CardButton({
    required this.label,
    required this.enabled,
    required this.onTap,
    this.hint = '',
    this.effect = '',
  });
  final String label;
  final bool enabled;
  final VoidCallback onTap;
  final String hint;
  final String effect;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: GestureDetector(
        onTap: enabled ? onTap : null,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: BoxDecoration(
            color: enabled ? kPanelHigh : const Color(0xFF132540),
            borderRadius: BorderRadius.circular(7),
            border: Border.all(
              color: enabled
                  ? const Color(0xFF8E7233)
                  : const Color(0xFF1B3350),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                label,
                style: ink(
                  13,
                  weight: FontWeight.w600,
                  color: enabled ? kInk : kInkDim,
                ),
              ),
              if (effect.isNotEmpty)
                Text(effect, style: ink(11, color: kInkDim)),
              if (!enabled && hint.isNotEmpty)
                Text(hint, style: ink(11, color: kDanger)),
            ],
          ),
        ),
      ),
    );
  }
}

/// The province box. Age of Civilizations gives a province one small box, not a
/// dashboard: the name, the few figures that decide what you do next, and the
/// buttons you would actually press. Everything else lives in the panels.
class ProvinceCard extends StatelessWidget {
  const ProvinceCard({super.key, required this.controller, required this.text});
  final GameController controller;
  final L text;

  @override
  Widget build(BuildContext context) {
    final Json card = controller.provinceCard ?? <String, dynamic>{};
    final String title = _provinceName(card, text);
    final String latinName = '${card['title'] ?? ''}';
    final String owner = '${card['ownerTag'] ?? ''}';
    final String building = '${card['building'] ?? ''}';
    final Json forecast = _asJson(card['goodsForecast']);
    final List<Json> armiesHere = controller.armies
        .where((Json army) => army['province'] == card['province'])
        .toList();
    return _Sheet(
      closeLabel: text.close,
      onClose: controller.closeCards,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            title,
            style: ink(15, weight: FontWeight.w700),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          if (latinName.isNotEmpty && latinName != title)
            Text(
              latinName,
              style: ink(11, color: kInkDim),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          const SizedBox(height: 6),
          // one line of figures, the way the old game shows them: no labels, the
          // order is the same every time
          Wrap(
            spacing: 10,
            runSpacing: 4,
            children: <Widget>[
              _Figure(icon: Icons.flag, value: owner),
              _Figure(icon: Icons.people, value: '${card['population'] ?? 0}'),
              _Figure(
                icon: Icons.local_shipping,
                value: '${card['supplyInfo'] ?? ''}',
              ),
              _Figure(
                icon: Icons.warning_amber,
                value: '${card['unrest'] ?? 0}',
                warn:
                    (card['unrest'] as num?) != null &&
                    (card['unrest'] as num) > 30,
              ),
              if (card['occupied'] == true)
                _Figure(
                  icon: Icons.gavel,
                  value: '${card['controllerTag'] ?? ''}',
                  warn: true,
                ),
            ],
          ),
          if (building.isNotEmpty && building != 'Nothing') ...<Widget>[
            const SizedBox(height: 4),
            _Figure(
              icon: Icons.home_work,
              value: card['underConstruction'] == true
                  ? '$building · ${card['buildProgress']}%'
                  : building,
            ),
          ],
          if (forecast['goods'] != null) ...<Widget>[
            const SizedBox(height: 4),
            _ProvinceEconomyLine(forecast: forecast, text: text),
          ],
          // the religion line the WebView card carries, kept as one dim line so the
          // box stays one small box
          if ('${card['religionLine'] ?? ''}'.isNotEmpty) ...<Widget>[
            const SizedBox(height: 4),
            Text(
              religionLineArabic('${card['religionLine'] ?? ''}', text.arabic),
              style: ink(11, color: kInkDim),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
          if (armiesHere.isNotEmpty) ...<Widget>[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: <Widget>[
                for (final Json army in armiesHere)
                  _SmallButton(
                    label:
                        '${army['strength']} · ${army['stanceArabic'] ?? ''}',
                    onTap: () =>
                        controller.selectArmy((army['id'] as num).toInt()),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: <Widget>[
              _SmallButton(
                label: text.recruit,
                onTap: controller.canRecruitHere
                    ? controller.recruitHere
                    : null,
              ),
              _SmallButton(
                label: text.build,
                onTap: controller.canBuildHere ? controller.buildHere : null,
              ),
              if (controller.canMoveHere)
                _SmallButton(label: text.move, onTap: controller.moveHere),
              _SmallButton(
                label: text.country,
                onTap: owner.isEmpty
                    ? null
                    : () => controller.openCountry(owner),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ProvinceEconomyLine extends StatelessWidget {
  const _ProvinceEconomyLine({required this.forecast, required this.text});
  final Json forecast;
  final L text;

  @override
  Widget build(BuildContext context) {
    final String goods = text.pick(
      'بضائع ${forecast['goods']}/شهر',
      '${forecast['goods']} goods/mo',
    );
    final String unit = text.pick('بضائع/شهر', 'goods/mo');
    final Object? cost = forecast['factoryCost'];
    final String gain = '\u2066+${forecast['factoryGoodsGain']}\u2069 $unit';
    final String line = cost == null
        ? text.pick(
            '$goods · دخل البضائع ${forecast['revenue']}',
            '$goods · ${forecast['revenue']} goods revenue',
          )
        : text.pick(
            '$goods · مصنع $cost · $gain',
            '$goods · Factory $cost · $gain',
          );
    return Tooltip(
      message: cost == null
          ? text.pick(
              'تقدير شهري حسب الإنتاج الحالي',
              'Monthly estimate at current output',
            )
          : text.pick(
              'تكلفة المصنع مرة واحدة. العائد الشهري تقديري؛ مدة البناء ${forecast['factoryMonths']} شهور.',
              'Factory cost is paid once. Monthly gain is estimated; build time: ${forecast['factoryMonths']} months.',
            ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: AlignmentDirectional.centerStart,
        child: Text(
          line,
          maxLines: 1,
          style: ink(
            12,
            color: forecast['canAffordFactory'] == false ? kDanger : kInk,
          ),
        ),
      ),
    );
  }
}

/// One figure in the province line: an icon and a value, nothing else.
class _Figure extends StatelessWidget {
  const _Figure({required this.icon, required this.value, this.warn = false});
  final IconData icon;
  final String value;
  final bool warn;

  @override
  Widget build(BuildContext context) {
    if (value.isEmpty) return const SizedBox.shrink();
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Icon(icon, size: 13, color: warn ? kDanger : kInkDim),
        const SizedBox(width: 3),
        Text(
          value,
          style: ink(12, weight: FontWeight.w600, color: warn ? kDanger : kInk),
        ),
      ],
    );
  }
}

/// A compact button: one short line, one tap, the same size for every action.
class _SmallButton extends StatelessWidget {
  const _SmallButton({required this.label, required this.onTap});
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final bool enabled = onTap != null;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
          color: enabled ? kPanelHigh : const Color(0xFF132540),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: enabled ? const Color(0xFF8E7233) : const Color(0xFF1B3350),
          ),
        ),
        child: Text(
          label,
          style: ink(
            12,
            weight: FontWeight.w600,
            color: enabled ? kInk : kInkDim,
          ),
        ),
      ),
    );
  }
}

class ArmyCard extends StatelessWidget {
  const ArmyCard({super.key, required this.controller, required this.text});
  final GameController controller;
  final L text;

  /// The map's own Arabic name for a province, so no English place name lands
  /// inside an Arabic sentence.
  String? _provinceArabic(int id) {
    if (id < 0 || id >= controller.map.provinces.length) return null;
    final String name = controller.map.provinces[id].nameArabic;
    return name.isEmpty ? null : name;
  }

  /// The nation's Arabic name, from the boot list the country picker uses.
  String? _nationArabic(String tag) {
    final List<dynamic> nations =
        (controller.boot?['nations'] as List<dynamic>?) ?? <dynamic>[];
    for (final dynamic nation in nations) {
      if (nation is Json && '${nation['tag']}' == tag)
        return '${nation['nameArabic']}';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final Json panel = _asJson(
      (controller.armyCard ?? <String, dynamic>{})['panel'],
    );
    final List<dynamic> lines =
        (panel['lines'] as List<dynamic>?) ?? <dynamic>[];
    final List<Json> actions =
        ((panel['actions'] as List<dynamic>?) ?? <dynamic>[]).cast<Json>();

    final int armyId = (panel['army'] as num?)?.toInt() ?? -1;
    final Json stateArmy = controller.armies.firstWhere(
      (Json army) => army['id'] == armyId,
      orElse: () => <String, dynamic>{},
    );
    final String? here = _provinceArabic(
      (stateArmy['province'] as num?)?.toInt() ?? -1,
    );
    final String? movingTo = _provinceArabic(
      (stateArmy['moveTarget'] as num?)?.toInt() ?? -1,
    );
    final String? owner = _nationArabic('${panel['ownerTag'] ?? ''}');

    return _Sheet(
      closeLabel: text.close,
      onClose: () => controller.closeCards(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            text.arabic
                ? armyTitleArabic('${panel['title'] ?? ''}', owner)
                : '${panel['title'] ?? ''}',
            style: ink(16, weight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          // the army's own lines, tight: no padding between them, so the box stays
          // one small box
          for (final dynamic line in lines)
            Text(
              text.arabic
                  ? armyLineArabic(
                      '$line',
                      provinceArabic: here,
                      moveToArabic: movingTo,
                    )
                  : '$line',
              style: ink(12),
            ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: <Widget>[
              for (final Json action in actions)
                _ActionChip(
                  label: text.arabic
                      ? (kArmyLabels['${action['label']}'] ??
                            '${action['label']}')
                      : '${action['label']}',
                  effect: '',
                  hint: text.arabic
                      ? armyHintArabic('${action['hint'] ?? ''}')
                      : '${action['hint'] ?? ''}',
                  enabled: action['enabled'] == true,
                  onTap: () =>
                      controller.order('${action['verb']}', <String, dynamic>{
                        'army': panel['army'],
                        if ((action['into'] as num?) != null)
                          'into': action['into'],
                      }),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The country box, in the same compact shape as the province box: the name, one
/// line of figures, the last thing they said, and the moves you can make.
class CountryCard extends StatelessWidget {
  const CountryCard({super.key, required this.controller, required this.text});
  final GameController controller;
  final L text;

  @override
  Widget build(BuildContext context) {
    final Json card = controller.countryCard ?? <String, dynamic>{};
    final Json power = _asJson(card['power']);
    final Json stance = _asJson(card['stance']);
    final List<Json> actions =
        ((card['actions'] as List<dynamic>?) ?? <dynamic>[]).cast<Json>();
    final String tag = '${card['tag'] ?? ''}';
    final String stanceText = '${stance['text'] ?? ''}';
    // Your own province opens your country card so the map stays about the
    // country, with the province's orders, recruit and build one tap away.
    final Json? province = controller.provinceCard;
    final String mineTag = '${controller.player?['tag'] ?? ''}';
    final bool ownProvince =
        province != null && tag.isNotEmpty && tag == mineTag;
    final String provinceTitle = _provinceName(province, text);
    return _Sheet(
      closeLabel: text.close,
      onClose: controller.closeCards,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            '${card['nameArabic'] ?? card['name'] ?? ''}',
            style: ink(15, weight: FontWeight.w700),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 10,
            runSpacing: 4,
            children: <Widget>[
              _Figure(
                icon: Icons.handshake,
                value: '${card['relationLabel'] ?? ''}',
              ),
              _Figure(
                icon: Icons.map,
                value:
                    '${text.pick('عندنا', 'ours')} ${card['mine'] ?? 0} · ${text.pick('لهم', 'theirs')} ${card['provinces'] ?? 0}',
              ),
              _Figure(
                icon: Icons.flag,
                value: '${text.pick('أقاليم أساسية', 'CORES')} ${card['cores'] ?? 0}',
              ),
              _Figure(icon: Icons.shield, value: '${power['army'] ?? 0}'),
              _Figure(
                icon: Icons.account_balance,
                value: '${power['treasury'] ?? 0}',
              ),
            ],
          ),
          if (stanceText.isNotEmpty) ...<Widget>[
            const SizedBox(height: 4),
            Text(
              stanceText,
              style: ink(11, color: kInkDim),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
          if (ownProvince) ...<Widget>[
            const SizedBox(height: 6),
            Text(
              '${text.pick('المحافظة', 'Province')}: $provinceTitle',
              style: ink(12, weight: FontWeight.w700, color: kAccent),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: <Widget>[
                _SmallButton(
                  label: text.pick('أوامر المحافظة', 'Province orders'),
                  onTap: controller.openOrders,
                ),
                _SmallButton(
                  label: text.pick('تجنيد', 'Recruit'),
                  onTap: controller.canRecruitHere
                      ? controller.openRecruit
                      : null,
                ),
                _SmallButton(
                  label: text.pick('ابنِ', 'Build'),
                  onTap: controller.canBuildHere ? controller.buildHere : null,
                ),
                if (controller.canMoveHere)
                  _SmallButton(label: text.move, onTap: controller.moveHere),
              ],
            ),
          ],
          if (!ownProvince) ...<Widget>[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: <Widget>[
                for (final Json action in actions)
                  _ActionChip(
                    label: '${action['label'] ?? ''}',
                    effect: '${action['effect'] ?? ''}',
                    hint: '${action['reason'] ?? ''}',
                    enabled: action['enabled'] == true,
                    onTap: () => controller.order(
                      '${action['verb']}',
                      <String, dynamic>{'tag': tag},
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// The sea, when the player taps it: which water this is, who has ships in it,
/// and the ports on it that are his. It is the same small box as a province,
/// because the sea is another place on the same map, not a different screen.
class SeaCard extends StatelessWidget {
  const SeaCard({super.key, required this.controller, required this.text});
  final GameController controller;
  final L text;

  String _seaTitle() {
    final Json card = controller.seaCard ?? <String, dynamic>{};
    final int zone = controller.selectedSea;
    final String? own = controller.arabic
        ? SeaZoneShapes.loaded?.nameArabicOf(zone)
        : SeaZoneShapes.loaded?.nameOf(zone);
    if (own != null && own.isNotEmpty) return own;
    return '${card['name'] ?? ''}';
  }

  @override
  Widget build(BuildContext context) {
    final Json card = controller.seaCard ?? <String, dynamic>{};
    final List<Json> fleets =
        ((card['fleets'] as List<dynamic>?) ?? <dynamic>[]).cast<Json>();
    final List<Json> ports = ((card['ports'] as List<dynamic>?) ?? <dynamic>[]).cast<Json>();
    final List<String> next =
        ((card['neighbourNames'] as List<dynamic>?) ?? <dynamic>[]).cast<String>();
    final bool hasFleet = controller.selectedFleet >= 0;
    return _Sheet(
      closeLabel: text.close,
      onClose: controller.closeCards,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          // the sea province the player opened, then the water it belongs to
          Text(_seaTitle(), style: ink(15, weight: FontWeight.w700), maxLines: 2),
          const SizedBox(height: 4),
          Text('${card['name'] ?? ''} · ${card['oceanName'] ?? ''}',
              style: ink(11, color: kInkDim)),
          const SizedBox(height: 8),
          if (fleets.isEmpty)
            Text(text.pick('لا توجد سفن هنا', 'no ships here'), style: ink(12, color: kInkDim))
          else
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: <Widget>[
                for (final Json fleet in fleets)
                  _SmallButton(
                    label: '${fleet['nameArabic'] ?? fleet['tag'] ?? ''} · ${fleet['ships'] ?? 0}',
                    onTap: (fleet['mine'] as bool? ?? false)
                        ? () => controller.selectFleet((fleet['id'] as num).toInt())
                        : null,
                  ),
              ],
            ),
          if (hasFleet) ...<Widget>[
            const SizedBox(height: 8),
            _SmallButton(
              label: text.pick('أبحر هنا', 'Sail here'),
              onTap: controller.sailHere,
            ),
          ],
          if (ports.isNotEmpty) ...<Widget>[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: <Widget>[
                for (final Json port in ports)
                  _SmallButton(
                    label: text.pick('أنزل · ${port['name'] ?? ''}', 'Put in · ${port['name'] ?? ''}'),
                    onTap: hasFleet
                        ? () => controller.unloadHere((port['province'] as num).toInt())
                        : null,
                  ),
              ],
            ),
          ],
          if (next.isNotEmpty) ...<Widget>[
            const SizedBox(height: 6),
            Text(next.take(3).join(' · '),
                style: ink(11, color: kInkDim), maxLines: 2, overflow: TextOverflow.ellipsis),
          ],
        ],
      ),
    );
  }
}

/// A country move: the label, what it costs, and why it cannot be pressed when it
/// cannot be pressed - all in one chip.
class _ActionChip extends StatelessWidget {
  const _ActionChip({
    required this.label,
    required this.effect,
    required this.hint,
    required this.enabled,
    required this.onTap,
  });
  final String label;
  final String effect;
  final String hint;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final String shown = effect.isEmpty ? label : '$label · $effect';
    final String blocked = !enabled && hint.isNotEmpty ? hint : '';
    return GestureDetector(
      onTap: enabled ? onTap : null,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
          color: enabled ? kPanelHigh : const Color(0xFF132540),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: enabled ? const Color(0xFF8E7233) : const Color(0xFF1B3350),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              shown,
              style: ink(
                12,
                weight: FontWeight.w600,
                color: enabled ? kInk : kInkDim,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            if (blocked.isNotEmpty)
              Text(
                blocked,
                style: ink(10, color: kDanger),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
          ],
        ),
      ),
    );
  }
}

class WarSheet extends StatelessWidget {
  const WarSheet({super.key, required this.controller, required this.text});
  final GameController controller;
  final L text;

  @override
  Widget build(BuildContext context) {
    final Json sheet = controller.warScreen ?? <String, dynamic>{};
    final List<Json> wars = ((sheet['wars'] as List<dynamic>?) ?? <dynamic>[])
        .cast<Json>();
    return _Sheet(
      closeLabel: text.close,
      onClose: controller.closeCards,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(text.war, style: ink(18, weight: FontWeight.w700)),
          const SizedBox(height: 8),
          if (wars.isEmpty) Text(text.noWars, style: ink(13, color: kInkDim)),
          for (final Json war in wars) ...<Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    '${war['nameAr'] ?? war['name'] ?? ''}',
                    style: ink(15, weight: FontWeight.w700),
                  ),
                ),
                Text(
                  '${war['score'] ?? 0} / ${war['enemyScore'] ?? 0}',
                  style: ink(13, color: kAccent),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Text(
                '${war['explain'] ?? ''}',
                style: ink(12, color: kInkDim),
              ),
            ),
            _Row(label: text.held, value: '${war['held'] ?? 0}'),
            _Row(label: text.months, value: '${war['months'] ?? 0}'),
            const SizedBox(height: 6),
            Text(text.terms, style: ink(12, color: kInkDim)),
            const SizedBox(height: 4),
            for (final Json term
                in ((war['terms'] as List<dynamic>?) ?? <dynamic>[])
                    .cast<Json>())
              _CardButton(
                label: '${term['label'] ?? ''}',
                enabled: term['accepts'] == true,
                hint: '${term['reason'] ?? ''}',
                onTap: () => controller.order(
                  '${term['id']}',
                  <String, dynamic>{
                    'tag': war['tag'],
                    if (term['id'] == 'peacetribute') 'amount': term['tribute'],
                    if (term['id'] == 'peacecede') 'province': term['province'],
                  },
                ),
              ),
            const SizedBox(height: 10),
          ],
        ],
      ),
    );
  }
}

Widget _section(String title) {
  return Padding(
    padding: const EdgeInsets.only(top: 10, bottom: 6),
    child: Row(
      children: <Widget>[
        Text(
          title,
          style: ink(11, weight: FontWeight.w700, color: kAccent),
        ),
        const SizedBox(width: 8),
        const Expanded(child: Divider(color: Color(0xFFB08A3E), height: 1)),
      ],
    ),
  );
}

/// The bar that appears along the bottom when the province is not yours, in the
/// order the reference puts it: MOVE, RECRUIT, MORE, MOVE TO, GENOCIDE, with the
/// owner and its cores written underneath.
class ProvinceActionBar extends StatelessWidget {
  const ProvinceActionBar({
    super.key,
    required this.controller,
    required this.text,
  });
  final GameController controller;
  final L text;

  @override
  Widget build(BuildContext context) {
    final Json card = controller.provinceCard ?? <String, dynamic>{};
    final bool busy = controller.resolvingTurn;
    final String owner = '${card['ownerName'] ?? card['ownerTag'] ?? ''}';
    final int cores = (card['ownerCores'] as num?)?.toInt() ?? 0;
    final List<(String, bool, VoidCallback)> buttons = <(String, bool, VoidCallback)>[
      (text.pick('تحريك', 'MOVE'), !busy && controller.canMoveHere, controller.moveHere),
      (text.pick('تجنيد', 'RECRUIT'), !busy, controller.openRecruit),
      (text.pick('المزيد', 'MORE'), true, controller.openOrders),
      (text.pick('تنقل إلى', 'MOVE TO'), !busy, controller.startMoveTo),
      (text.pick('إبادة', 'GENOCIDE'), !busy, controller.genocideHere),
    ];
    return Container(
      decoration: BoxDecoration(
        color: kPanel,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFB08A3E)),
        boxShadow: const <BoxShadow>[
          BoxShadow(color: Color(0x66000000), blurRadius: 16, offset: Offset(0, -4)),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(8, 7, 8, 7),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              for (int i = 0; i < buttons.length; i++)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: _BarButton(
                    label: buttons[i].$1,
                    enabled: buttons[i].$2,
                    onTap: buttons[i].$3,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            owner.isEmpty
                ? ''
                : (cores > 0 ? '$owner · ${text.pick('أقاليم أساسية', 'CORES')} $cores' : owner),
            style: ink(11, color: kInkDim),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

class _BarButton extends StatelessWidget {
  const _BarButton({required this.label, required this.enabled, required this.onTap});
  final String label;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: enabled ? onTap : null,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: enabled ? kPanelHigh : const Color(0xFF132540),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: enabled ? const Color(0xFFCBA95C) : const Color(0xFF1B3350),
          ),
        ),
        child: Text(
          label,
          style: ink(12, weight: FontWeight.w700, color: enabled ? kInk : kInkDim),
        ),
      ),
    );
  }
}

/// MORE: the scrolling province panel, sectioned the way the reference sections
/// it. Every row is an order the engine really takes, with its price and effect.
class ProvinceOrdersSheet extends StatelessWidget {
  const ProvinceOrdersSheet({
    super.key,
    required this.controller,
    required this.text,
  });
  final GameController controller;
  final L text;

  @override
  Widget build(BuildContext context) {
    final Json card = controller.provinceCard ?? <String, dynamic>{};
    final List<Json> decrees =
        ((card['decrees'] as List<dynamic>?) ?? <dynamic>[]).cast<Json>();
    final bool busy = controller.resolvingTurn;
    final bool mine = controller.provinceIsMine;
    final List<(String, bool, String, VoidCallback)> buildings =
        <(String, bool, String, VoidCallback)>[
      (
        text.pick('بناء الكل', 'BUILD ALL'),
        !busy && mine,
        text.pick('مصنع في كل محافظة تملكها', 'A factory in every province you hold'),
        () => controller.order('batchbuild', <String, dynamic>{'kind': BuildingKind.civilianFactory}),
      ),
      (
        text.pick('تحصين', 'FORTRESS'),
        !busy && mine,
        '${text.pick('تحصين', 'fortification')} ${card['fortification'] ?? 0}',
        () => controller.order('fort', <String, dynamic>{'province': card['province']}),
      ),
      for (final BuildingSpec spec in Buildings.all)
        (
          spec.nameArabic,
          !busy && mine && card['building'] == 'Nothing',
          '${spec.cost} · ${spec.months} ${text.pick('شهر', 'months')} · ${_effectWords(spec, text)}',
          () => controller.order('build', <String, dynamic>{
            'province': card['province'],
            'kind': spec.kind,
          }),
        ),
    ];
    String decreeLabel(String id) {
      switch (id) {
        case 'festival':
          return text.pick('مهرجان', 'FESTIVAL');
        case 'assimilate':
          return text.pick('استيعاب', 'ASSIMILATE');
        case 'investEconomy':
          return text.pick('استثمار اقتصادي', 'INVEST (ECONOMY)');
        case 'investInfrastructure':
          return text.pick('استثمار بنية تحتية', 'INVEST (INFRASTRUCTURE)');
        case 'plunder':
          return text.pick('نهب', 'PLUNDER');
        case 'genocide':
          return text.pick('إبادة', 'GENOCIDE');
        case 'abandon':
          return text.pick('ترك المحافظة', 'ABANDON');
        default:
          return id;
      }
    }

    return _Sheet(
      closeLabel: text.close,
      onClose: controller.closeOrders,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            _provinceName(controller.provinceCard, text),
            style: ink(15, weight: FontWeight.w700),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 8),
          _section(text.pick('مباني', 'BUILDINGS')),
          for (final (String, bool, String, VoidCallback) row in buildings)
            _CardButton(
              label: row.$1,
              effect: row.$3,
              enabled: row.$2,
              hint: row.$2 ? '' : text.pick('مش متاح دلوقتي', 'Not available now'),
              onTap: row.$4,
            ),
          _section(text.pick('مراسيم', 'DECREES')),
          for (final Json decree in decrees)
            _CardButton(
              label: decreeLabel('${decree['id']}'),
              effect: _decreeEffect(decree, text),
              enabled: !busy && decree['enabled'] == true,
              hint: text.pick('مش متاح دلوقتي', 'Not available now'),
              onTap: () => controller.decree(_decreeVerb('${decree['id']}')),
            ),
          _section(text.pick('الجيش', 'ARMY')),
          _CardButton(
            label: text.pick('تجنيد', 'CONSCRIPT'),
            effect: text.pick('جيش يتدرّب على مدى شهور', 'Troops trained over months'),
            enabled: !busy && mine,
            hint: '',
            onTap: controller.openRecruit,
          ),
          _CardButton(
            label: text.pick('تسريح الجيش', 'DISBAND ARMY'),
            effect: '',
            enabled: !busy && controller.armies.any((Json a) => a['province'] == card['province'] && a['mine'] == true),
            hint: text.pick('مفيش جيش هنا', 'No army here'),
            onTap: () {
              for (final Json army in controller.armies) {
                if (army['province'] == card['province'] && army['mine'] == true) {
                  controller.order('disband', <String, dynamic>{'army': army['id']});
                  return;
                }
              }
            },
          ),
          _CardButton(
            label: text.pick('نهب', 'PLUNDER'),
            effect: '',
            enabled: !busy && decrees.any((Json d) => d['id'] == 'plunder' && d['enabled'] == true),
            hint: text.pick('لازم تكون محتل المحافظة', 'You have to hold it by force'),
            onTap: () => controller.decree('plunder'),
          ),
          _section(text.pick('المحافظة', 'PROVINCE')),
          _CardButton(
            label: text.pick('ترك المحافظة', 'ABANDON'),
            effect: '',
            enabled: !busy && decrees.any((Json d) => d['id'] == 'abandon' && d['enabled'] == true),
            hint: text.pick('مش متاح دلوقتي', 'Not available now'),
            onTap: () => controller.decree('abandonp'),
          ),
        ],
      ),
    );
  }

  static String _decreeVerb(String id) {
    switch (id) {
      case 'investEconomy':
        return 'investeconomy';
      case 'investInfrastructure':
        return 'investinfra';
      case 'abandon':
        return 'abandonp';
      default:
        return id;
    }
  }

  static String _decreeEffect(Json decree, L text) {
    final int cost = (decree['cost'] as num?)?.toInt() ?? 0;
    final int effect = (decree['effect'] as num?)?.toInt() ?? 0;
    final String money = cost > 0 ? '$cost' : text.pick('ببلاش', 'free');
    return '$money · ${effect >= 0 ? '+' : ''}$effect';
  }

  static String _effectWords(BuildingSpec spec, L text) {
    final List<String> parts = <String>[];
    if (spec.food != 0) parts.add('${text.pick('أكل', 'food')} +${spec.food}');
    if (spec.water != 0) parts.add('${text.pick('مياه', 'water')} +${spec.water}');
    if (spec.goods != 0) parts.add('${text.pick('بضائع', 'goods')} +${spec.goods}');
    if (spec.weapons != 0) parts.add('${text.pick('سلاح', 'weapons')} +${spec.weapons}');
    if (spec.trade != 0) parts.add('${text.pick('تجارة', 'trade')} +${spec.trade}');
    if (spec.defense != 0) parts.add('${text.pick('دفاع', 'defence')} +${spec.defense}');
    if (spec.movement != 0) parts.add('${text.pick('حركة', 'movement')} +${spec.movement}');
    if (spec.tax != 0) parts.add('${text.pick('ضرائب', 'tax')} +${spec.tax}');
    return parts.join(' · ');
  }
}

/// RECRUIT: the conscript row with what it costs, then the order in progress
/// with how many of them are ready and how many turns are left.
class RecruitSheet extends StatelessWidget {
  const RecruitSheet({
    super.key,
    required this.controller,
    required this.text,
    required this.marchOn,
    required this.onMarchOn,
  });
  final GameController controller;
  final L text;
  final bool marchOn;
  final ValueChanged<bool> onMarchOn;

  @override
  Widget build(BuildContext context) {
    final Json card = controller.provinceCard ?? <String, dynamic>{};
    final Json? order = card['recruitOrder'] is Json ? card['recruitOrder'] as Json : null;
    final bool busy = controller.resolvingTurn;
    final int target = (order?['target'] as num?)?.toInt() ?? 100;
    final int ready = (order?['ready'] as num?)?.toInt() ?? 0;
    final int turns = (order?['turnsLeft'] as num?)?.toInt() ?? 0;
    final int cost = (order?['cost'] as num?)?.toInt() ?? 0;
    final double progress = target <= 0 ? 0 : (ready / target).clamp(0, 1).toDouble();
    return _Sheet(
      closeLabel: text.close,
      onClose: controller.closeOrders,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            _provinceName(card, text),
            style: ink(15, weight: FontWeight.w700),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 8),
          _Row(
            label: text.pick('تجنيد', 'CONSCRIPT'),
            value: '$target · $cost',
            accent: order == null,
          ),
          const SizedBox(height: 6),
          GestureDetector(
            onTap: () => onMarchOn(!marchOn),
            child: Row(
              children: <Widget>[
                Icon(
                  marchOn ? Icons.check_box : Icons.check_box_outline_blank,
                  size: 16,
                  color: marchOn ? kAccent : kInkDim,
                ),
                const SizedBox(width: 6),
                Text(text.pick('جنّد وتحرّك', 'Recruit and move'), style: ink(12)),
              ],
            ),
          ),
          const SizedBox(height: 8),
          if (order == null)
            _CardButton(
              label: text.pick('ابدأ التجنيد', 'START RECRUITMENT'),
              effect: '$cost · $target',
              enabled: !busy,
              hint: '',
              onTap: () => controller.orderRecruit(target, marchOn: marchOn),
            )
          else ...<Widget>[
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 10,
                backgroundColor: const Color(0xFF132540),
                valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF3E7D3A)),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '$ready / $target · $turns ${text.pick('تيرن', 'turns')}',
              style: ink(11, color: kInkDim),
            ),
            const SizedBox(height: 8),
            Row(
              children: <Widget>[
                _SmallButton(
                  label: text.pick('التيرن الجاي', 'NEXT TURN'),
                  onTap: busy ? null : controller.nextMonth,
                ),
                const SizedBox(width: 8),
                _SmallButton(
                  label: text.pick('تسريح', 'DISBAND'),
                  onTap: busy ? null : controller.cancelRecruitHere,
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
