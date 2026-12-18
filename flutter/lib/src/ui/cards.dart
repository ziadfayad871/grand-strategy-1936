// The cards that open over the map. Each one prints only what the bridge sent,
// in the order the WebView build prints it.
import 'package:flutter/material.dart';

import '../bridge/game_bridge.dart' show Json;
import 'army_arabic.dart';
import 'game_controller.dart';
import 'screens.dart';
import 'strings.dart';

Json _asJson(Object? value) => value is Json ? value : <String, dynamic>{};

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

/// "Muslims 90% · Christians 10%" -> "مسلمون 90% · مسيحيون 10%", with each
/// figure embedded left-to-right so Arabic does not push the % in front of it.
String religionLineArabic(String raw, bool arabic) {
  if (!arabic) return raw;
  final List<String> parts = <String>[];
  for (final String segment in raw.split('·')) {
    final String trimmed = segment.trim();
    if (trimmed.isEmpty) continue;
    final RegExpMatch? match = RegExp(r'^(.*?)\s+(\d+)%$').firstMatch(trimmed);
    if (match == null) {
      parts.add(kReligionArabic[trimmed] ?? trimmed);
      continue;
    }
    final String name = match.group(1)!;
    parts.add('${kReligionArabic[name] ?? name} \u202A${match.group(2)}%\u202C');
  }
  return parts.join(' · ');
}

class _Sheet extends StatelessWidget {
  const _Sheet({required this.child, required this.onClose, required this.closeLabel});
  final Widget child;
  final VoidCallback onClose;
  final String closeLabel;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: kPanel,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFF3A3226)),
        boxShadow: const <BoxShadow>[
          BoxShadow(color: Color(0x66000000), blurRadius: 18, offset: Offset(0, 6)),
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
          Flexible(child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(14, 0, 14, 14), child: child)),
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
    final TextStyle style = ink(13, weight: FontWeight.w600, color: accent ? kAccent : kInk);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SizedBox(width: 110, child: Text(label, style: ink(12, color: kInkDim))),
          Expanded(
            child: Text(value, style: style),
          ),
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
            color: enabled ? kPanelHigh : const Color(0xFF191510),
            borderRadius: BorderRadius.circular(7),
            border: Border.all(color: enabled ? const Color(0xFF3E3527) : const Color(0xFF241F18)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(label,
                  style: ink(13, weight: FontWeight.w600, color: enabled ? kInk : kInkDim)),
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

class ProvinceCard extends StatelessWidget {
  const ProvinceCard({super.key, required this.controller, required this.text});
  final GameController controller;
  final L text;

  @override
  Widget build(BuildContext context) {
    final Json card = controller.provinceCard ?? <String, dynamic>{};
    final String title = '${card['title'] ?? ''}';
    final List<Json> armiesHere = controller.armies
        .where((Json army) => army['province'] == card['province'])
        .toList();
    return _Sheet(
      closeLabel: text.close,
      onClose: controller.closeCards,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(title, style: ink(18, weight: FontWeight.w700)),
          const SizedBox(height: 8),
          _Row(label: text.owner, value: '${card['ownerTag'] ?? ''}'),
          if (card['occupied'] == true)
            _Row(label: text.controller, value: '${card['controllerTag'] ?? ''}', accent: true),
          _Row(label: text.population, value: '${card['population'] ?? 0}'),
          _Row(label: text.supply, value: '${card['supplyInfo'] ?? ''}'),
          _Row(label: text.unrest, value: '${card['unrest'] ?? 0}'),
          _Row(label: text.building, value: '${card['building'] == 'Nothing' ? '—' : card['building']}'),
          _Row(
            label: text.religion,
            value: religionLineArabic('${card['religionLine'] ?? ''}', text.arabic),
          ),
          const SizedBox(height: 10),
          Text(text.armies, style: ink(12, color: kInkDim)),
          const SizedBox(height: 4),
          if (armiesHere.isEmpty)
            Text(text.noArmies, style: ink(12, color: kInkDim))
          else
            for (final Json army in armiesHere)
              _CardButton(
                label: '${army['typeArabic'] ?? 'Army'} · ${army['strength']} · ${army['stanceArabic'] ?? ''}',
                enabled: true,
                onTap: () => controller.selectArmy((army['id'] as num).toInt()),
              ),
          const SizedBox(height: 6),
          Text(text.actions, style: ink(12, color: kInkDim)),
          const SizedBox(height: 6),
          _CardButton(
            label: text.recruit,
            enabled: true,
            onTap: () => controller.order('recruit', <String, dynamic>{
              'province': card['province'],
              'strength': 10,
            }),
          ),
          _CardButton(
            label: text.build,
            enabled: true,
            onTap: () => controller.order('build', <String, dynamic>{
              'province': card['province'],
              'kind': 3,
            }),
          ),
          _CardButton(
            label: text.country,
            enabled: '${card['ownerTag'] ?? ''}'.isNotEmpty,
            onTap: () => controller.openCountry('${card['ownerTag']}'),
          ),
        ],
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
      if (nation is Json && '${nation['tag']}' == tag) return '${nation['nameArabic']}';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final Json panel = _asJson((controller.armyCard ?? <String, dynamic>{})['panel']);
    final List<dynamic> lines = (panel['lines'] as List<dynamic>?) ?? <dynamic>[];
    final List<Json> actions =
        ((panel['actions'] as List<dynamic>?) ?? <dynamic>[]).cast<Json>();

    final int armyId = (panel['army'] as num?)?.toInt() ?? -1;
    final Json stateArmy = controller.armies.firstWhere(
      (Json army) => army['id'] == armyId,
      orElse: () => <String, dynamic>{},
    );
    final String? here = _provinceArabic((stateArmy['province'] as num?)?.toInt() ?? -1);
    final String? movingTo = _provinceArabic((stateArmy['moveTarget'] as num?)?.toInt() ?? -1);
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
          const SizedBox(height: 8),
          for (final dynamic line in lines)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Text(
                text.arabic
                    ? armyLineArabic('$line', provinceArabic: here, moveToArabic: movingTo)
                    : '$line',
                style: ink(12),
              ),
            ),
          const SizedBox(height: 10),
          for (final Json action in actions)
            _CardButton(
              label: text.arabic
                  ? (kArmyLabels['${action['label']}'] ?? '${action['label']}')
                  : '${action['label']}',
              enabled: action['enabled'] == true,
              hint: text.arabic
                  ? armyHintArabic('${action['hint'] ?? ''}')
                  : '${action['hint'] ?? ''}',
              onTap: () => controller.order('${action['verb']}', <String, dynamic>{
                'army': panel['army'],
                if ((action['into'] as num?) != null) 'into': action['into'],
              }),
            ),
        ],
      ),
    );
  }
}

