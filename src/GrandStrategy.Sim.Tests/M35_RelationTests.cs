using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.Persistence;
using GrandStrategy.Sim.World;
using Xunit;

namespace GrandStrategy.Sim.Tests
{
    /// <summary>M35: every pair of nations carries a relation, it is the same seen from either side, and a save
    /// brings it back exactly.</summary>
    public class M35_RelationTests
    {
        [Fact]
        public void ANewWorldStartsWithEveryPairAtZero()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 41);
            WorldState world = simulation.World;
            Assert.Equal(world.Nations.Length * world.Nations.Length, world.Relations.Length);
            Assert.Equal(0, world.Relation(1, 2));
            Assert.Equal(100, world.Relation(2, 2));
        }

        [Fact]
        public void ARelationReadsTheSameFromBothSidesAndIsClamped()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 42);
            WorldState world = simulation.World;
            world.SetRelation(1, 2, 35);
            Assert.Equal(35, world.Relation(1, 2));
            Assert.Equal(35, world.Relation(2, 1));
            world.SetRelation(1, 2, 500);
            Assert.Equal(100, world.Relation(1, 2));
            world.SetRelation(1, 2, -500);
            Assert.Equal(-100, world.Relation(2, 1));
        }

        [Fact]
        public void ASaveCarriesTheRelationsBack()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 43);
            WorldState world = simulation.World;
            world.SetRelation(1, 2, 44);
            world.SetRelation(1, 3, -37);
            byte[] saved = SaveCodec.Write(simulation);
            WorldState loaded = SaveCodec.ReadWorld(saved, simulation.Map);
            Assert.Equal(44, loaded.Relation(1, 2));
            Assert.Equal(44, loaded.Relation(2, 1));
            Assert.Equal(-37, loaded.Relation(3, 1));
            Assert.Equal(0, loaded.Relation(2, 3));
        }
    }
}
