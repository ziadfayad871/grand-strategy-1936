// Port of src/GrandStrategy.Sim/Narrative/ArabicText.cs.
import '../../core/game_time.dart';

class ArabicText {
  static const List<String> monthNames = [
    'يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو',
    'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر',
  ];

  static String digits(int value) => value.toString();

  static String month(int month) {
    final int index = month - 1;
    return index >= 0 && index < monthNames.length ? monthNames[index] : '';
  }

  static String date(GameDate date) => '${digits(date.day)} ${month(date.month)} ${digits(date.year)}';

  static String dateAt(int tick) => date(GameTime.dateAt(tick));

  static String duration(int ticks) {
    if (ticks < 24) return '${digits(ticks)} ساعة';
    final int days = ticks ~/ 24;
    if (days < 30) return '${digits(days)} يوم';
    final int months = days ~/ 30;
    if (months < 12) return '${digits(months)} شهر';
    return '${digits(months ~/ 12)} سنة';
  }

  static String signed(double value) {
    final int rounded = _roundHalfEven(value);
    return '${rounded >= 0 ? '+' : '-'}${digits(rounded.abs())}';
  }

  static int _roundHalfEven(double value) {
    final double floor = value.floorToDouble();
    final double diff = value - floor;
    if (diff > 0.5) return floor.toInt() + 1;
    if (diff < 0.5) return floor.toInt();
    return floor.toInt().isEven ? floor.toInt() : floor.toInt() + 1;
  }
}
