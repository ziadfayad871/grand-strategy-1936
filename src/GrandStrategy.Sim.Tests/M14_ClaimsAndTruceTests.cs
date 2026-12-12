using System;
using GrandStrategy.Sim.Commands;
using GrandStrategy.Sim.Core;
using GrandStrategy.Sim.Diplomacy;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.Map;
using GrandStrategy.Sim.Military;
using GrandStrategy.Sim.World;
using Xunit;

namespace GrandStrategy.Sim.Tests
{
    /// <summary>
    /// A claim and a ceasefire are the two ways out of a war that the player could not reach before: one makes a
    /// province cheaper to take, the other stops the fighting without settling who won.
    /// </summary>
    public class M14_ClaimsAndTruceTests
    {
        private static readonly Lazy<ProvinceMap> Loaded = new Lazy<ProvinceMap>(() => ProvinceMap.Load(RepoPaths.ModernMapFile));

        private static ProvinceMap Map { get { return Loaded.Value; } }

        private static Simulation Start()
        {
            Simulation simulation = Simulation.CreateNew(Map, 2026UL, new SimulationConfig(), Tag("EGY"));
            simulation.World.Paused = false;
            return simulation;
        }

        private static byte Tag(string tag)
        {
            for (int i = 0; i < Map.Nations.Length; i++)
                if (string.Equals(Map.Nations[i].Tag, tag, StringComparison.OrdinalIgnoreCase)) return Map.Nations[i].Id;
            throw new InvalidOperationException("no nation " + tag);
        }

        /// <summary>A province held by someone else that touches ground the player holds.</summary>
        private static int NeighbourProvince(Simulation simulation, out byte holder)
        {
            WorldState world = simulation.World;
            for (int p = 0; p < world.Provinces.Length; p++)
            {
                ProvinceState province = world.Provinces[p];
                if (province.Controller != world.PlayerNation) continue;
                int[] next = simulation.Map.Neighbors(p);
                for (int i = 0; i < next.Length; i++)
                {
                    ProvinceState other = world.Provinces[next[i]];
                    if (other.Controller == world.PlayerNation || other.Controller == 0) continue;
                    if (other.Owner != other.Controller) continue;
                    holder = other.Controller;
                    return next[i];
                }
            }
            holder = 0;
            return -1;
        }

        [Fact]
        public void AClaimNeedsGroundNextToItAndIsRememberedByTheHolder()
        {
            Simulation simulation = Start();
            WorldState world = simulation.World;
            byte holder;
            int target = NeighbourProvince(simulation, out holder);
            Assert.True(target >= 0);

            byte before = world.Nations[holder].Grievances[world.PlayerNation];
            CommandResult result = simulation.Apply(new SimCommand(CommandType.ClaimProvince, world.PlayerNation,
                world.Tick, 0, target));

            Assert.True(result.Accepted);
            Assert.Equal(world.PlayerNation, world.Provinces[target].ClaimedBy);
            Assert.Equal(world.Tick, world.Provinces[target].ClaimedSince);
            Assert.True(world.Nations[holder].Grievances[world.PlayerNation] > before);

            // a province that does not touch the player is a wish, not a claim
            int far = -1;
            for (int p = 0; p < world.Provinces.Length && far < 0; p++)
            {
                ProvinceState province = world.Provinces[p];
                if (province.Controller == 0 || province.Controller == world.PlayerNation) continue;
                if (province.Owner != province.Controller) continue;
                if (Claims.Borders(simulation, world.PlayerNation, p)) continue;
                far = p;
            }
            Assert.True(far >= 0);
            CommandResult refused = simulation.Apply(new SimCommand(CommandType.ClaimProvince, world.PlayerNation,
                world.Tick, 0, far));
            Assert.False(refused.Accepted);
            Assert.NotEqual(world.PlayerNation, world.Provinces[far].ClaimedBy);
        }

