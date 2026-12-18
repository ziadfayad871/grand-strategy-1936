// Port of src/GrandStrategy.Sim/World/GeneralFactory.cs.
import '../../core/deterministic_random.dart';
import '../sim_model.dart';

class GeneralFactory {
  static const List<String> names = [
    'أحمد', 'محمود', 'يوسف', 'علي', 'حسن', 'عمر', 'خالد', 'سعيد', 'إبراهيم', 'مصطفى',
    'فريد', 'رأفت', 'عزيز', 'أنور', 'صلاح', 'طه', 'زكي', 'شكري', 'كمال', 'لطفي'
  ];

  static const List<String> ranks = ['فريق أول', 'لواء', 'عميد', 'قائد'];

  static void createFor(WorldState world, NationState nation, DeterministicRandom rng, int count) {
    if (nation.id == 0) return;
    for (int i = 0; i < count; i++) {
      final General general = General()
        ..id = world.nextGeneralId++
        ..nation = nation.id
        ..nameKey = '${ranks[rng.nextInt(0, ranks.length)]} ${names[rng.nextInt(0, names.length)]}'
        ..skill = rng.nextInt(25, 85) & 0xFF
        ..loyalty = rng.nextInt(55, 95) & 0xFF
        ..battles = 0
        ..refused = false;
      world.generals.add(general);
    }
  }
}
