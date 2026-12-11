using System;
using GrandStrategy.Sim.Events;
using GrandStrategy.Sim.Politics;
using GrandStrategy.Sim.World;

namespace GrandStrategy.Sim.Engine
{
    /// <summary>
    /// War exhaustion turning into strikes and coups, and generals whose loyalty erodes when a war goes badly.
    /// These are consequences of state, not scripted events: they fire when the numbers say they should.
    /// </summary>
    public static class PoliticsSystem
    {
        public static void Tick(Simulation simulation)
        {
            WorldState world = simulation.World;
            if (world.Tick % 24 != 0) return;

            for (int i = 1; i < world.Nations.Length; i++)
            {
                NationState nation = world.Nations[i];
                if (nation.IsDefeated) continue;

                // a competent foreign minister cools the grudges this nation carries
                GrandStrategy.Sim.Diplomacy.Subjugation.DecayGrievances(world);
                // the form of government and the interior minister both push stability every month
                int drift = GrandStrategy.Sim.World.Governments.StabilityPerMonth(nation.Government);
                if (nation.Ministers[2] != null && nation.Ministers[2].Competence >= 65) drift += 1;
                if (drift != 0)
                    nation.Stability = (byte)Math.Max(0, Math.Min(100, nation.Stability + drift));

                if (nation.AtWarWith.Count > 0)
                {
                    int before = nation.WarExhaustion;
                    nation.WarExhaustion = (byte)Math.Min(100, nation.WarExhaustion + 1);
                    if (before < 50 && nation.WarExhaustion >= 50)
                        world.Events.Append(new SimEvent(world.Tick, EventType.WarExhaustionMilestone, nation.Id, 0, -1, -1, 50, -1, Visibility.For(nation.Id)));
                    if (nation.WarExhaustion >= 70 && simulation.Rng.NextDouble() < 0.02)
                    {
                        nation.Stability = (byte)Math.Max(0, nation.Stability - 8);
                        world.Events.Append(new SimEvent(world.Tick, EventType.Strike, nation.Id, 0, -1, -1, nation.WarExhaustion, -1, Visibility.Public));
                    }
                }
                else if (nation.WarExhaustion > 0 && world.Tick % 168 == 0)
                {
                    nation.WarExhaustion--;
                }

                if (nation.WarExhaustion >= 90 && nation.Stability <= 20 && simulation.Rng.NextDouble() < 0.05)
                {
                    nation.Stability = (byte)Math.Min(100, nation.Stability + 25);
                    nation.WarExhaustion = (byte)Math.Max(0, nation.WarExhaustion - 30);
                    world.Events.Append(new SimEvent(world.Tick, EventType.Coup, nation.Id, nation.Id, -1, -1, nation.Stability, -1, Visibility.Public));
                }

                for (int g = 0; g < world.Generals.Count; g++)
                {
                    General general = world.Generals[g];
                    if (general.Nation != nation.Id) continue;
                    if (nation.WarExhaustion > 60 && simulation.Rng.NextDouble() < 0.01)
                        general.Loyalty = (byte)Math.Max(0, general.Loyalty - 3);
                    if (general.Loyalty < 25 && !general.Refused && simulation.Rng.NextDouble() < 0.02)
                    {
                        general.Refused = true;
                        world.Events.Append(new SimEvent(world.Tick, EventType.GeneralRefused, nation.Id, 0, -1, -1, general.Id, -1, Visibility.For(nation.Id)));
                    }
                }
            }
        }
    }
}