        [Fact]
        public void TakingAClaimedProvinceAngersItsPeopleLessThanTakingAStranger()
        {
            Simulation simulation = Start();
            WorldState world = simulation.World;
            byte holder;
            int claimed = NeighbourProvince(simulation, out holder);
            Assert.True(claimed >= 0);
            simulation.Apply(new SimCommand(CommandType.ClaimProvince, world.PlayerNation, world.Tick, 0, claimed));

            // a second province from the same holder, never claimed
            int plain = -1;
            for (int p = 0; p < world.Provinces.Length && plain < 0; p++)
            {
                ProvinceState province = world.Provinces[p];
                if (province.Controller != holder || province.Owner != holder) continue;
                if (p == claimed) continue;
                plain = p;
            }
            Assert.True(plain >= 0);

            int claimedBefore = world.Provinces[claimed].Unrest;
            int plainBefore = world.Provinces[plain].Unrest;
            CombatSystem.Occupy(simulation, world.Provinces[claimed], world.PlayerNation, holder);
            CombatSystem.Occupy(simulation, world.Provinces[plain], world.PlayerNation, holder);

            int claimedGain = world.Provinces[claimed].Unrest - claimedBefore;
            int plainGain = world.Provinces[plain].Unrest - plainBefore;
            Assert.Equal(Claims.OccupationUnrest, claimedGain);
            Assert.True(plainGain > claimedGain);
        }

        [Fact]
        public void ACeasefireIsCheaperThanPeaceForANationThatIsNotBeaten()
        {
            Simulation simulation = Start();
            WorldState world = simulation.World;
            byte enemy = Tag("LBY");
            simulation.Apply(new SimCommand(CommandType.DeclareWar, world.PlayerNation, world.Tick, enemy));

            // a nation that has spent something on the war but is not losing will not sign a peace and will take a pause
            world.Nations[enemy].WarExhaustion = 35;
            Assert.False(PeaceTerms.WouldAccept(simulation, world.Nations[enemy], world.Nations[world.PlayerNation],
                PeaceTerm.White, 0, -1));
            Assert.True(PeaceTerms.WouldAccept(simulation, world.Nations[enemy], world.Nations[world.PlayerNation],
                PeaceTerm.Truce, 0, -1));
        }

        [Fact]
        public void ACeasefireStopsTheWarAndHoldsUntilItLapses()
        {
            Simulation simulation = Start();
            WorldState world = simulation.World;
            byte enemy = Tag("LBY");
            simulation.Apply(new SimCommand(CommandType.DeclareWar, world.PlayerNation, world.Tick, enemy));
            Assert.True(world.Nations[world.PlayerNation].IsAtWarWith(enemy));

            world.Nations[enemy].WarExhaustion = 35;
            CommandResult truce = simulation.Apply(new SimCommand(CommandType.OfferPeace, world.PlayerNation,
                world.Tick, enemy, -1, -1, (int)PeaceTerm.Truce));
            Assert.True(truce.Accepted);
            Assert.False(world.Nations[world.PlayerNation].IsAtWarWith(enemy));
            Assert.False(world.Nations[enemy].IsAtWarWith(world.PlayerNation));

            Treaty signed = world.FindTreaty(TreatyKind.Truce, world.PlayerNation, enemy);
            Assert.NotNull(signed);
            Assert.True(signed.ExpiryTick > world.Tick);

            // nobody restarts the war while the ceasefire stands
            CommandResult again = simulation.Apply(new SimCommand(CommandType.DeclareWar, world.PlayerNation,
                world.Tick, enemy));
            Assert.False(again.Accepted);

            // once it lapses the war is off the table again, and nothing else changed hands
            simulation.World.Paused = false;
            simulation.AdvanceTo(world.Tick + GameTime.TicksPerDay, false);
            signed.ExpiryTick = world.Tick - 1;
            Assert.False(signed.IsActive(world.Tick));
            CommandResult after = simulation.Apply(new SimCommand(CommandType.DeclareWar, world.PlayerNation,
                world.Tick, enemy));
            Assert.True(after.Accepted, "outcome " + after.Outcome);
        }

