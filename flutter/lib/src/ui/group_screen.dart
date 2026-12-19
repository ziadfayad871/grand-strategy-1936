// The three nation screens, each with its own layout instead of the generic
// sheet: economy, politics and the campaign record. Every figure is the bridge's;
// the words are the screen's.
import 'package:flutter/material.dart';

import '../bridge/game_bridge.dart' show Json;
import 'game_controller.dart';
import 'screens.dart';
import 'sheet_frame.dart';
import 'strings.dart';

class GroupScreen extends StatelessWidget {
  const GroupScreen({super.key, required this.controller, required this.text});
  final GameController controller;
  final L text;

  @override
  Widget build(BuildContext context) {
    final List<Widget> sections = switch (controller.groupName) {
      'economy' => <Widget>[
        _bank(controller.group['bank']),
        _resources(controller.group['resources']),
        _water(controller.group['water']),
        _customs(controller.group['customs']),
        _industry(controller.group['industry']),
        _infrastructure(controller.group['infrastructure']),
        _society(controller.group['society']),
      ],
      'politics' => <Widget>[
        _politics(controller.group['politics']),
        _press(controller.group['press']),
        _factions(controller.group['factions']),
        _unrest(controller.group['unrest']),
        _characters(controller.group['characters']),
      ],
      _ => <Widget>[
        _log(controller.group['log']),
        _timeline(controller.group['timeline']),
        _score(controller.group['score']),
        _book(controller.group['book']),
      ],
    };
    final String title = switch (controller.groupName) {
      'economy' => text.pick('الاقتصاد', 'Economy'),
      'politics' => text.pick('السياسة', 'Politics'),
      _ => text.pick('سجل الحملة', 'Campaign record'),
    };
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
                Text(title, style: ink(16, weight: FontWeight.w700)),
                const Spacer(),
                IconButton(
                  onPressed: controller.closeGroup,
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
                    for (final Widget section in sections) ...<Widget>[
                      section,
                      const SizedBox(height: 14),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ------------------------------------------------------------------ economy

  Widget _bank(Json? p) {
    if (p == null) return const SizedBox.shrink();
    return _Section(
      title: text.pick('البنك', 'Bank'),
      rows: <List<String>>[
        <String>[
          text.pick('الفايدة', 'Rate'),
          '${p['rate']} / ${p['neutral']}',
        ],
        <String>[
          text.pick('التضخم', 'Inflation'),
          '${p['inflation']} (${text.pick('مستهدف', 'target')} ${p['target']})',
        ],
        <String>[
          text.pick('أثر الدخل', 'Income multiplier'),
          '${p['incomeMultiplier']}',
        ],
        <String>[text.pick('الخزانة', 'Treasury'), '${p['treasury']}'],
      ],
    );
  }

  Widget _resources(Json? p) {
    if (p == null) return const SizedBox.shrink();
    final List<Json> rows = ((p['rows'] as List<dynamic>?) ?? <dynamic>[])
        .cast<Json>();
    return _Section(
      title: text.pick('الموارد', 'Resources'),
      rows: <List<String>>[
        for (final Json row in rows)
          <String>['${row['nameAr']}', '${row['output']} / ${row['need']}'],
        <String>[text.pick('السلاح', 'Weapons'), '${p['weapons']}%'],
        <String>[text.pick('السلع', 'Goods'), '${p['goods']}%'],
        <String>[text.pick('الفايض', 'Surplus'), '${p['surplus']}'],
      ],
    );
  }

  Widget _water(Json? p) {
    if (p == null) return const SizedBox.shrink();
    return _Section(
      title: text.pick('المياه', 'Water'),
      rows: <List<String>>[
        <String>[text.pick('المتاح', 'Supply'), '${p['supply']}'],
        <String>[text.pick('المطلوب', 'Need'), '${p['need']}'],
        <String>[text.pick('النسبة', 'Cover'), '${p['percent']}%'],
        <String>[
          text.pick('السدود', 'Dams'),
          '${(p['dams'] as List<dynamic>?)?.length ?? 0}',
        ],
      ],
    );
  }

  Widget _customs(Json? p) {
    if (p == null) return const SizedBox.shrink();
    return _Section(
      title: text.pick('الجمارك', 'Customs'),
      rows: <List<String>>[
        <String>[text.pick('الجمارك', 'Tariff'), '${p['tariff']}%'],
        <String>[text.pick('الإيراد', 'Revenue'), '${p['revenue']}'],
        <String>[text.pick('المواني', 'Ports'), '${p['ports']}'],
        <String>[
          text.pick('تهريب', 'Smuggling'),
          p['smuggling'] == true ? 'نعم' : 'لا',
        ],
      ],
    );
  }

  Widget _industry(Json? p) {
    if (p == null) return const SizedBox.shrink();
    return _Section(
      title: text.pick('الصناعة', 'Industry'),
      rows: <List<String>>[
        <String>[text.pick('مدنية', 'Civilian'), '${p['civilian']}'],
        <String>[text.pick('عسكرية', 'Military'), '${p['military']}'],
        <String>[text.pick('السلع', 'Goods'), '${p['goods']} / ${p['demand']}'],
        <String>[
          text.pick('الأسلحة', 'Weapons'),
          '${p['weapons']} / ${p['needed']}',
        ],
        <String>[text.pick('الصلب', 'Steel'), '${p['steel']}%'],
      ],
    );
  }

  Widget _infrastructure(Json? p) {
    if (p == null) return const SizedBox.shrink();
    return _Section(
      title: text.pick('البنية', 'Infrastructure'),
      rows: <List<String>>[
        <String>[text.pick('الولايات', 'Provinces'), '${p['provinces']}'],
        <String>[text.pick('الطرق', 'Roads'), '${p['roads']}'],
        <String>[text.pick('السكك', 'Railways'), '${p['railways']}'],
        <String>[text.pick('المواني', 'Ports'), '${p['ports']}'],
        <String>[text.pick('الحصون', 'Forts'), '${p['forts']}'],
        <String>[text.pick('التموين', 'Supply'), '${p['supply']}'],
      ],
    );
  }

  Widget _society(Json? p) {
    if (p == null) return const SizedBox.shrink();
    return _Section(
      title: text.pick('المجتمع', 'Society'),
      rows: <List<String>>[
        <String>[text.pick('التعليم', 'Literacy'), '${p['literacy']}'],
        <String>[text.pick('الصحة', 'Health'), '${p['health']}'],
        <String>[
          text.pick('إنفاق التعليم', 'Education spend'),
          '${p['educationSpend']}',
        ],
        <String>[
          text.pick('إنفاق الصحة', 'Health spend'),
          '${p['healthSpend']}',
        ],
        <String>[text.pick('البحث', 'Research'), '${p['research']}'],
      ],
    );
  }

  // ------------------------------------------------------------------ politics

  Widget _politics(Json? p) {
    if (p == null) return const SizedBox.shrink();
    final List<Json> parties = ((p['parties'] as List<dynamic>?) ?? <dynamic>[])
        .cast<Json>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        _Section(
          title: text.pick('الحكم', 'Government'),
          rows: <List<String>>[
            <String>[
              text.pick('النظام', 'Form'),
              _v(p['governmentArabic'] ?? p['government']),
            ],
            <String>[
              text.pick('الحزب الحاكم', 'Ruling party'),
              _v(p['rulingPartyArabic'] ?? p['rulingParty']),
            ],
            <String>[text.pick('الاستقرار', 'Stability'), _v(p['stability'])],
            <String>[text.pick('الإجهاد', 'Exhaustion'), _v(p['exhaustion'])],
            <String>[text.pick('السمعة', 'Reputation'), _v(p['reputation'])],
            <String>[
              text.pick('الانتخابات الجاية', 'Next election'),
              _v(p['nextElection']),
            ],
          ],
        ),
        if (parties.isNotEmpty) ...<Widget>[
          const SizedBox(height: 10),
          _Section(
            title: text.pick('الأحزاب', 'Parties'),
            rows: <List<String>>[
              for (final Json party in parties)
                <String>[
                  party['ruling'] == true
                      ? '${party['nameArabic']} ★'
                      : '${party['nameArabic']}',
                  '${party['share']}%',
                ],
            ],
          ),
        ],
      ],
    );
  }

  Widget _press(Json? p) {
    if (p == null) return const SizedBox.shrink();
    final List<Json> stories = ((p['stories'] as List<dynamic>?) ?? <dynamic>[])
        .cast<Json>();
    return _Section(
      title: text.pick('الصحافة', 'Press'),
      rows: <List<String>>[
        for (final Json story in stories)
          <String>['${story['name']}', '${story['why']}'],
        if (stories.isEmpty)
          <String>[text.pick('مفيش أخبار', 'No stories'), '—'],
      ],
      wideValue: true,
    );
  }

  Widget _factions(Json? p) {
    if (p == null) return const SizedBox.shrink();
    final List<Json> rows = ((p['rows'] as List<dynamic>?) ?? <dynamic>[])
        .cast<Json>();
    return _Section(
      title: text.pick('الطوائف', 'Factions'),
      rows: <List<String>>[
        for (final Json row in rows)
          <String>[
            '${row['name']}',
            '${row['state']} · ${text.pick('مود', 'mood')} ${row['mood']} · '
                '${text.pick('نفوذ', 'influence')} ${row['influence']}',
          ],
      ],
    );
  }

  Widget _unrest(Json? p) {
    if (p == null) return const SizedBox.shrink();
    final List<Json> rows = ((p['rows'] as List<dynamic>?) ?? <dynamic>[])
        .cast<Json>();
    return _Section(
      title: text.pick('الاضطراب', 'Unrest'),
      rows: <List<String>>[
        for (final Json row in rows)
          <String>['${row['nameAr'] ?? row['name']}', '${row['unrest']}'],
        if (rows.isEmpty) <String>[text.pick('مفيش اضطراب', 'No unrest'), '—'],
      ],
    );
  }

  Widget _characters(Json? p) {
    if (p == null) return const SizedBox.shrink();
    final List<Json> ministers =
        ((p['ministers'] as List<dynamic>?) ?? <dynamic>[]).cast<Json>();
    final List<Json> generals =
        ((p['generals'] as List<dynamic>?) ?? <dynamic>[]).cast<Json>();
    return _Section(
      title: text.pick('الشخصيات', 'Characters'),
      rows: <List<String>>[
        for (final Json row in ministers)
          <String>[
            '${row['nameAr']}',
            '${text.pick('كفاءة', 'competence')} ${row['competence']} · ${text.pick('ولاء', 'loyalty')} ${row['loyalty']}',
          ],
        for (final Json row in generals.take(4))
          <String>[
            '${row['name']}',
            '${text.pick('مهارة', 'skill')} ${row['skill']} · ${text.pick('ولاء', 'loyalty')} ${row['loyalty']}',
          ],
      ],
    );
  }

  // ------------------------------------------------------------------ record

  Widget _log(Json? p) {
    if (p == null) return const SizedBox.shrink();
    final List<Json> items = ((p['items'] as List<dynamic>?) ?? <dynamic>[])
        .cast<Json>();
    return _Section(
      title: text.pick('السجل', 'Log'),
      rows: <List<String>>[
        for (final Json item in items.take(8))
          <String>['${item['when']}', '${item['text']}'],
        if (items.isEmpty)
          <String>[text.pick('لسه مفيش حاجة', 'Nothing yet'), '—'],
      ],
      wideValue: true,
    );
  }

  Widget _timeline(Json? p) {
    if (p == null) return const SizedBox.shrink();
    final List<Json> rows = ((p['rows'] as List<dynamic>?) ?? <dynamic>[])
        .cast<Json>();
    return _Section(
      title: text.pick('الأحداث الكبيرة', 'Milestones'),
      rows: <List<String>>[
        for (final Json row in rows)
          <String>['${row['date']}', '${row['title']} · ${row['nations']}'],
        if (rows.isEmpty) <String>[text.pick('لسه مفيش', 'None yet'), '—'],
      ],
      wideValue: true,
    );
  }

  /// The engine labels these rows in English; the score screen is Arabic-first,
  /// so the seven known labels are said in Arabic and anything new passes through.
  static const Map<String, String> _scoreLabels = <String, String>{
    'Provinces': 'الولايات',
    'Treasury': 'الخزانة',
    'Manpower': 'الجيش',
    'Reputation': 'السمعة',
    'Wars declared': 'حروب معلنة',
    'Provinces taken': 'ولايات محتلة',
    'Treaties broken': 'معاهدات منقوضة',
  };

  Widget _score(Json? p) {
    if (p == null) return const SizedBox.shrink();
    final List<Json> rows = ((p['rows'] as List<dynamic>?) ?? <dynamic>[])
        .cast<Json>();
    return _Section(
      title: text.pick('النقاط', 'Score'),
      rows: <List<String>>[
        for (final Json row in rows)
          <String>[
            text.arabic
                ? (_scoreLabels['${row['label']}'] ?? '${row['label']}')
                : '${row['label']}',
            '${row['value']}',
          ],
      ],
    );
  }

  Widget _book(Json? p) {
    if (p == null) return const SizedBox.shrink();
    final String raw = '${p['text'] ?? ''}'.trim();
    return _Section(
      title: text.pick('كتاب الحملة', 'Campaign book'),
      rows: <List<String>>[
        <String>['', text.arabic ? _bookArabic(raw) : raw],
      ],
      wideValue: true,
      full: true,
    );
  }
}

/// The campaign book's four scaffold lines are English in the engine, its prose
/// and its dates are Arabic. The scaffolding is a fixed shape, so it is said in
/// Arabic here and every other line passes through untouched.
String _bookArabic(String raw) {
  final List<String> out = <String>[];
  for (final String line in raw.split('\n')) {
    final String trimmed = line.trim();
    if (trimmed.isEmpty) {
      out.add('');
      continue;
    }
    final RegExpMatch? head = RegExp(r'^Campaign book: (.*)$')
        .firstMatch(trimmed);
    if (head != null) {
      out.add('كتاب الحملة: ${head.group(1)}');
      continue;
    }
    final RegExpMatch? span = RegExp(r'^From (.*) to (.*)$')
        .firstMatch(trimmed);
    if (span != null) {
      out.add('من ${span.group(1)} إلى ${span.group(2)}');
      continue;
    }
    final RegExpMatch? tally = RegExp(
      r'^Wars (\d+) · Provinces taken (\d+) · Battles (\d+) · Treaties broken (\d+)$',
    ).firstMatch(trimmed);
    if (tally != null) {
      out.add(
        'حروب ${tally.group(1)} · ولايات محتلة ${tally.group(2)} · '
        'معارك ${tally.group(3)} · معاهدات منقوضة ${tally.group(4)}',
      );
      continue;
    }
    if (trimmed == 'Nothing worth recording happened in this period.') {
      out.add('مفيش حاجة تستاهل التسجيل في الفترة دي.');
      continue;
    }
    out.add(trimmed);
  }
  return out.join('\n');
}

/// A figure the engine left blank reads as a dash, never as an empty line.
String _v(Object? value) {
  final String raw = '${value ?? ''}'.trim();
  return raw.isEmpty ? '—' : raw;
}

class _Section extends StatelessWidget {
  const _Section({
    required this.title,
    required this.rows,
    this.wideValue = false,
    this.full = false,
  });
  final String title;
  final List<List<String>> rows;
  final bool wideValue;
  final bool full;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(title, style: ink(12, color: kAccent)),
        const SizedBox(height: 4),
        for (final List<String> row in rows)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                if (row[0].isNotEmpty)
                  SizedBox(
                    width: wideValue ? 90 : 150,
                    child: Text(row[0], style: ink(11, color: kInkDim)),
                  ),
                Expanded(
                  child: Text(
                    row[1],
                    style: ink(12, weight: FontWeight.w600),
                    maxLines: full ? null : (wideValue ? 4 : 1),
                    overflow: full ? TextOverflow.clip : TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
