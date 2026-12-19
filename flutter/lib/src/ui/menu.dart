// The menu and the panel sheet. The sheet is a faithful renderer of whatever the
// bridge sends: a label and a value for every scalar, a table for every list of
// rows. It exists so every ported panel is reachable and honest now, and each
// panel gets its bespoke layout as its screen lands.
import 'package:flutter/material.dart';

import '../bridge/game_bridge.dart' show Json;
import 'game_controller.dart';
import 'screens.dart';
import 'sheet_frame.dart';
import 'strings.dart';

class Section {
  const Section(this.title, this.verbs);
  final String title;
  final List<List<String>> verbs; // [verb, Arabic label, English label]
}

/// The three screens that hold a group of panels, and the verbs each one needs.
const Map<String, List<String>> kGroups = <String, List<String>>{
  'economy': <String>[
    'bank',
    'resources',
    'water',
    'customs',
    'industry',
    'infrastructure',
    'society',
  ],
  'politics': <String>['politics', 'press', 'factions', 'unrest', 'characters'],
  'record': <String>['log', 'timeline', 'score', 'book'],
};

const List<Section> kSections = <Section>[
  Section('الاقتصاد', <List<String>>[
    <String>['economy', 'الاقتصاد', 'Economy'],
  ]),
  Section('السياسة', <List<String>>[
    <String>['politics', 'السياسة', 'Politics'],
  ]),
  Section('السجل', <List<String>>[
    <String>['record', 'سجل الحملة', 'Campaign record'],
  ]),
  Section('الدبلوماسية', <List<String>>[
    <String>['diplomacy', 'العلاقات', 'Diplomacy'],
    <String>['covert', 'الحرب الخفية', 'Covert'],
  ]),
  Section('الجيش', <List<String>>[
    <String>['warscreen', 'الحرب', 'War'],
    <String>['research', 'البحث', 'Research'],
  ]),
];

