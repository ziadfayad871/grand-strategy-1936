// Port of src/GrandStrategy.Sim/Narrative/DecisionCards.cs.
import 'dart:math' as math;

import '../commands.dart';
import '../sim_model.dart';
import '../simulation.dart';

class CardOption {
  final String textArabic;
  final String textEnglish;
  final int treasury;
  final int stability;
  final int unrest;
  final int literacy;
  final int health;
  final String resultArabic;

  const CardOption({
    required this.textArabic,
    required this.textEnglish,
    required this.resultArabic,
    required this.treasury,
    required this.stability,
    required this.unrest,
    required this.literacy,
    required this.health,
  });
}

class Card {
  final int id;
  final String titleArabic;
  final String titleEnglish;
  final String bodyArabic;
  final String bodyEnglish;
  final List<CardOption> options;

  const Card({
    required this.id,
    required this.titleArabic,
    required this.titleEnglish,
    required this.bodyArabic,
    required this.bodyEnglish,
    required this.options,
  });
}

class DecisionCards {
  static const int monthsBetweenCards = 3;
  static const int expiryMonths = 6;

  static final List<Card> all = _build();

  static Card? byId(int id) {
    for (int i = 0; i < all.length; i++) {
      if (all[i].id == id) return all[i];
    }
    return null;
  }

  static void monthly(Simulation simulation) {
    final WorldState world = simulation.world;
    final NationState? player = world.nation(world.playerNation);
    if (player == null || player.isDefeated) return;
    if (world.pendingCard != 0) {
      if (world.tick - world.pendingCardSince > expiryMonths * simulation.config.economyTicks) {
        world.pendingCard = 0;
        world.pendingCardSince = 0;
      }
      return;
    }
    if (world.tick - world.lastCardTick < monthsBetweenCards * simulation.config.economyTicks) {
      return;
    }
    final int pick = simulation.rng.nextInt(0, all.length);
    world.pendingCard = all[pick].id;
    world.pendingCardSince = world.tick;
    world.lastCardTick = world.tick;
  }

  static CommandResult answer(Simulation simulation, SimCommand command, NationState actor) {
    final WorldState world = simulation.world;
    if (world.pendingCard == 0) {
      return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
    }
    final Card? card = byId(world.pendingCard);
    if (card == null) return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
    if (command.amount < 0 || command.amount >= card.options.length) {
      return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
    }
    final CardOption option = card.options[command.amount];
    if (option.treasury < 0 && actor.treasury + option.treasury < 0) {
      return CommandResult(CommandOutcome.rejectedInsufficientFunds, command);
    }

    actor.treasury = math.max(0, actor.treasury + option.treasury);
    actor.stability = math.max(0, math.min(100, actor.stability + option.stability));
    for (int p = 0; p < world.provinces.length; p++) {
      final ProvinceState province = world.provinces[p];
      if (province.controller != actor.id) continue;
      province.unrest = math.max(0, math.min(100, province.unrest + option.unrest));
      province.literacy = math.max(0, math.min(100, province.literacy + option.literacy));
      province.health = math.max(0, math.min(100, province.health + option.health));
    }
    world.pendingCard = 0;
    world.pendingCardSince = 0;
    return CommandResult(CommandOutcome.accepted, command);
  }

  static Map<String, int> previewOptionEffects(CardOption option, NationState actor, List<ProvinceState> provinces) {
    final Map<String, int> effects = {};
    effects['treasury'] = option.treasury;
    effects['stability'] = option.stability;
    int totalUnrest = 0;
    int totalLiteracy = 0;
    int totalHealth = 0;
    int count = 0;
    for (final ProvinceState province in provinces) {
      if (province.controller != actor.id) continue;
      totalUnrest += option.unrest;
      totalLiteracy += option.literacy;
      totalHealth += option.health;
      count++;
    }
    if (count > 0) {
      effects['provinceUnrest'] = totalUnrest ~/ count;
      effects['provinceLiteracy'] = totalLiteracy ~/ count;
      effects['provinceHealth'] = totalHealth ~/ count;
    } else {
      effects['provinceUnrest'] = option.unrest;
      effects['provinceLiteracy'] = option.literacy;
      effects['provinceHealth'] = option.health;
    }
    return effects;
  }


