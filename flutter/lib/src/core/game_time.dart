/// Port of src/GrandStrategy.Sim/Core/GameTime.cs.
///
/// One tick is one in-game hour. The simulation advances by in-game time
/// only, never by wall clock.
class GameTime {
  static const int hoursPerDay = 24;
  static const int daysPerMonth = 30;
  static const int monthsPerYear = 12;
  static const int daysPerYear = 360;
  static const int ticksPerDay = 24;
  static const int ticksPerMonth = ticksPerDay * 30;
  static const int ticksPerYear = ticksPerMonth * 12;

  /// The year the 1936 scenario starts in.
  static const int defaultStartYear = 1936;

  /// Tick 0 is 1 January of this year, 00:00.
  static int startYear = defaultStartYear;

  /// Reads the start year out of a map's era string ("2026", "1936").
  static void useEra(String? era) {
    int year = defaultStartYear;
    if (era != null && era.isNotEmpty) {
      final int? value = int.tryParse(era.trim());
      if (value != null && value > 1000 && value < 3000) year = value;
    }
    startYear = year;
  }

  static GameDate dateAt(int tick) {
    if (tick < 0) tick = 0;
    final int yearIndex = tick ~/ ticksPerYear;
    final int within = tick % ticksPerYear;
    final int monthIndex = within ~/ ticksPerMonth;
    final int withinMonth = within % ticksPerMonth;
    final int day = withinMonth ~/ ticksPerDay + 1;
    final int hour = withinMonth % ticksPerDay;
    return GameDate(startYear + yearIndex, monthIndex + 1, day, hour);
  }

  static int tickAt(int year, int month, int day, [int hour = 0]) {
    final int years = year - startYear;
    final int months = month - 1;
    final int days = day - 1;
    return years * ticksPerYear + months * ticksPerMonth + days * ticksPerDay + hour;
  }

  static String _pad(int value, int width) => value.toString().padLeft(width, '0');

  static String formatIso(GameDate date) {
    return '${_pad(date.year, 4)}-${_pad(date.month, 2)}-${_pad(date.day, 2)}T${_pad(date.hour, 2)}:00';
  }
}

class GameDate {
  final int year;
  final int month;
  final int day;
  final int hour;

  const GameDate(this.year, this.month, this.day, this.hour);

  int get tick => GameTime.tickAt(year, month, day, hour);

  @override
  String toString() => GameTime.formatIso(this);

  @override
  bool operator ==(Object other) =>
      other is GameDate && year == other.year && month == other.month && day == other.day && hour == other.hour;

  @override
  int get hashCode => ((year * 397) ^ month) * 397 ^ (day * 31 + hour);
}
