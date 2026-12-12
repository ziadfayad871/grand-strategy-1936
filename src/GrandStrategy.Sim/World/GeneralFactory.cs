using System;
using GrandStrategy.Sim.Core;

namespace GrandStrategy.Sim.World
{
    /// <summary>
    /// Generals are generated, not authored: a seeded name table per culture group would be ideal, but until that
    /// exists the names come from a small table of real Arabic and European given names and ranks, chosen by the
    /// same seeded RNG as everything else. Skill and loyalty are seeded too.
    /// </summary>
    public static class GeneralFactory
    {
        private static readonly string[] Names =
        {
            "أحمد", "محمود", "يوسف", "علي", "حسن", "عمر", "خالد", "سعيد", "إبراهيم", "مصطفى",
            "فريد", "رأفت", "عزيز", "أنور", "صلاح", "طه", "زكي", "شكري", "كمال", "لطفي"
        };

        private static readonly string[] Ranks =
        {
            "فريق أول", "لواء", "عميد", "قائد"
        };

        public static void CreateFor(WorldState world, NationState nation, DeterministicRandom rng, int count)
        {
            if (nation.Id == 0) return;
            for (int i = 0; i < count; i++)
            {
                General general = new General
                {
                    Id = world.NextGeneralId++,
                    Nation = nation.Id,
                    NameKey = Ranks[rng.NextInt(0, Ranks.Length)] + " " + Names[rng.NextInt(0, Names.Length)],
                    Skill = (byte)rng.NextInt(25, 85),
                    Loyalty = (byte)rng.NextInt(55, 95),
                    Battles = 0,
                    Refused = false
                };
                world.Generals.Add(general);
            }
        }
    }
}
