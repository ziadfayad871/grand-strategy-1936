using GrandStrategy.Sim.Events;
using GrandStrategy.Sim.World;

namespace GrandStrategy.Sim.Engine
{
    /// <summary>
    /// Asymmetric goals: a small country can win by surviving, a middle power by taking provinces, a trading nation
    /// by filling its treasury. The goal is part of the nation's state and is checked monthly, so "won" means the
    /// condition held, not that a script fired.
    /// </summary>
    public static class GoalSystem
    {
        public static void Monthly(Simulation simulation)
        {
            WorldState world = simulation.World;
            for (int i = 1; i < world.Nations.Length; i++)
            {
                NationState nation = world.Nations[i];
                if (nation.IsDefeated || nation.GoalAchieved) continue;
                if (nation.Goal.Kind == GoalKind.None) continue;

                bool achieved = false;
                switch (nation.Goal.Kind)
                {
                    case GoalKind.SurviveYears:
                        achieved = world.Tick >= nation.Goal.DeadlineTick;
                        break;
                    case GoalKind.CaptureProvinces:
                        achieved = world.CountControlledBy(nation.Id) >= nation.Goal.Target;
                        break;
                    case GoalKind.ReachTreasury:
                        achieved = nation.Treasury >= nation.Goal.Target;
                        break;
                    case GoalKind.BreakCoalition:
                        achieved = nation.WarsDeclared == 0 && world.Tick >= nation.Goal.DeadlineTick;
                        break;
                }
                if (!achieved) continue;
                nation.GoalAchieved = true;
                world.Events.Append(new SimEvent(world.Tick, EventType.GoalAchieved, nation.Id, 0, -1, -1,
                    (int)nation.Goal.Kind, -1, Visibility.Public));
            }
        }
    }
}
