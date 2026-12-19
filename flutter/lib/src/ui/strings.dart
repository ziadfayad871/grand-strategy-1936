// The words on the screens. Arabic first, English as the switch, and every
// sentence in one place so a missing translation is a compile error rather than
// a half-Arabic line.
import 'package:flutter/widgets.dart';

class L {
  L(this.arabic);
  final bool arabic;

  bool get rtl => arabic;

  TextDirection get direction => arabic ? TextDirection.rtl : TextDirection.ltr;

  String pick(String ar, String en) => arabic ? ar : en;

  String get appName => 'IMPERIUM';
  String get play => pick('ابدأ', 'Play');
  String get startCampaign => pick('ابدأ الحملة', 'Start campaign');
  String get chooseCountry => pick('اختار بلدك', 'Choose your country');
  String get search => pick('دوّر', 'Search');
  String get era2026 => pick('العالم الحديث', 'Modern world');
  String get era1936 => pick('١٩٣٦', '1936');
  String get difficulty => pick('الصعوبة', 'Difficulty');
  String get easy => pick('سهل', 'Easy');
  String get normal => pick('عادي', 'Normal');
  String get hard => pick('صعب', 'Hard');
  String get cheats => pick('أوامر الغش', 'Cheats');
  String get treasury => pick('الخزانة', 'Treasury');
  String get manpower => pick('الجيش', 'Manpower');
  String get provinces => pick('الولايات', 'Provinces');
  String get stability => pick('الاستقرار', 'Stability');
  String get exhaustion => pick('الإجهاد الحربي', 'Exhaustion');
  String get pause => pick('إيقاف', 'Pause');
  String get resume => pick('تشغيل', 'Resume');
  String get speed => pick('السرعة', 'Speed');
  String get nextMonth => pick('شهر', 'Month');
  String get nextDay => pick('يوم', 'Day');
  String get menu => pick('القائمة', 'Menu');
  String get save => pick('حفظ', 'Save');
  String get load => pick('تحميل', 'Load');
  String get close => pick('اقفل', 'Close');
  String get language => pick('English', 'العربية');
  String get recruit => pick('جنّد جيش', 'Recruit');
  String get build => pick('ابنِ', 'Build');
  String get move => pick('تحرّك', 'Move');
  String get war => pick('الحرب', 'War');
  String get country => pick('البلد', 'Country');
  String get owner => pick('التابعة لـ', 'Owner');
  String get controller => pick('السيطرة', 'Control');
  String get population => pick('السكان', 'Population');
  String get supply => pick('التموين', 'Supply');
  String get unrest => pick('القلق', 'Unrest');
  String get building => pick('البناء', 'Building');
  String get religion => pick('الديانة', 'Religion');
  String get armies => pick('الجيوش', 'Armies');
  String get noArmies => pick('مفيش جيش هنا', 'No army here');
  String get strength => pick('القوة', 'Strength');
  String get morale => pick('المعنويات', 'Morale');
  String get fuel => pick('الوقود', 'Fuel');
  String get stance => pick('الوضع', 'Stance');
  String get actions => pick('الأوامر', 'Orders');
  String get relation => pick('العلاقة', 'Relation');
  String get theirPower => pick('قوتهم', 'Their power');
  String get lastStance => pick('آخر حاجة حصلت', 'Last between you');
  String get terms => pick('شروط', 'Terms');
  String get noWars => pick('مفيش حروب شغالة', 'No running wars');
  String get score => pick('النقاط', 'Score');
  String get months => pick('الشهور', 'Months');
  String get held => pick('محتلين', 'Held');
  String get claimable => pick('يمكن ضمها', 'Claimable');
  String get loading => pick('بيحمّل الخريطة', 'Loading the map');
  String get failed => pick('حصلت مشكلة', 'Something went wrong');
  String get selectProvinceFirst => pick('اختار ولاية الأول', 'Pick a province first');
  String get selectArmyFirst => pick('اختار جيش الأول', 'Pick an army first');
  String get general => pick('قائد', 'General');
  String get cost => pick('التكلفة', 'Cost');
  String get cancel => pick('إلغاء', 'Cancel');
  String get confirm => pick('تأكيد', 'Confirm');
  String get turn => pick('الوقت', 'Time');
}