        [Fact]
        public void AWarIsDeclaredWithAGoalAndTheScoreCountsTheGroundTaken()
        {
            Simulation simulation = Start();
            WorldState world = simulation.World;
            byte enemy = Tag("LBY");
            simulation.Apply(new SimCommand(CommandType.DeclareWar, world.PlayerNation, world.Tick, enemy, -1, -1, 0,
                (int)WarGoal.Conquest));

            War war = world.FindWar(world.PlayerNation, enemy);
            Assert.NotNull(war);
            Assert.Equal(WarGoal.Conquest, war.Goal);
            Assert.True(war.IsRunning);
            Assert.Equal(0, WarScore.OfAttacker(simulation, war));

            // one province of theirs in your hands moves the score off zero, and the sheet can say how many
            int taken = -1;
            for (int p = 0; p < world.Provinces.Length && taken < 0; p++)
                if (world.Provinces[p].Owner == enemy && world.Provinces[p].Controller == enemy) taken = p;
            Assert.True(taken >= 0);
            CombatSystem.Occupy(simulation, world.Provinces[taken], world.PlayerNation, enemy);

            Assert.Equal(1, WarScore.Held(simulation, war));
            Assert.True(WarScore.OfAttacker(simulation, war) > 0);
            Assert.Contains("محافظة", WarScore.ExplainArabic(simulation, war, world.PlayerNation), StringComparison.Ordinal);
            // a war in its first month says so in words: "0 months" on the screen reads as a broken counter
            Assert.Contains("بدأت الشهر ده", WarScore.ExplainArabic(simulation, war, world.PlayerNation), StringComparison.Ordinal);
        }

        [Fact]
        public void GroundIsGivenUpOnlyWhenTheScoreIsThere()
        {
            Simulation simulation = Start();
            WorldState world = simulation.World;
            byte enemy = Tag("LBY");
            simulation.Apply(new SimCommand(CommandType.DeclareWar, world.PlayerNation, world.Tick, enemy));

            int mine = -1;
            for (int p = 0; p < world.Provinces.Length && mine < 0; p++)
            {
                ProvinceState province = world.Provinces[p];
                if (province.Owner == world.PlayerNation && province.Controller == world.PlayerNation && !province.IsCapital)
                    mine = p;
            }
            Assert.True(mine >= 0);

            CommandResult early = simulation.Apply(new SimCommand(CommandType.OfferPeace, world.PlayerNation,
                world.Tick, enemy, mine, -1, (int)PeaceTerm.CedeProvince));
            Assert.False(early.Accepted);

            // take their ground until the score says the war is won, then the same offer is signed
            War war = world.FindWar(world.PlayerNation, enemy);
            for (int p = 0; p < world.Provinces.Length; p++)
            {
                if (world.Provinces[p].Owner != enemy || world.Provinces[p].Controller != enemy) continue;
                if (WarScore.OfAttacker(simulation, war) >= 60) break;
                CombatSystem.Occupy(simulation, world.Provinces[p], world.PlayerNation, enemy);
            }
            Assert.True(WarScore.OfAttacker(simulation, war) >= WarScore.Demand(simulation, war, PeaceTerm.CedeProvince, mine));

            CommandResult late = simulation.Apply(new SimCommand(CommandType.OfferPeace, world.PlayerNation,
                world.Tick, enemy, mine, -1, (int)PeaceTerm.CedeProvince));
            Assert.True(late.Accepted);
            Assert.False(war.IsRunning);
            // the province the offerer handed over changes hands: it is the enemy's ground now
            Assert.Equal(enemy, world.Provinces[mine].Owner);
        }

        [Fact]
        public void AnOccupiedProvinceWithNoGarrisonThrowsTheOccupierOut()
        {
            Simulation simulation = Start();
            WorldState world = simulation.World;
            byte holder;
            int target = NeighbourProvince(simulation, out holder);
            Assert.True(target >= 0);
            CombatSystem.Occupy(simulation, world.Provinces[target], world.PlayerNation, holder);
            Assert.Equal(world.PlayerNation, world.Provinces[target].Controller);

            for (int day = 0; day < OccupationResistance.RevoltAt / OccupationResistance.DailyRise + 1; day++)
                OccupationResistance.Daily(simulation);

            // nobody was standing in it, so it went back to the nation that owned it
            Assert.Equal(holder, world.Provinces[target].Controller);
            Assert.Equal(0, world.Provinces[target].Resistance);
        }

