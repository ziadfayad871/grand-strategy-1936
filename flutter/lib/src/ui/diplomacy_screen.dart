// The diplomacy screen: one row per nation the player can act on, with its
// numbers and the orders that are legal right now. Every figure and every reason
// comes from the bridge.
import 'package:flutter/material.dart';

import '../bridge/game_bridge.dart' show Json;
import 'game_controller.dart';
import 'screens.dart';
import 'sheet_frame.dart';
import 'strings.dart';

class DiplomacyScreen extends StatelessWidget {
  const DiplomacyScreen({
    super.key,
    required this.controller,
    required this.text,
  });
  final GameController controller;
  final L text;

  @override
  Widget build(BuildContext context) {
    final Json sheet = controller.panel ?? <String, dynamic>{};
    final List<Json> rows = ((sheet['rows'] as List<dynamic>?) ?? <dynamic>[])
        .cast<Json>();
    return SheetFrame(
      width: 620,
      child: Container(
        decoration: BoxDecoration(
          color: kPanel,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: const Color(0xFFB08A3E)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                const SizedBox(width: 14),
                Text(
                  text.pick('العلاقات', 'Diplomacy'),
                  style: ink(16, weight: FontWeight.w700),
                ),
                const Spacer(),
                IconButton(
                  onPressed: controller.closeCards,
                  icon: const Icon(Icons.close, size: 16, color: kInkDim),
                ),
              ],
            ),
            Flexible(
              child: SingleChildScrollView(
                primary: true,
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    for (final Json nation in rows)
                      _NationRow(
                        controller: controller,
                        text: text,
                        nation: nation,
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The seven diplomacy orders, said in Arabic. The bridge sends the English
/// label (as GameBridge.cs does); the screen is what translates it.
const Map<String, String> kOrderArabic = <String, String>{
  'acceptpeace': 'اعرض سلام أبيض',
  'peacetribute': 'سلام بجزية',
  'acceptalliance': 'اقبل الحلف',
  'breaktreaty': 'انقض المعاهدة',
  'tribute': 'ادفع جزية',
  'rebels': 'موّل المتمردين',
  'submit': 'خليه تابع',
};

class _NationRow extends StatelessWidget {
  const _NationRow({
    required this.controller,
    required this.text,
    required this.nation,
  });
  final GameController controller;
  final L text;
  final Json nation;

  @override
  Widget build(BuildContext context) {
    final List<Json> actions =
        ((nation['actions'] as List<dynamic>?) ?? <dynamic>[]).cast<Json>();
    final bool atWar = nation['atWar'] == true;
    final bool allied = nation['ally'] == true;
    final String name = controller.arabic
        ? '${nation['nameArabic'] ?? nation['name'] ?? ''}'
        : '${nation['name'] ?? ''}';
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
      decoration: BoxDecoration(
        color: kPanelHigh,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: atWar ? kDanger : (allied ? kAccent : const Color(0xFFB08A3E)),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(name, style: ink(14, weight: FontWeight.w700)),
              ),
              if (atWar) Text(text.war, style: ink(11, color: kDanger)),
              if (allied)
                Text(text.pick('حليف', 'ally'), style: ink(11, color: kAccent)),
              const SizedBox(width: 8),
              Text(
                '${nation['provinces'] ?? 0} ${text.provinces}',
                style: ink(11, color: kInkDim),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: <Widget>[
              for (final Json action in actions)
                Tooltip(
                  message:
                      '${action['enabled'] == true ? action['hint'] : action['hint']}',
                  child: GestureDetector(
                    onTap: action['enabled'] == true
                        ? () => controller.order(
                            '${action['verb']}',
                            <String, dynamic>{'tag': '${nation['tag']}'},
                          )
                        : null,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: action['enabled'] == true
                            ? kBg
                            : const Color(0xFF132540),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: action['enabled'] == true
                              ? const Color(0xFF4A3F2E)
                              : const Color(0xFF1B3350),
                        ),
                      ),
                      child: Text(
                        controller.arabic
                            ? (kOrderArabic['${action['verb']}'] ??
                                  '${action['label']}')
                            : '${action['label']}',
                        style: ink(
                          11,
                          color: action['enabled'] == true ? kInk : kInkDim,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