class CountryCard extends StatelessWidget {
  const CountryCard({super.key, required this.controller, required this.text});
  final GameController controller;
  final L text;

  @override
  Widget build(BuildContext context) {
    final Json card = controller.countryCard ?? <String, dynamic>{};
    final Json power = _asJson(card['power']);
    final Json stance = _asJson(card['stance']);
    final List<Json> actions = ((card['actions'] as List<dynamic>?) ?? <dynamic>[]).cast<Json>();
    final String tag = '${card['tag'] ?? ''}';
    return _Sheet(
      closeLabel: text.close,
      onClose: controller.closeCards,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text('${card['nameArabic'] ?? card['name'] ?? ''}', style: ink(18, weight: FontWeight.w700)),
          const SizedBox(height: 6),
          _Row(label: text.relation, value: '${card['relationLabel'] ?? ''} (${card['relation'] ?? 0})'),
          _Row(label: text.provinces, value: '${card['provinces'] ?? 0} · ${text.pick('عندنا', 'ours')} ${card['mine'] ?? 0}'),
          _Row(label: text.theirPower, value: '${power['army'] ?? 0} · ${power['treasury'] ?? 0}'),
          _Row(label: text.lastStance, value: '${stance['text'] ?? ''}'),
          const SizedBox(height: 10),
          for (final Json action in actions)
            _CardButton(
              label: '${action['label'] ?? ''}',
              effect: '${action['effect'] ?? ''}',
              enabled: action['enabled'] == true,
              hint: '${action['reason'] ?? ''}',
              onTap: () => controller.order('${action['verb']}', <String, dynamic>{'tag': tag}),
            ),
        ],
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
    final List<Json> wars = ((sheet['wars'] as List<dynamic>?) ?? <dynamic>[]).cast<Json>();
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
                  child: Text('${war['nameAr'] ?? war['name'] ?? ''}',
                      style: ink(15, weight: FontWeight.w700)),
                ),
                Text('${war['score'] ?? 0} / ${war['enemyScore'] ?? 0}',
                    style: ink(13, color: kAccent)),
              ],
            ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Text('${war['explain'] ?? ''}', style: ink(12, color: kInkDim)),
            ),
            _Row(label: text.held, value: '${war['held'] ?? 0}'),
            _Row(label: text.months, value: '${war['months'] ?? 0}'),
            const SizedBox(height: 6),
            Text(text.terms, style: ink(12, color: kInkDim)),
            const SizedBox(height: 4),
            for (final Json term in ((war['terms'] as List<dynamic>?) ?? <dynamic>[]).cast<Json>())
              _CardButton(
                label: '${term['label'] ?? ''}',
                enabled: term['accepts'] == true,
                hint: '${term['reason'] ?? ''}',
                onTap: () => controller.order('${term['id']}', <String, dynamic>{
                  'tag': war['tag'],
                  if (term['id'] == 'peacetribute') 'amount': term['tribute'],
                  if (term['id'] == 'peacecede') 'province': term['province'],
                }),
              ),
            const SizedBox(height: 10),
          ],
        ],
      ),
    );
  }
}