        [Fact]
        public void AnArmyStandingInAnOccupiedProvinceHoldsItDown()
        {
            Simulation simulation = Start();
            WorldState world = simulation.World;
            byte holder;
            int target = NeighbourProvince(simulation, out holder);
            CombatSystem.Occupy(simulation, world.Provinces[target], world.PlayerNation, holder);

            // one army of the occupier standing in the province is what makes it held rather than raided
            Army garrison = null;
            for (int i = 0; i < world.Armies.Count && garrison == null; i++)
                if (world.Armies[i].Nation == world.PlayerNation) garrison = world.Armies[i];
            Assert.NotNull(garrison);
            garrison.ProvinceId = target;

            for (int day = 0; day < 10; day++) OccupationResistance.Daily(simulation);
            Assert.Equal(world.PlayerNation, world.Provinces[target].Controller);
            Assert.Equal(0, world.Provinces[target].Resistance);
        }

        [Fact]
        public void AClaimedProvinceResistsAtHalfTheRate()
        {
            Simulation simulation = Start();
            WorldState world = simulation.World;
            byte holder;
            int claimed = NeighbourProvince(simulation, out holder);
            simulation.Apply(new SimCommand(CommandType.ClaimProvince, world.PlayerNation, world.Tick, 0, claimed));
            int plain = -1;
            for (int p = 0; p < world.Provinces.Length && plain < 0; p++)
            {
                ProvinceState province = world.Provinces[p];
                if (province.Controller != holder || province.Owner != holder || p == claimed) continue;
                plain = p;
            }
            Assert.True(plain >= 0);
            CombatSystem.Occupy(simulation, world.Provinces[claimed], world.PlayerNation, holder);
            CombatSystem.Occupy(simulation, world.Provinces[plain], world.PlayerNation, holder);

            for (int day = 0; day < 10; day++) OccupationResistance.Daily(simulation);
            Assert.Equal(OccupationResistance.ClaimedRise * 10, world.Provinces[claimed].Resistance);
            Assert.Equal(OccupationResistance.DailyRise * 10, world.Provinces[plain].Resistance);
        }

        [Fact]
        public void AWarAndItsGoalSurviveASaveAndLoad()
        {
            Simulation simulation = Start();
            WorldState world = simulation.World;
            byte enemy = Tag("LBY");
            simulation.Apply(new SimCommand(CommandType.DeclareWar, world.PlayerNation, world.Tick, enemy, -1, -1, 0,
                (int)WarGoal.Tribute));

            byte[] bytes = GrandStrategy.Sim.Persistence.SaveCodec.Write(simulation);
            WorldState loaded = GrandStrategy.Sim.Persistence.SaveCodec.ReadWorld(bytes, Map);
            War war = loaded.FindWar(world.PlayerNation, enemy);
            Assert.NotNull(war);
            Assert.Equal(WarGoal.Tribute, war.Goal);
            Assert.Equal(world.Tick, war.StartTick);
        }

        [Fact]
        public void AClaimSurvivesASaveAndLoad()
        {
            Simulation simulation = Start();
            WorldState world = simulation.World;
            byte holder;
            int target = NeighbourProvince(simulation, out holder);
            simulation.Apply(new SimCommand(CommandType.ClaimProvince, world.PlayerNation, world.Tick, 0, target));

            byte[] bytes = GrandStrategy.Sim.Persistence.SaveCodec.Write(simulation);
            WorldState loaded = GrandStrategy.Sim.Persistence.SaveCodec.ReadWorld(bytes, Map);
            Assert.Equal(world.PlayerNation, loaded.Provinces[target].ClaimedBy);
            Assert.Equal(world.Provinces[target].ClaimedSince, loaded.Provinces[target].ClaimedSince);
        }
    }
}
