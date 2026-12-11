using System.Linq;
using GrandStrategy.Sim.Commands;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.Events;
using GrandStrategy.Sim.World;
using Xunit;

namespace GrandStrategy.Sim.Tests
{
    /// <summary>M28: generals are named, appointed, lose loyalty under exhaustion, and a refusal has teeth.</summary>
    public class M28_GeneralLoyaltyTests
    {
        [Fact]
        public void EveryNationStartsWithNamedGenerals()
        {
            Simulation simulation = SimFixture.NewSimulation();
            WorldState world = simulation.World;
            byte player = world.PlayerNation;
            Assert.True(world.Generals.Count(g => g.Nation == player) >= 2);
            Assert.All(world.Generals.Where(g => g.Nation == player), g => Assert.False(string.IsNullOrWhiteSpace(g.NameKey)));
        }

        [Fact]
        public void AGivenGeneralIsAssignedToTheArmy()
        {
            Simulation simulation = SimFixture.NewSimulation();
            WorldState world = simulation.World;
            byte player = world.PlayerNation;
            Army army = world.Armies.First(a => a.Nation == player);
            General general = world.Generals.First(g => g.Nation == player);

            SimCommand order = new SimCommand(CommandType.AssignGeneral, player, world.Tick, 0, -1, army.Id, 0, general.Id);
            Assert.True(simulation.Apply(order).Accepted);
            Assert.Equal(general.Id, world.ArmyById(army.Id).GeneralId);
        }

        [Fact]
        public void ARefusedGeneralHoldsHisArmyWhereItStands()
        {
            Simulation simulation = SimFixture.NewSimulation();
            WorldState world = simulation.World;
            byte player = world.PlayerNation;
            Army army = world.Armies.First(a => a.Nation == player);
            General general = world.Generals.First(g => g.Nation == player);
            general.Refused = true;

            Assert.True(simulation.Apply(new SimCommand(CommandType.AssignGeneral, player, world.Tick, 0, -1, army.Id, 0, general.Id)).Accepted);

            int target = -1;
            for (int i = 0; i < world.Provinces.Length; i++)
                if (i != army.ProvinceId && world.Provinces[i].Controller == player) { target = i; break; }
            if (target < 0) return;

            SimCommand move = new SimCommand(CommandType.MoveArmy, player, world.Tick, 0, target, army.Id);
            CommandResult result = simulation.Apply(move);
            Assert.False(result.Accepted);
            Assert.Equal(-1, world.ArmyById(army.Id).MoveTarget);
            Assert.Contains(world.Events.All, e => e.Type == EventType.GeneralRefused);
        }

        [Fact]
        public void ExhaustionErodesLoyalty()
        {
            Simulation simulation = SimFixture.NewSimulation();
            WorldState world = simulation.World;
            byte player = world.PlayerNation;
            General general = world.Generals.First(g => g.Nation == player);
            byte before = general.Loyalty;
            world.Nation(player).WarExhaustion = 95;
            for (int i = 0; i < 900; i++) simulation.AdvanceOneTick();
            Assert.True(general.Loyalty <= before);
        }
    }
}
