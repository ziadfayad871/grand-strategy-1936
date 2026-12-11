using System;
using GrandStrategy.Sim.Economy;
using GrandStrategy.Sim.World;
using Xunit;

namespace GrandStrategy.Sim.Tests
{
    /// <summary>M18: the wider catalogue - every building is grouped, and the ones that promise a road or a wall
    /// give the effect they promise.</summary>
    public class M18_BuildCatalogueTests
    {
        [Fact]
        public void EveryBuildingHasACategoryAndAName()
        {
            foreach (BuildingSpec spec in Buildings.All)
            {
                Assert.False(string.IsNullOrWhiteSpace(spec.NameArabic));
                Assert.False(string.IsNullOrWhiteSpace(Buildings.CategoryName(spec.Category)));
                Assert.True(spec.Cost > 0);
                Assert.True(spec.Months > 0);
            }
        }

        [Fact]
        public void RoadsAndRailwaysCarryAnArmyFasterThanOpenGround()
        {
            Assert.Equal(0.0, Buildings.MovementBonus((byte)BuildingKind.None), 3);
            Assert.Equal(0.0, Buildings.MovementBonus((byte)BuildingKind.Farm), 3);
            Assert.True(Buildings.MovementBonus((byte)BuildingKind.Roads) > 0);
            Assert.True(Buildings.MovementBonus((byte)BuildingKind.Railway) >
                        Buildings.MovementBonus((byte)BuildingKind.Roads));
        }

        [Fact]
        public void WallsAndBarracksAreWorthFortification()
        {
            Assert.True(Buildings.Of(BuildingKind.Walls).Defense > 0);
            Assert.True(Buildings.Of(BuildingKind.Barracks).Defense > 0);
            Assert.Equal(0, Buildings.Of(BuildingKind.Farm).Defense);
        }

        [Fact]
        public void ARailwayNeedsAPopulationToServe()
        {
            Assert.True(Buildings.Of(BuildingKind.Railway).NeedsPopulation > 0);
            Assert.Equal(0, Buildings.Of(BuildingKind.Roads).NeedsPopulation);
        }
    }
}
