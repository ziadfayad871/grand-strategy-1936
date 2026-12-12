using System;
using System.Collections.Generic;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.Events;
using GrandStrategy.Sim.Narrative;
using GrandStrategy.Sim.World;

namespace GrandStrategy.Sim.Diplomacy
{
    /// <summary>
    /// How a war is going, worked out from the map itself: the ground each side holds, whose capital is in whose
    /// hands, and the battles won since it started. 0..100 for the attacker, so 100 is a nation that has taken
    /// everything it came for. Nothing here is stored: the same world always gives the same score.
    /// </summary>
    public static class WarScore
    {
        public static int For(Simulation simulation, War war, byte nation)
        {
            if (war == null) return 0;      // a war nobody recorded has no score; the old rules still answer
            int attacker = OfAttacker(simulation, war);
            return nation == war.Attacker ? attacker : 100 - attacker;
        }

        public static int OfAttacker(Simulation simulation, War war)
        {
            if (war == null) return 0;
            WorldState world = simulation.World;
            int defenderTotal = 0, held = 0, lost = 0;
            for (int p = 0; p < world.Provinces.Length; p++)
            {
                ProvinceState province = world.Provinces[p];
                if (province.Owner == war.Defender)
                {
                    defenderTotal++;
                    if (province.Controller == war.Attacker) held++;
                }
                else if (province.Owner == war.Attacker && province.Controller == war.Defender) lost++;
            }
            if (defenderTotal < 1) defenderTotal = 1;
            int score = (held * 140) / defenderTotal;
            if (score > 70) score = 70;
            int capital = CapitalOf(world, war.Defender);
            if (capital >= 0 && world.Provinces[capital].Controller == war.Attacker) score += 15;
            score += Math.Min(15, BattlesWon(simulation, war));
            score -= Math.Min(30, lost * 10);
            if (score < 0) score = 0;
            if (score > 100) score = 100;
            return score;
        }

        public static int Held(Simulation simulation, War war)
        {
            WorldState world = simulation.World;
            int held = 0;
            for (int p = 0; p < world.Provinces.Length; p++)
                if (world.Provinces[p].Owner == war.Defender && world.Provinces[p].Controller == war.Attacker) held++;
            return held;
        }

        public static int Land(WorldState world, byte nation)
        {
            int total = 0;
            for (int p = 0; p < world.Provinces.Length; p++)
                if (world.Provinces[p].Owner == nation) total++;
            return total;
        }

        private static int CapitalOf(WorldState world, byte nation)
        {
            for (int p = 0; p < world.Provinces.Length; p++)
                if (world.Provinces[p].IsCapital && world.Provinces[p].Owner == nation) return p;
            return -1;
        }

        private static int BattlesWon(Simulation simulation, War war)
        {
            WorldState world = simulation.World;
            List<SimEvent> events = world.Events.Between(war.StartTick, world.Tick);
            int won = 0;
            for (int i = 0; i < events.Count; i++)
                if (events[i].Type == EventType.BattleFought && events[i].Actor == war.Attacker) won++;
            return won;
        }

        /// <summary>The score a settlement of this kind needs before the other side signs it.</summary>
        public static int Demand(Simulation simulation, War war, PeaceTerm term, int provinceId)
        {
            if (term == PeaceTerm.Truce) return 0;      // the other side's own reading of the war decides a pause
            if (term == PeaceTerm.White) return 20;
            if (term == PeaceTerm.Tribute) return 35;
            // ground is only given up by a nation that has been beaten, unless it is the claimed province coming home
            if (war != null && war.Goal == WarGoal.Recover && war.GoalProvince == provinceId) return 45;
            return 55;
        }

        /// <summary>What the war is for, in the words the player reads.</summary>
        public static string GoalArabic(WarGoal goal)
        {
            if (goal == WarGoal.Recover) return "استعادة محافظة";
            if (goal == WarGoal.Tribute) return "جزية";
            if (goal == WarGoal.Puppet) return "تغيير الحكومة";
            if (goal == WarGoal.Punish) return "تأديب";
            return "احتلال أرض";
        }

        /// <summary>The line under the score: the ground, the capital, the battles, in numbers.</summary>
        public static string ExplainArabic(Simulation simulation, War war, byte nation)
        {
            WorldState world = simulation.World;
            int held = Held(simulation, war);
            byte other = war.Other(nation);
            int land = Land(world, other);
            int score = For(simulation, war, nation);
            string text = "بتحتل " + ArabicText.Digits(held) + " من " + ArabicText.Digits(land) + " محافظة";
            int capital = CapitalOf(world, other);
            if (capital >= 0 && world.Provinces[capital].Controller == nation) text += " · عاصمتهم في إيدك";
            int months = (int)((world.Tick - war.StartTick) / (24L * 30L));
            // a war in its first month reads as "0 months", which looks like a broken counter: say it in words
            text += months <= 0
                ? " · الحرب بدأت الشهر ده"
                : " · الحرب بقالها " + ArabicText.Digits(months) + " شهر";
            text += " · النقاط " + ArabicText.Digits(score);
            return text;
        }
    }
}
