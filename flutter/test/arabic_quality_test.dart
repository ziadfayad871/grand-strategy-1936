import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Two rules the whole interface keeps, checked over every string in the app:
/// digits are Latin (the client asked for 1936, never ١٩٣٦), and the words that
/// take a hamza are written with one.
void main() {
  final List<File> sources = Directory('lib')
      .listSync(recursive: true)
      .whereType<File>()
      .where((File f) => f.path.endsWith('.dart'))
      .toList();

  test('no Arabic-Indic digits anywhere in the app', () {
    final RegExp arabicDigits = RegExp('[\u0660-\u0669\u06F0-\u06F9]');
    final List<String> offenders = <String>[];
    for (final File file in sources) {
      final List<String> lines = file.readAsLinesSync();
      for (int i = 0; i < lines.length; i++) {
        if (arabicDigits.hasMatch(lines[i])) {
          offenders.add('${file.path}:${i + 1}: ${lines[i].trim()}');
        }
      }
    }
    expect(offenders, isEmpty, reason: offenders.join('\n'));
  });

  test('the words that take a hamza are written with one', () {
    const Map<String, String> wrong = <String, String>{
      'الى': 'إلى',
      'او': 'أو',
      'الا': 'إلا',
      'اذا': 'إذا',
      'اكثر': 'أكثر',
      'اهم': 'أهم',
      'اول': 'أول',
      'اخر': 'آخر',
      'الان': 'الآن',
      'اساس': 'أساس',
      'اثناء': 'أثناء',
      'امام': 'أمام',
      'اكبر': 'أكبر',
      'اصغر': 'أصغر',
      'اعلن': 'أعلن',
      'اعلنت': 'أعلنت',
      'ابحر': 'أبحر',
      'انزل': 'أنزل',
      'ارسل': 'أرسل',
      'اكيد': 'أكيد',
      'اسبوع': 'أسبوع',
      'احد': 'أحد',
      'امريكا': 'أمريكا',
      'افريقيا': 'أفريقيا',
      'اوروبا': 'أوروبا',
      'اسيا': 'آسيا',
      'افغانستان': 'أفغانستان',
    };
    final RegExp arabicWord = RegExp('[\u0600-\u06FF]+');
    final List<String> offenders = <String>[];
    for (final File file in sources) {
      if (file.path.contains('arabic_text.dart')) continue; // digit helpers
      final List<String> lines = file.readAsLinesSync();
      for (int i = 0; i < lines.length; i++) {
        for (final RegExpMatch m in arabicWord.allMatches(lines[i])) {
          final String word = m.group(0)!;
          final String? fix = wrong[word];
          if (fix == null) continue;
          offenders.add('${file.path}:${i + 1}: $word -> $fix');
        }
      }
    }
    expect(offenders, isEmpty, reason: offenders.join('\n'));
  });
}
