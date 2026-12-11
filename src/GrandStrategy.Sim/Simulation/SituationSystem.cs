using System;
using GrandStrategy.Sim.Events;
using GrandStrategy.Sim.Military;
using GrandStrategy.Sim.World;

namespace GrandStrategy.Sim.Engine
{
    public enum SituationKind : byte
    {
        ArmyFarFromHome = 1,
        ProvinceStarving = 2,
        AllyCollapsing = 3,
        CapitalThreatened = 4,
        TreasuryEmpty = 5,
        EnemyWeakening = 6
    }

    /// <summary>
    /// Situations are detected from state, never drawn from a fixed list: an army that is cut off, a province that
    /// has lost its supply, an ally whose exhaustion is past the point of usefulness, a capital with an enemy next
    /// door. The same rules fire for the player and for every AI nation.
    /// </summary>
    public static class SituationSystem
    {
        public static void Check(Simulation simulation)
        {
            WorldState world = simulation.World;
            for (int i = 1; i < world.Nations.Length; i++)
            {
                NationState nation = world.Nations[i];
                if (nation.IsDefeated) continue;

                int capital = nation.CapitalProvince;
                if (capital >= 0 && capital < world.Provinces.Length)
                {
                    int[] neighbours = simulation.Map.Neighbors(capital);
                    for (int k = 0; k < neighbours.Length; k++)
                    {
                        int next = neighbours[k];
                        if (world.Provinces[next].Controller == nation.Id) continue;
                        if (!nation.IsAtWarWith(world.Provinces[next].Controller)) continue;
                        if (world.ArmiesIn(next).Count == 0) continue;
                        Raise(world, nation.Id, SituationKind.CapitalThreatened, capital, world.Provinces[next].Controller);
                        break;
                    }
                }

                if (nation.Treasury == 0) Raise(world, nation.Id, SituationKind.TreasuryEmpty, -1, 0);

                for (int a = 0; a < world.Armies.Count; a++)
                {
                    Army army = world.Armies[a];
                    if (army.Nation != nation.Id) continue;
                    if (army.Supply > 0) continue;
                    Raise(world, nation.Id, SituationKind.ArmyFarFromHome, army.ProvinceId, army.Id);
                }

                for (int allyIndex = 0; allyIndex < nation.Allies.Count; allyIndex++)
                {
                    NationState ally = world.Nation(nation.Allies[allyIndex]);
                    if (ally == null) continue;
                    if (ally.WarExhaustion >= 80 || ally.IsDefeated)
                        Raise(world, nation.Id, SituationKind.AllyCollapsing, -1, ally.Id);
                }
            }
        }

        private static void Raise(WorldState world, byte nation, SituationKind kind, int provinceId, int subject)
        {
            int lookback = 0;
            for (int i = world.Events.Count - 1; i >= 0 && lookback < 200; i--, lookback++)
            {
                SimEvent evt = world.Events[i];
                if (evt.Type != EventType.SituationRaised) continue;
                if (evt.Actor != nation) continue;
                if (evt.Value != (int)kind) continue;
                if (evt.ProvinceId != provinceId) continue;
                if (evt.ArmyId != subject) continue;
                return;
            }
            world.Events.Append(new SimEvent(world.Tick, EventType.SituationRaised, nation, 0, provinceId, subject,
                (int)kind, -1, Visibility.For(nation)));
        }
    }
}
