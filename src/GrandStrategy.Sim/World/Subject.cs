using System;

namespace GrandStrategy.Sim.World
{
    /// <summary>How a nation stands to another: on its own, or under one. A vassal pays more and answers the
    /// overlord's wars; a protectorate pays less and keeps its own wars.</summary>
    public enum SubjectKind : byte
    {
        Independent = 0,
        Vassal = 1,
        Protectorate = 2
    }

    public static class Subjects
    {
        public const int Count = 3;
        public const byte NoOverlord = 255;
        public const int DemandCost = 60;

        public static readonly string[] NamesArabic = { "Independent", "Subject", "Protectorate" };

        public static bool IsValid(int kind) { return kind >= 0 && kind < Count; }

        /// <summary>The share of a subject's monthly income that goes to its overlord.</summary>
        public static double TributeShare(SubjectKind kind)
        {
            if (kind == SubjectKind.Vassal) return 0.25;
            if (kind == SubjectKind.Protectorate) return 0.10;
            return 0.0;
        }

        /// <summary>A vassal is dragged into its overlord's wars; a protectorate is not.</summary>
        public static bool FightsForOverlord(SubjectKind kind) { return kind == SubjectKind.Vassal; }

        public static string NameArabicOf(SubjectKind kind)
        {
            return IsValid((int)kind) ? NamesArabic[(int)kind] : NamesArabic[0];
        }

        public static string Explain(SubjectKind kind)
        {
            if (kind == SubjectKind.Vassal) return "pays 25% of its income and fights with its overlord";
            if (kind == SubjectKind.Protectorate) return "pays 10% of its income and keeps its own wars";
            return "Independent, pays nobody";
        }
    }
}