class MenuSheet extends StatelessWidget {
  const MenuSheet({
    super.key,
    required this.controller,
    required this.text,
    required this.onPick,
  });
  final GameController controller;
  final L text;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    return SheetFrame(width: 420, child: _sheet());
  }

  Widget _sheet() {
    return Container(
      decoration: BoxDecoration(
        color: kPanel,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFF3A3226)),
      ),
      child: SingleChildScrollView(
        primary: true,
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Text(text.menu, style: ink(17, weight: FontWeight.w700)),
                const Spacer(),
                IconButton(
                  onPressed: controller.closeCards,
                  icon: const Icon(Icons.close, size: 16, color: kInkDim),
                ),
              ],
            ),
            GestureDetector(
              onTap: controller.toggleProvinceShading,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                decoration: BoxDecoration(
                  color: kPanelHigh,
                  borderRadius: BorderRadius.circular(7),
                  border: Border.all(color: const Color(0xFF3E3527)),
                ),
                child: Text(
                  controller.arabic
                      ? (controller.provinceShading
                          ? 'ألوان المحافظات: مفصّلة'
                          : 'ألوان المحافظات: لون البلد')
                      : (controller.provinceShading
                          ? 'Province colours: shaded'
                          : 'Province colours: one per country'),
                  style: ink(13),
                ),
              ),
            ),
            for (final Section section in kSections) ...<Widget>[
              const SizedBox(height: 6),
              Text(section.title, style: ink(12, color: kInkDim)),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  for (final List<String> verb in section.verbs)
                    GestureDetector(
                      onTap: () => onPick(verb[0]),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          color: kPanelHigh,
                          borderRadius: BorderRadius.circular(7),
                          border: Border.all(color: const Color(0xFF3E3527)),
                        ),
                        child: Text(
                          controller.arabic ? verb[1] : verb[2],
                          style: ink(13),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Renders a bridge payload: scalars as rows, lists of maps as tables.
class PanelSheet extends StatelessWidget {
  const PanelSheet({
    super.key,
    required this.controller,
    required this.text,
    required this.title,
    required this.payload,
  });
  final GameController controller;
  final L text;
  final String title;
  final Json? payload;

  /// The names the payload uses, said the way the card says them.
  static const Map<String, String> _labels = <String, String>{
    'government': 'الحكم',
    'governmentArabic': 'الحكم بالعربي',
    'electionCost': 'تكلفة الانتخاب',
    'canCallElection': 'ينفع تدعي انتخابات',
    'stability': 'الاستقرار',
    'exhaustion': 'الإجهاد',
    'reputation': 'السمعة',
    'holdsElections': 'فيه انتخابات',
    'rulingParty': 'الحزب الحاكم',
    'rulingPartyArabic': 'الحزب الحاكم بالعربي',
    'nextElection': 'الانتخابات الجاية',
    'parties': 'الأحزاب',
    'recent': 'آخر الأخبار',
    'rate': 'الفايدة',
    'neutral': 'الفايدة المحايدة',
    'inflation': 'التضخم',
    'target': 'المستهدف',
    'high': 'الحد الخطر',
    'history': 'التاريخ',
    'treasury': 'الخزانة',
    'supply': 'التموين',
    'need': 'المطلوب',
    'percent': 'النسبة',
    'dams': 'السدود',
    'stressed': 'ولايات مضغوطة',
    'rows': 'الجدول',
    'points': 'نقاط البحث',
    'current': 'البحث الحالي',
    'progress': 'التقدم',
    'techs': 'التقنيات',
    'stories': 'الأخبار',
    'count': 'العدد',
    'cost': 'التكلفة',
    'amount': 'المقدار',
    'threshold': 'الحد',
    'literacy': 'التعليم',
    'health': 'الصحة',
    'worst': 'الولايات الأسوأ',
    'provinces': 'الولايات',
    'roads': 'الطرق',
    'railways': 'السكك',
    'ports': 'المواني',
    'forts': 'الحصون',
    'weakest': 'أضعف التموين',
    'civilian': 'مصانع مدنية',
    'military': 'مصانع عسكرية',
    'goods': 'السلع',
    'demand': 'الطلب',
    'weapons': 'الأسلحة',
    'steel': 'نسبة الصلب',
    'ministers': 'الوزراء',
    'generals': 'القادة',
    'atRisk': 'معرضين للخطر',
    'wars': 'الحروب',
    'mine': 'عندنا',
    'name': 'الاسم',
    'nameArabic': 'بالعربي',
    'nameAr': 'بالعربي',
    'share': 'الحصة',
    'ruling': 'حاكم',
    'kind': 'النوع',
    'heat': 'السخونة',
    'why': 'السبب',
    'state': 'الحالة',
    'stateEnglish': 'الحالة بالإنجليزي',
    'mood': 'المزاج',
    'influence': 'النفوذ',
    'danger': 'خطر',
    'tag': 'الكود',
    'who': 'الطرف',
    'principal': 'الأصل',
    'outstanding': 'المتبقي',
    'payment': 'القسط',
    'missed': 'أقساط فايتة',
    'defaulted': 'متعثر',
    'conditions': 'شروط اتكسرت',
    'member': 'عضو',
    'suspended': 'موقوف',
    'sanctioned': 'عليه عقوبات',
    'tradeBonus': 'مكسب التجارة',
    'founded': 'اتأسس',
    'label': 'الاسم',
    'enabled': 'متاح',
    'effect': 'الأثر',
    'hint': 'ملاحظة',
    'verb': 'الأمر',
    'province': 'الولاية',
    'unrest': 'القلق',
    'population': 'السكان',
    'output': 'الإنتاج',
    'ratio': 'النسبة',
    'top': 'أكبر منتج',
    'topAr': 'أكبر منتج بالعربي',
    'weaponsPercent': 'نسبة السلاح',
    'goodsPercent': 'نسبة السلع',
    'surplus': 'الفايض',
    'damBonus': 'مكسب السد',
    'damCost': 'تكلفة الجار',
    'supplyPercent': 'نسبة التموين',
    'foodNeed': 'الأكل المطلوب',
    'waterNeed': 'المياه المطلوبة',
    'water': 'المياه',
    'wealth': 'الثروة',
    'skills': 'المهارة',
    'competence': 'الكفاءة',
    'loyalty': 'الولاء',
    'risk': 'خطر',
    'strength': 'القوة',
    'skill': 'المهارة',
    'id': 'الرقم',
    'currentName': 'اسم البحث الحالي',
    'currentCost': 'تكلفة البحث الحالي',
    'done': 'خلص',
    'running': 'شغال',
    'available': 'متاح',
    'needs': 'محتاج',
    'short': 'الاختصار',
    'category': 'الفرع',
    'note': 'ملاحظة',
  };

  static const Set<String> _skip = <String>{
    'ok',
    'kind',
    'state',
    'message',
    'owners',
    'controllers',
    'armies',
    'bases',
    'relations',
    'selection',
    'cheats',
    'player',
    'targets',
    'rows2',
    'portList',
  };

  @override
  Widget build(BuildContext context) {
    final Json data = payload ?? <String, dynamic>{'ok': false};
    if (data['ok'] != true) {
      return _frame(<Widget>[
        Text(title, style: ink(17, weight: FontWeight.w700)),
        const SizedBox(height: 10),
        Text('${data['message'] ?? ''}', style: ink(13, color: kDanger)),
      ]);
    }
    final List<Widget> children = <Widget>[
      Text(title, style: ink(17, weight: FontWeight.w700)),
      const SizedBox(height: 8),
    ];
    for (final MapEntry<String, dynamic> entry in data.entries) {
      if (_skip.contains(entry.key)) continue;
      if (_hasArabicTwin(data, entry.key)) continue;
      final Object? value = entry.value;
      if (value == null) continue;
      if (value is bool) {
        children.add(_row(_label(entry.key), value ? 'نعم' : 'لا'));
      } else if (value is num || value is String) {
        children.add(_row(_label(entry.key), _value(_twin(data, entry.key))));
      } else if (value is List) {
        final List<Json> rows = value.whereType<Json>().toList();
        if (rows.isEmpty) {
          children.add(_row(_label(entry.key), '—'));
          continue;
        }
        children.add(const SizedBox(height: 8));
        children.add(Text(_label(entry.key), style: ink(12, color: kInkDim)));
        final List<String> columns = rows.first.keys
            .where(
              (String k) =>
                  (rows.first[k] is num || rows.first[k] is String || rows.first[k] is bool) &&
                  !_hasArabicTwin(rows.first, k) &&
                  !_abbreviationColumns.contains(k),
            )
            .take(5)
            .toList();
        children.add(const SizedBox(height: 4));
        children.add(
          Row(
            children: <Widget>[
              for (final String column in columns)
                Expanded(
                  child: Text(_label(column), style: ink(10, color: kAccent)),
                ),
            ],
          ),
        );
        for (final Json row in rows.take(10)) {
          children.add(
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  for (final String column in columns)
                    Expanded(
                      child: Text(
                        _value(_twin(row, column)),
                        overflow: TextOverflow.ellipsis,
                        style: ink(12),
                      ),
                    ),
                ],
              ),
            ),
          );
        }
      }
    }
    return _frame(children);
  }

  String _label(String key) {
    final String? known = _labels[key];
    if (known != null) return known;
    if (key.endsWith('Arabic')) {
      final String? base = _labels[key.substring(0, key.length - 'Arabic'.length)];
      if (base != null) return base;
    }
    return key;
  }

  /// Where the payload carries an Arabic twin of a field, that is the field the
  /// screen shows: `nameArabic` instead of `name`, `effectArabic` instead of
  /// `effect`. A field with no twin is shown as it came.
  /// Columns that only abbreviate a name already in the row, in English and with
  /// no Arabic twin in the payload. They are left out rather than shown in English.
  static const Set<String> _abbreviationColumns = <String>{'short'};

  static bool _hasArabicTwin(Map<String, dynamic> map, String key) =>
      !key.endsWith('Arabic') && map.containsKey('${key}Arabic');

  static Object? _twin(Map<String, dynamic> map, String key) =>
      map.containsKey('${key}Arabic') ? map['${key}Arabic'] : map[key];

  /// A cell as it should read: a flag as نعم/لا, a null as a dash, a number as
  /// its own digits. Never the word "true" on an Arabic screen.
  String _value(Object? value) {
    if (value == null) return '—';
    if (value is String && value.trim().isEmpty) return '—';
    if (value is bool) return value ? 'نعم' : 'لا';
    if (value is double)
      return value == value.roundToDouble() ? '${value.round()}' : '$value';
    return '$value';
  }

  Widget _row(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        SizedBox(
          width: 130,
          child: Text(label, style: ink(11, color: kInkDim)),
        ),
        Expanded(
          child: Text(value, style: ink(13, weight: FontWeight.w600)),
        ),
      ],
    ),
  );

  Widget _frame(List<Widget> children) => SheetFrame(
    width: 560,
    child: Container(
      decoration: BoxDecoration(
        color: kPanel,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFF3A3226)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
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
                children: children,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
