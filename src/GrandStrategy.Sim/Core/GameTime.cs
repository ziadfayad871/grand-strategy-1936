using System;

namespace GrandStrategy.Sim.Core
{
    /// <summary>
    /// One tick is one in-game hour. The simulation advances by in-game time only, never by wall clock,
    /// so a late or early real-world tick cannot change an outcome.
    /// </summary>
    public static class GameTime
    {
        public const int HoursPerDay = 24;
        public const int DaysPerMonth = 30;
        public const int MonthsPerYear = 12;
        public const int DaysPerYear = 360;
        public const long TicksPerDay = 24;
        public const long TicksPerMonth = TicksPerDay * 30;
        public const long TicksPerYear = TicksPerMonth * 12;

        /// <summary>The year the 1936 scenario starts in. Kept as the fallback for maps that carry no era.</summary>
        public const int DefaultStartYear = 1936;

        /// <summary>Tick 0 is 1 January of this year, 00:00. The map file says which era it holds, so the
        /// present-day map starts in 2026 and the 1936 map still starts in 1936. The clock is 360 days a year,
        /// which keeps every month the same length so no tick lands on a missing 31st.</summary>
        public static int StartYear = DefaultStartYear;

        /// <summary>Reads the start year out of a map's era string ("2026", "1936"). Anything unusable
        /// leaves the 1936 default in place, so a bad era can never move the clock.</summary>
        public static void UseEra(string era)
        {
            int year = DefaultStartYear;
            if (!string.IsNullOrEmpty(era))
            {
                int value;
                if (int.TryParse(era.Trim(), out value) && value > 1000 && value < 3000) year = value;
            }
            StartYear = year;
        }

        public static GameDate DateAt(long tick)
        {
            if (tick < 0) tick = 0;
            long yearIndex = tick / TicksPerYear;
            long within = tick % TicksPerYear;
            int monthIndex = (int)(within / TicksPerMonth);
            long withinMonth = within % TicksPerMonth;
            int day = (int)(withinMonth / TicksPerDay) + 1;
            int hour = (int)(withinMonth % TicksPerDay);
            return new GameDate(StartYear + (int)yearIndex, monthIndex + 1, day, hour);
        }

        public static long TickAt(int year, int month, int day, int hour = 0)
        {
            long years = year - StartYear;
            long months = (month - 1);
            long days = (day - 1);
            return years * TicksPerYear + months * TicksPerMonth + days * TicksPerDay + hour;
        }

        public static string FormatIso(GameDate date)
        {
            return date.Year.ToString("D4") + "-" + date.Month.ToString("D2") + "-" + date.Day.ToString("D2") + "T" + date.Hour.ToString("D2") + ":00";
        }
    }

    public readonly struct GameDate
    {
        public readonly int Year;
        public readonly int Month;
        public readonly int Day;
        public readonly int Hour;

        public GameDate(int year, int month, int day, int hour)
        {
            Year = year; Month = month; Day = day; Hour = hour;
        }

        public long Tick { get { return GameTime.TickAt(Year, Month, Day, Hour); } }

        public override string ToString() { return GameTime.FormatIso(this); }

        public bool Equals(GameDate other)
        {
            return Year == other.Year && Month == other.Month && Day == other.Day && Hour == other.Hour;
        }

        public override bool Equals(object obj) { return obj is GameDate other && Equals(other); }

        public override int GetHashCode()
        {
            unchecked { return ((Year * 397) ^ Month) * 397 ^ (Day * 31 + Hour); }
        }
    }
}
