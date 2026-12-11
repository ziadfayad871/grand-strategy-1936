using System;
using System.Globalization;
using GrandStrategy.Sim.Core;

namespace GrandStrategy.Sim.Narrative
{
    /// <summary>
    /// Arabic text helpers. The UI is Arabic-first with Arabic-Indic digits, so every number the player reads
    /// goes through here; the simulation itself only ever stores integers and ids.
    /// </summary>
    public static class ArabicText
    {
        private static readonly char[] IndicDigits = { '\u0660', '\u0661', '\u0662', '\u0663', '\u0664', '\u0665', '\u0666', '\u0667', '\u0668', '\u0669' };

        private static readonly string[] MonthNames =
        {
            "January",
            "February",
            "March",
            "April",
            "May",
            "June",
            "July",
            "August",
            "September",
            "October",
            "November",
            "December",
        };

        /// <summary>The interface is English, so numbers stay in Latin digits: 1936, not ١٩٣٦.</summary>
        public static string Digits(long value)
        {
            return value.ToString(CultureInfo.InvariantCulture);
        }

        public static string Digits(int value) { return Digits((long)value); }

        public static string Month(int month)
        {
            int index = month - 1;
            return index >= 0 && index < MonthNames.Length ? MonthNames[index] : "";
        }

        public static string Date(GameDate date)
        {
            return Digits(date.Day) + " " + Month(date.Month) + " " + Digits(date.Year);
        }

        public static string DateAt(long tick) { return Date(GameTime.DateAt(tick)); }

        public static string Duration(long ticks)
        {
            if (ticks < 24) return Digits(ticks) + " \u0633\u0627\u0639\u0629";
            long days = ticks / 24;
            if (days < 30) return Digits(days) + " \u064A\u0648\u0645";
            long months = days / 30;
            if (months < 12) return Digits(months) + " \u0634\u0647\u0631";
            return Digits(months / 12) + " \u0633\u0646\u0629";
        }

        public static string Signed(double value)
        {
            long rounded = (long)Math.Round(value);
            return (rounded >= 0 ? "+" : "-") + Digits(Math.Abs(rounded));
        }
    }
}
