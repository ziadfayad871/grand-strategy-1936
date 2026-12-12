using GrandStrategy.Sim.Economy;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.World;
using Xunit;

namespace GrandStrategy.Sim.Tests
{
    /// <summary>M42: natural resources. The country figures are the real 1936 ones, a province's share follows the
    /// population the nation still holds, and a shortage is felt in the factories and in the street.</summary>
    public class M42_ResourcesTests
    {
        [Fact]
        public void TheTableCarriesTheReal1936Figures()
        {
            Assert.Equal(148000, Resources.AnnualOutput("USA", (int)ResourceKind.Oil));
            Assert.Equal(130000, Resources.AnnualOutput("SUN", (int)ResourceKind.Coal));
            Assert.Equal(460, Resources.AnnualOutput("GBR", (int)ResourceKind.Rubber));
            Assert.Equal(0, Resources.AnnualOutput("EGY", (int)ResourceKind.Coal));
            Assert.Equal(200, Resources.AnnualOutput("EGY", (int)ResourceKind.Oil));
        }

        [Fact]
        public void TheModernMapFindsTheSameCountryThroughItsAlias()
        {
            Assert.Equal(Resources.AnnualOutput("SUN", (int)ResourceKind.Coal),
                Resources.AnnualOutput("RUS", (int)ResourceKind.Coal));
            Assert.Equal(Resources.AnnualOutput("CHI", (int)ResourceKind.Coal),
                Resources.AnnualOutput("CHN", (int)ResourceKind.Coal));
        }

        [Fact]
        public void OutputIsTheCountryFigureSplitOverTwelveMonths()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 201);
            WorldState world = simulation.World;
            NationState usa = world.Nation(SimFixture.NationByTag(simulation.Map, "USA"));
            ResourceLine[] lines = Resources.Compute(world, usa);

            // the United States holds all of its own provinces at the start, so it gets all of its own oil
            Assert.InRange(lines[(int)ResourceKind.Oil].Output, 148000 / 12.0 * 0.99, 148000 / 12.0 * 1.01);
            Assert.True(lines[(int)ResourceKind.Coal].Ratio >= 1.0);
        }

        [Fact]
        public void EgyptStartsShortOfCoalAndTheFactoriesFeelIt()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 202);
            WorldState world = simulation.World;
            NationState egypt = world.Nation(SimFixture.NationByTag(simulation.Map, "EGY"));
            ResourceLine[] lines = Resources.Compute(world, egypt);

            Assert.Equal(0.0, lines[(int)ResourceKind.Coal].Output, 3);
            Assert.True(lines[(int)ResourceKind.Coal].Need > 0);
            Assert.Equal(0.0, lines[(int)ResourceKind.Coal].Ratio, 3);
            // without coal or iron the factories still make something, but not all of it
            Assert.Equal(0.55, Resources.WeaponsMultiplier(lines), 3);
            Assert.Equal(0.70, Resources.GoodsMultiplier(lines), 3);
        }

        [Fact]
        public void ASurplusIsSoldAndPaysTheTreasury()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 203);
            WorldState world = simulation.World;
            NationState usa = world.Nation(SimFixture.NationByTag(simulation.Map, "USA"));
            int before = usa.Treasury;

            Resources.Monthly(simulation);

            Assert.True(usa.Treasury > before, "the surplus of a resource-rich country should reach the treasury");
        }

        [Fact]
        public void ACoalWinterRaisesUnrestInTheProvinces()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 204);
            WorldState world = simulation.World;
            NationState egypt = world.Nation(SimFixture.NationByTag(simulation.Map, "EGY"));
            int province = -1;
            for (int p = 0; p < world.Provinces.Length; p++)
            {
                if (world.Provinces[p].Controller != egypt.Id) continue;
                province = p;
                break;
            }
            Assert.True(province >= 0);
            world.Provinces[province].Unrest = 10;

            Resources.Monthly(simulation);

            Assert.True(world.Provinces[province].Unrest > 10);
        }

        [Fact]
        public void ResourcesAreDeterministicForTheSameSeed()
        {
            Simulation a = SimFixture.NewSimulation(seed: 205);
            Simulation b = SimFixture.NewSimulation(seed: 205);
            NationState nationA = a.World.Nation(SimFixture.NationByTag(a.Map, "ITA"));
            NationState nationB = b.World.Nation(SimFixture.NationByTag(b.Map, "ITA"));

            ResourceLine[] linesA = Resources.Compute(a.World, nationA);
            ResourceLine[] linesB = Resources.Compute(b.World, nationB);

            for (int k = 0; k < Resources.KindCount; k++)
            {
                Assert.Equal(linesA[k].Output, linesB[k].Output, 6);
                Assert.Equal(linesA[k].Need, linesB[k].Need, 6);
            }
        }
    }
}