  static CardOption _opt(String ar, String en, String result, int treasury, int stability,
      int unrest, int literacy, int health) {
    return CardOption(
      textArabic: ar,
      textEnglish: en,
      resultArabic: result,
      treasury: treasury,
      stability: stability,
      unrest: unrest,
      literacy: literacy,
      health: health);
  }

  static Card _make(int id, String titleAr, String titleEn, String bodyAr, String bodyEn,
      List<CardOption> options) {
    return Card(
      id: id,
      titleArabic: titleAr,
      titleEnglish: titleEn,
      bodyArabic: bodyAr,
      bodyEnglish: bodyEn,
      options: options);
  }

  static List<Card> _build() {
    return [
      _make(
        1,
        'إضراب عمال المحالج',
        'The textile strike',
        'عمال المحالج وقفوا الشغل وعايزين زيادة. صاحب المصنع بيقول إنه هيسيب البلد لو الأجور زادت.',
        'The mills have stopped and the workers want more pay. The owners say they will take their money elsewhere.',
        [
          _opt('وافق على الزيادة', 'Meet the wage', 'الأجور زادت والغضب نزل', -60, 0, -12, 0, 0),
          _opt('ابعث البوليس', 'Send the police', 'الشغل رجع بالقوة والغضب زاد', 0, -4, 10, 0, 0),
          _opt('اسكت ومتعملش حاجة', 'Say nothing', 'الإضراب كبر لوحده', 0, -2, 6, 0, 0),
        ],
      ),
      _make(
        2,
        'وباء في الدلتا',
        'Fever in the delta',
        'مستشفيات المحافظات بتقول إن حالات الحمى زادت والسيرم خلص.',
        'Provincial hospitals report more fever cases and no serum left.',
        [
          _opt('اشتري سيرم من بره', 'Buy serum abroad', 'السيرم وصل والصحة اتحسنت', -80, 0, 0, 0, 4),
          _opt('اقفل المحافظات', 'Close the provinces', 'الوباء وقف والتجارة اتعطلت', -20, -3, 3, 0, 2),
          _opt('استنى', 'Wait it out', 'الوباء خد وقته', 0, -2, 4, 0, -2),
        ],
      ),
      _make(
        3,
        'مدارس القرى',
        'Village schools',
        'وفد من المعلمين طلب فلوس لبناء مدارس في القرى.',
        'A delegation of teachers asks for money for village schools.',
        [
          _opt('اموّلهم', 'Fund them', 'مدارس جديدة فتحت', -70, 2, -4, 3, 0),
          _opt('نص المبلغ', 'Half of it', 'مدارس أقل وكلام أقل', -35, 0, -1, 1, 0),
          _opt('ارفض', 'Refuse', 'الوفد مشي زعلان', 0, -2, 3, 0, 0),
        ],
      ),
      _make(
        4,
        'طلب قرض من بنك أجنبي',
        'A foreign loan',
        'بنك في لندن عرض قرض بشروط: فلوس النهارده وسيطرة أكتر بعدين.',
        'A bank in London offers money today and a say in your budget later.',
        [
          _opt('خد القرض', 'Take the loan', 'الخزنة اتまった والقرار بقى مش بإيدك لوحدك', 200, -3, 0, 0, 0),
          _opt('ارفض', 'Refuse', 'رفضت القرض وفضلت حر', 0, 2, 0, 0, 0),
        ],
      ),
      _make(
        5,
        'أرض المزارعين',
        "The farmers' land",
        'مزارعين بيشتكوا إن الضرايب على الأرض عالية وإنهم هيسيبوا الأرض.',
        'Farmers say the land tax is too high and they will leave the land.',
        [
          _opt('خفّض الضريبة', 'Cut the tax', 'الأرض اتزرعت تاني', -50, 1, -8, 0, 0),
          _opt('شيل الأرض منهم', 'Take the land', 'الأرض بقت في إيد الدولة والفلاحين زعلانين', 40, -2, 12, 0, 0),
        ],
      ),
      _make(
        6,
        'قناة السويس',
        'The canal',
        'شركة القناة عايزة توسّع المجرى وبتطلب مشاركة للحكومة.',
        'The canal company wants to widen the channel and asks the government to share the cost.',
        [
          _opt('شارك', 'Share the cost', 'المجرى وسع والمراكب زادت', -90, 3, 0, 0, 0),
          _opt('خلهم يعملوها لوحدهم', 'Let them pay', 'القناة اتوسعت من غير فلوسك', 0, 0, 0, 0, 0),
        ],
      ),
      // NEW CARD: Military aid request
      _make(
        7,
        'طلب مساعدة عسكرية',
        'Military aid request',
        'جيش أجنبي عرض إرسال قوات لمساعدتنا في الحرب.',
        'A foreign army offered to send troops to help us in the war.',
        [
          _opt('افقنا', 'Accept help', 'القوات الأجنبية أتت وتعززت جيشنا', -150, 2, -5, 0, 0),
          _opt('اعتذرنا', 'Decline', 'فضلنا ن Kampf لوحدنا واستقر الوضع', 0, -2, 3, 0, 0),
        ],
      ),
      // NEW CARD: Trade disruption
      _make(
        8,
        'حظر تجاري',
        'Trade blockade',
        'دولة صديقة فرضت حظراً على تجارتنا.',
        'A friendly nation imposed a trade blockade on our exports.',
        [
          _opt('تفاوض', 'Negotiate', 'أُزيل الحظر و resumed التجارة', 30, 1, -2, 0, 0),
          _opt('مقاومة', 'Resist', 'الحظر استمر و انخفضت الإيرادات', 0, -2, -5, 0, 0),
        ],
      ),
      // NEW CARD: War financing
      _make(
        9,
        'تمويل الحرب',
        'War financing',
        'الخوزانة نافقة والحرب تلوح في الأفق.',
        'The treasury is empty and war looms on the horizon.',
        [
          _opt('قرض من البنك', 'Bank loan', 'موالٍ للحرب لكنه سيطر على الميزانية', 200, -5, 0, 0, 0),
          _opt('زيادة الضرائب', 'Raise taxes', 'موالٍ للحرب لكن الشعب بالغضب', 0, -3, -8, 0, 0),
        ],
      ),
      // NEW CARD: Industrial conversion
      _make(
        10,
        'تحويل الصناعة',
        'Industrial conversion',
        'تحويل المصانع لإنتاج الأسلحة.',
        'Convert factories to war production.',
        [
          _opt('تحويل المصانع', 'Convert factories', 'مصانع أسلحة جديدة لكنها غالية', -100, 2, -3, 0, 0),
          _opt('الاكتفاء الحالي', 'Maintain current', 'مواصلة الإنتاج المدني التقليدي', 0, -1, 0, 0, 0),
        ],
      ),
      // NEW CARD: Alliance request
      _make(
        11,
        'طلب تحالف',
        'Alliance request',
        'nation قوية تطالب بالانضمام لحلفها.',
        'A powerful nation demands we join their alliance.',
        [
          _opt('القبول', 'Accept', 'تحالف جديد وعلاقات أقوى', -30, 1, -2, 0, 0),
          _opt('الرفض', 'Refuse', 'علاقات متوترة', 0, -1, -3, 0, 0),
        ],
      ),
      // NEW CARD: Border skirmish
      _make(
        12,
        'اشتباك على الحدود',
        'Border skirmish',
        'Conflict mineur at our border.',
        'Minor conflict at our border.',
        [
          _opt('تصعيد', 'Escalate', ' conflicto militar expanded', -50, 0, 5, 0, 0),
          _opt('خفض التصعيد', 'De-escalate', 'ت Reduction of tension', 0, -1, -3, 0, 0),
        ],
      ),
      // NEW CARD: Arms smuggling
      _make(
        13,
        'تهريب أسلحة',
        'Arms smuggling',
        'أسلحة مجهولةBeing smuggled through our territory.',
        'Unknown arms being smuggled through our territory.',
        [
          _opt('مضيّ', 'Intercept', 'أسلحة مضبوطة and stability +1', -30, 1, -5, 0, 0),
          _opt('تجاهل', 'Ignore', 'unrest +1 and stability -1', 0, -1, 5, 0, 0),
        ],
      ),
    ];
  }
}