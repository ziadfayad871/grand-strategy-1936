// The army card, in Arabic. GameBridge.cs composes its five lines and its four
// buttons in English, with a couple of Arabic words mixed in; the C# and the
// payload keys stay untouched, and the card says them in Arabic here. A line or a
// reason this file does not know passes through exactly as the engine sent it.

/// The card's own words, keyed by the English the engine sends.
const Map<String, String> kArmyLabels = <String, String>{
  'Merge with the other army': 'ضُمّه للجيش التاني',
  'Disband army': 'سرّح الجيش',
  'Buy a tank': 'اشتري دبابة',
  'Buy a plane': 'اشتري طيارة',
};

const Map<String, String> kArmyHints = <String, String>{
  'No other army here': 'مفيش جيش تاني هنا',
  'It adds its strength to your army': 'بيضيف قوته لجيشك',
  'The men return to the population': 'الرجالة بترجع للسكان',
  'Not your army': 'مش جيشك',
  'Needs a military factory in one of your provinces': 'محتاج مصنع عسكري في ولاية من ولاياتك',
  'Maximum tanks in one army': 'أقصى عدد دبابات في الجيش الواحد',
  'Maximum planes in one army': 'أقصى عدد طيارات في الجيش الواحد',
  'One tank: +2% army strength, needs a military factory':
      'دبابة واحدة: +2% لقوة الجيش، ومحتاجة مصنع عسكري',
  'One plane: +5% army strength, needs a military factory':
      'طيارة واحدة: +5% لقوة الجيش، ومحتاجة مصنع عسكري',
};

/// "Army Egypt" -> "جيش مصر", using the nation's own Arabic name.
String armyTitleArabic(String title, String? nationArabic) {
  final RegExpMatch? match = RegExp(r'^Army (.*)$').firstMatch(title.trim());
  if (match == null) return title;
  final String name = (nationArabic ?? '').isNotEmpty ? nationArabic! : match.group(1)!;
  return 'جيش $name';
}

/// One of the panel's five lines, said in Arabic. [provinceArabic] and
/// [moveToArabic] are the map's own names for the ground, so the card never shows
/// an English place name inside an Arabic sentence.
String armyLineArabic(
  String raw, {
  String? provinceArabic,
  String? moveToArabic,
}) {
  final String line = raw.trim().replaceAll(RegExp(r'\s+'), ' ');

  RegExpMatch? match = RegExp(r'^Strength (\S+) k$').firstMatch(line);
  if (match != null) return 'القوة ${match.group(1)} ألف';

  match = RegExp(r'^Tanks (\S+) · Planes (\S+) · Strength multiplier ×(\S+)$').firstMatch(line);
  if (match != null) {
    return 'دبابات ${match.group(1)} · طائرات ${match.group(2)} · '
        'مضاعف القوة ×${match.group(3)}';
  }

  match = RegExp(r'^Morale (\S+) · Supply (\S+) · الوقود (\S+)$').firstMatch(line);
  if (match != null) {
    return 'المعنويات ${match.group(1)} · التموين ${match.group(2)} · الوقود ${match.group(3)}';
  }

  match = RegExp(r'^At (.+)$').firstMatch(line);
  if (match != null) {
    final String place = (provinceArabic ?? '').isNotEmpty ? provinceArabic! : match.group(1)!;
    return 'في $place';
  }

  match = RegExp(r'^Moving to (.+) · (\S+)$').firstMatch(line);
  if (match != null) {
    final String place = (moveToArabic ?? '').isNotEmpty ? moveToArabic! : match.group(1)!;
    return 'بيتحرك ناحية $place · ${match.group(2)}';
  }

  if (line == 'Standing still') return 'واقف مكانه';
  return raw;
}

/// A button's reason, said in Arabic.
String armyHintArabic(String hint) {
  final String text = hint.trim();
  final String? known = kArmyHints[text];
  if (known != null) return known;
  final RegExpMatch? short =
      RegExp(r'^Treasury is short: needs (\S+)$').firstMatch(text);
  if (short != null) return 'الخزنة مش مكفية: محتاج ${short.group(1)}';
  return hint;
}
