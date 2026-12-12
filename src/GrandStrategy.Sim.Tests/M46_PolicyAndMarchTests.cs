using GrandStrategy.Sim.Ai;
using GrandStrategy.Sim.Commands;
using GrandStrategy.Sim.Diplomacy;
using GrandStrategy.Sim.Military;
using GrandStrategy.Sim.Politics;
using GrandStrategy.Sim.World;
using Xunit;

namespace GrandStrategy.Sim.Tests
{
    public class M46_PolicyAndMarchTests
    {
        [Fact]
        public void AiCanChooseTaxReliefAndExplainTheWorkerPressureAfterReload()
        {
            var sim = SimFixture.NewSimulation();
            var world = sim.World;
            var nation = System.Array.Find(world.Nations, n => n.Id != 0 && n.Id != world.PlayerNation && !n.IsDefeated);
            Assert.NotNull(nation);
            nation.TaxRate = 65;
            nation.Stability = 8;
            nation.Treasury = 300;
            nation.FactionMood[(int)Faction.Workers] = 4;
            nation.Weights.Caution = 1;
            nation.Weights.Aggression = 0;
            UtilityBrain.RunAll(sim);
            Assert.Equal(60, nation.TaxRate);
            Assert.Equal(7, nation.FactionMood[(int)Faction.Workers]);
            var loaded = GrandStrategy.Sim.Engine.Simulation.Load(sim.Save(), sim.Map, sim.Config);
            var record = Assert.Single(loaded.World.Decisions.ForNation(nation.Id));
            Assert.Equal(ActionType.LowerTaxes, record.Action);
            Assert.True(record.FactorPoints(ScoreFactor.WorkerDiscontent) > 0);
        }

        [Fact]
        public void SigningPeaceCancelsEntryIntoRivalTerritoryMidMarchWithoutBurningFuel()
        {
            var sim = SimFixture.NewSimulation();
            var world = sim.World;
            Assert.True(SimFixtureHelpers.TryFindForeignBorder(sim.Map, world, out int from, out int to, out byte a, out byte b));
            var army = new Army { Id = world.NextArmyId++, Nation = a, ProvinceId = from, MoveTarget = -1, Fuel = Army.FuelCapacity };
            world.Armies.Add(army);
            world.Nation(a).AtWarWith.Add(b);
            world.Nation(b).AtWarWith.Add(a);
            Assert.True(sim.Apply(new SimCommand(CommandType.MoveArmy, a, world.Tick, provinceId: to, armyId: army.Id)).Accepted);
            MovementSystem.Tick(sim);
            Assert.True(army.IsMoving);
            Assert.True(army.MoveProgress > 0);
            int moodA = world.Nation(a).FactionMood[(int)Faction.Workers];
            int moodB = world.Nation(b).FactionMood[(int)Faction.Workers];
            DiplomacySystem.SignPeace(sim, a, b);
            Assert.Equal(moodA + 8, world.Nation(a).FactionMood[(int)Faction.Workers]);
            Assert.Equal(moodB + 8, world.Nation(b).FactionMood[(int)Faction.Workers]);
            MovementSystem.Tick(sim);
            Assert.False(army.IsMoving);
            Assert.Equal(from, army.ProvinceId);
            Assert.Equal(Army.FuelCapacity, army.Fuel);
        }
    }
}
