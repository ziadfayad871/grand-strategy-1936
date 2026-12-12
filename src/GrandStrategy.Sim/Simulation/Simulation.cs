using System;
using System.Collections.Generic;
using GrandStrategy.Sim.Ai;
using GrandStrategy.Sim.Commands;
using GrandStrategy.Sim.Economy;
using GrandStrategy.Sim.Core;
using GrandStrategy.Sim.Diplomacy;
using GrandStrategy.Sim.Events;
using GrandStrategy.Sim.Map;
using GrandStrategy.Sim.Military;
using GrandStrategy.Sim.Persistence;
using GrandStrategy.Sim.World;

namespace GrandStrategy.Sim.Engine
{
    /// <summary>
    /// The one simulation. The device runs it, the server runs it, and the tests run it, with the same bytes in
    /// and the same bytes out. It never reads a clock: callers tell it how much game time has passed, which is
    /// why an absence of nine hours and a live session produce exactly the same world.
    /// </summary>
    public sealed class Simulation
    {
        public readonly ProvinceMap Map;
        public readonly WorldState World;
        public readonly SimulationConfig Config;
        public readonly SeaRoutes Sea;

        private DeterministicRandom _rng;

        public Simulation(ProvinceMap map, WorldState world, SimulationConfig config)
        {
            Map = map ?? throw new ArgumentNullException(nameof(map));
            World = world ?? throw new ArgumentNullException(nameof(world));
            Config = config ?? throw new ArgumentNullException(nameof(config));
            _rng = new DeterministicRandom(world.RngState == 0 ? world.Seed : world.RngState);
            Sea = new SeaRoutes(map, config.SeaLinkDegrees, config.MaxSeaLinks);
        }

        public DeterministicRandom Rng { get { return _rng; } }

        public static Simulation CreateNew(ProvinceMap map, ulong seed, SimulationConfig config, byte playerNation = 1)
        {
            GrandStrategy.Sim.Core.GameTime.UseEra(map != null ? map.Era : null);
            WorldState world = WorldFactory.Create(map, seed, config, playerNation);
            Simulation simulation = new Simulation(map, world, config);
            SupplySystem.Recalculate(simulation);
            return simulation;
        }

        public byte[] Save() { return SaveCodec.Write(this); }

        public static Simulation Load(byte[] bytes, ProvinceMap map, SimulationConfig config)
        {
            GrandStrategy.Sim.Core.GameTime.UseEra(map != null ? map.Era : null);
            WorldState world = SaveCodec.ReadWorld(bytes, map);
            return new Simulation(map, world, config);
        }

        // ------------------------------------------------------------------ commands

        public CommandResult Apply(SimCommand command)
        {
            int firstEvent = World.Events.Count;
            CommandResult result = ApplyCore(command);
            if (result.Accepted && command.Actor == World.PlayerNation && IsCampaignDecision(command.Type))
                World.Events.Append(new SimEvent(World.Tick, EventType.CampaignDecision, command.Actor,
                    command.TargetNation, command.ProvinceId, command.ArmyId, (int)command.Type, -1, Visibility.For(command.Actor)));
            if (result.Accepted && command.Actor != World.PlayerNation) AutoPaused(firstEvent);
            return result;
        }

        private static bool IsCampaignDecision(CommandType type)
        {
            switch (type)
            {
                case CommandType.SetTaxRate: case CommandType.SetGovernment: case CommandType.AppointMinister:
                case CommandType.ActivateFront: case CommandType.AnswerCard: case CommandType.StartFocus:
                case CommandType.ClaimProvince: case CommandType.SetInterestRate: case CommandType.SetTariff:
                case CommandType.SetSocietySpend: case CommandType.SuppressUnrest: return true;
                default: return false;
            }
        }

        private CommandResult ApplyCore(SimCommand command)
        {
            NationState actor = World.Nation(command.Actor);
            if (actor == null || command.Actor == 0) return new CommandResult(CommandOutcome.RejectedInvalidActor, command);

            switch (command.Type)
            {
                case CommandType.SelectProvince:
                    return Select(command);
                case CommandType.PauseClock:
                    World.Paused = true;
                    World.Events.Append(new SimEvent(World.Tick, EventType.ClockPaused, command.Actor, 0, -1, -1, 0, -1, Visibility.Public));
                    return new CommandResult(CommandOutcome.Accepted, command);
                case CommandType.ResumeClock:
                    World.Paused = false;
                    World.Events.Append(new SimEvent(World.Tick, EventType.ClockResumed, command.Actor, 0, -1, -1, 0, -1, Visibility.Public));
                    return new CommandResult(CommandOutcome.Accepted, command);
                case CommandType.SetSpeed:
                    if (command.Amount < 1 || command.Amount > 5) return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
                    World.Speed = (byte)command.Amount;
                    World.Events.Append(new SimEvent(World.Tick, EventType.SpeedChanged, command.Actor, 0, -1, -1, command.Amount, -1, Visibility.Public));
                    return new CommandResult(CommandOutcome.Accepted, command);
                case CommandType.RecruitArmy:
                    return Recruit(command, actor);
                case CommandType.MoveArmy:
                    return OrderMove(command, actor);
                case CommandType.AddFrontTile:
                case CommandType.ActivateFront:
                case CommandType.ClearFront:
                    return FrontSystem.Edit(this, command, actor);
                case CommandType.StopArmy:
                    return GrandStrategy.Sim.Military.MovementSystem.Stop(this, command, actor.Id);
                case CommandType.SetPace:
                    return GrandStrategy.Sim.Military.MovementSystem.SetPace(this, command, actor.Id);
                case CommandType.SetRoads:
                    return GrandStrategy.Sim.Military.MovementSystem.SetRoads(this, command, actor.Id);
                case CommandType.SuppressUnrest:
                {
                    CommandResult suppressed = GrandStrategy.Sim.Politics.UnrestSystem.Suppress(this, command, actor.Id);
                    if (suppressed.Outcome == CommandOutcome.Accepted)
                        GrandStrategy.Sim.Politics.FactionSystem.OnUnrestSuppressed(actor);
                    return suppressed;
                }
                case CommandType.SplitArmy:
                    return SplitArmy(command, actor);
                case CommandType.MergeArmies:
                    return MergeArmies(command, actor);
                case CommandType.DisbandArmy:
                    return Disband(command, actor);
                case CommandType.FileCourtCase:
                    return GrandStrategy.Sim.Diplomacy.InternationalCourt.File(this, command, actor.Id);
                case CommandType.ImposeSanctions:
                    return GrandStrategy.Sim.Economy.TradeSystem.Impose(this, command, actor.Id);
                case CommandType.LiftSanctions:
                    return GrandStrategy.Sim.Economy.TradeSystem.Lift(this, command, actor.Id);
                case CommandType.SignTradePact:
                    return GrandStrategy.Sim.Economy.TradeSystem.SignPact(this, command, actor.Id);
                case CommandType.BuildMissile:
                    return GrandStrategy.Sim.Military.Missiles.Build(this, command, actor.Id);
                case CommandType.LaunchMissile:
                    return GrandStrategy.Sim.Military.Missiles.Launch(this, command, actor.Id);
                case CommandType.AssignGeneral:
                    return AssignGeneral(command, actor);
                case CommandType.SetStance:
                    return SetStance(command, actor);
                case CommandType.SetTaxRate:
                    if (command.Amount < 0 || command.Amount > 100) return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
                    if (actor.TaxRate != command.Amount)
                        GrandStrategy.Sim.Politics.FactionSystem.OnTaxSet(actor, command.Amount);
                    actor.TaxRate = (byte)command.Amount;
                    return new CommandResult(CommandOutcome.Accepted, command);
                case CommandType.BuildFortification:
                    return BuildFort(command, actor);
                case CommandType.BuildBuilding:
                    return BuildStructure(command, actor);
                case CommandType.ToggleSelectProvince:
                    return ToggleSelection(command, actor);
                case CommandType.ClearSelection:
                    World.SelectedProvinces.Clear();
                    return new CommandResult(CommandOutcome.Accepted, command);
                case CommandType.BatchBuild:
                    return BatchBuild(command, actor);
                case CommandType.FundNuclearProgramme:
                    return FundNuclear(command, actor);
                case CommandType.NuclearStrike:
                    return NuclearStrike(command, actor);
                case CommandType.AcceptSubmission:
                    return AnswerDemand(command, actor, true);
                case CommandType.RefuseSubmission:
                    return AnswerDemand(command, actor, false);
                case CommandType.ApplyCheat:
                    return ApplyCheat(command, actor);
                case CommandType.RefusePeace:
                    return AnswerPeaceOffer(command, actor, false);
                case CommandType.ToggleAutomation:
                    if (command.Amount == 1) actor.AutoBuild = !actor.AutoBuild;
                    else if (command.Amount == 2) actor.AutoArmy = !actor.AutoArmy;
                    else return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
                    return new CommandResult(CommandOutcome.Accepted, command);
                case CommandType.BuyTanks:
                    return BuyEquipment(command, actor, true);
                case CommandType.BuyPlanes:
                    return BuyEquipment(command, actor, false);
                case CommandType.SetGovernment:
                    return SetGovernment(command, actor);
                case CommandType.AppointMinister:
                    return AppointMinister(command, actor);
                case CommandType.DeclareWar:
                {
                    CommandResult war = DiplomacySystem.DeclareWar(this, command, actor);
                    if (war.Outcome == CommandOutcome.Accepted) GrandStrategy.Sim.Politics.FactionSystem.OnWarDeclared(actor);
                    return war;
                }
                case CommandType.ImproveRelations:
                    return DiplomacySystem.ImproveRelations(this, command, actor);
                case CommandType.Propaganda:
                    return DiplomacySystem.Propaganda(this, command, actor);
                case CommandType.OpenEmbassy:
                    return DiplomacySystem.OpenEmbassy(this, command, actor);
                case CommandType.CloseEmbassy:
                    return DiplomacySystem.CloseEmbassy(this, command, actor);
                case CommandType.Mediate:
                    return DiplomacySystem.Mediate(this, command, actor);
                case CommandType.CallElection:
                    return GrandStrategy.Sim.Politics.ElectionSystem.CallEarly(this, command, actor);
                case CommandType.AddressPress:
                    return GrandStrategy.Sim.Politics.PressSystem.Address(this, command, actor);
                case CommandType.MuzzlePress:
                    return GrandStrategy.Sim.Politics.PressSystem.Muzzle(this, command, actor);
                case CommandType.SetInterestRate:
                    return GrandStrategy.Sim.Economy.CentralBank.SetRate(this, command, actor);
                case CommandType.SetTariff:
                    return GrandStrategy.Sim.Economy.Customs.SetTariff(this, command, actor);
                case CommandType.SetProvinceOwner:
                    return GrandStrategy.Sim.World.WorldEditor.SetOwner(this, command, actor);
                case CommandType.SetProvinceStats:
                    return GrandStrategy.Sim.World.WorldEditor.SetStats(this, command, actor);
                case CommandType.SetSocietySpend:
                    return GrandStrategy.Sim.World.Society.SetSpend(this, command, actor);
                case CommandType.GiftCharacter:
                    return GrandStrategy.Sim.Politics.Betrayal.Gift(this, command, actor);
                case CommandType.ConvertFactory:
                    return GrandStrategy.Sim.Economy.Industry.Convert(this, command, actor);
                case CommandType.AnswerCard:
                    return GrandStrategy.Sim.Narrative.DecisionCards.Answer(this, command, actor);
                case CommandType.CyberAttack:
                    return Diplomacy.CyberSystem.Attack(this, command, actor);
                case CommandType.OfferPeace:
                    return DiplomacySystem.OfferPeace(this, command, actor);
                case CommandType.ClaimProvince:
                    return GrandStrategy.Sim.Diplomacy.Claims.Declare(this, command, actor);
                case CommandType.StartFocus:
                    return GrandStrategy.Sim.Politics.FocusSystem.Start(this, command, actor);
                case CommandType.AcceptPeace:
                    if (actor.PendingPeaceFrom != Subjects.NoOverlord) return AnswerPeaceOffer(command, actor, true);
                    return DiplomacySystem.AcceptPeace(this, command, actor);
                case CommandType.ProposeAlliance:
                    return DiplomacySystem.ProposeAlliance(this, command, actor);
                case CommandType.AcceptAlliance:
                    return DiplomacySystem.AcceptAlliance(this, command, actor);
                case CommandType.BreakTreaty:
                    return DiplomacySystem.BreakTreaty(this, command, actor);
                case CommandType.OfferTribute:
                    return DiplomacySystem.OfferTribute(this, command, actor);
                case CommandType.DemandSubmission:
                    return DiplomacySystem.DemandSubmission(this, command, actor);
                case CommandType.InviteAlliance:
                    return DiplomacySystem.InviteToAlliance(this, command, actor);
                case CommandType.AidAlly:
                    return DiplomacySystem.AidAlly(this, command, actor);
                case CommandType.LendToNation:
                    return GrandStrategy.Sim.Economy.DebtSystem.Lend(this, command, actor);
                case CommandType.TakeImfLoan:
                    return GrandStrategy.Sim.Economy.DebtSystem.ImfLoan(this, command, actor);
                case CommandType.BuildBase:
                    return GrandStrategy.Sim.World.BaseSystem.Build(this, command, actor.Id);
                case CommandType.RequestBase:
                    return GrandStrategy.Sim.World.BaseSystem.Request(this, command, actor.Id);
                case CommandType.CloseBase:
                    return GrandStrategy.Sim.World.BaseSystem.Close(this, command, actor.Id);
                case CommandType.BuildFleet:
                    return Military.NavySystem.Build(this, command, actor.Id);
                case CommandType.BuildAirWing:
                    return Military.AirSystem.Build(this, command, actor.Id);
                case CommandType.StartResearch:
                    return Science.ResearchSystem.Start(this, command, actor.Id);
                case CommandType.SetAirMission:
                    return Military.AirSystem.SetMission(this, command, actor.Id);
                case CommandType.DisbandAirWing:
                    return Military.AirSystem.Disband(this, command, actor.Id);
                case CommandType.MoveFleet:
                    return Military.NavySystem.Move(this, command, actor.Id);
                case CommandType.SetFleetMission:
                    return Military.NavySystem.SetMission(this, command, actor.Id);
                case CommandType.DisbandFleet:
                    return Military.NavySystem.Disband(this, command, actor.Id);
                case CommandType.FundRebels:
                    return EspionageSystem.FundRebels(this, command, actor);
                case CommandType.RunSpyMission:
                    return EspionageSystem.RunMission(this, command, actor);
                case CommandType.SetStandingOrders:
                    return SetStandingOrders(command, actor);
                case CommandType.ClaimNation:
                    World.PlayerNation = command.Actor;
                    World.Events.Append(new SimEvent(World.Tick, EventType.NationClaimed, command.Actor, 0, -1, -1, command.Actor, -1, Visibility.Public));
                    return new CommandResult(CommandOutcome.Accepted, command);
                case CommandType.SetScenarioGoal:
                    actor.Goal = new ScenarioGoal((GoalKind)Math.Max(0, Math.Min(255, command.TextId)), command.Amount, -1);
                    return new CommandResult(CommandOutcome.Accepted, command);
                default:
                    return new CommandResult(CommandOutcome.RejectedUnknownType, command);
            }
        }

        /// <summary>Change the form of government: costs treasury, shakes stability, and is refused when the
        /// country cannot pay or already runs that form.</summary>
        private CommandResult SetGovernment(SimCommand command, NationState actor)
        {
            if (!Governments.IsValid(command.Amount))
                return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
            Government wanted = (Government)command.Amount;
            if (actor.Government == wanted)
                return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
            if (actor.Treasury < Governments.ChangeCost)
                return new CommandResult(CommandOutcome.RejectedInsufficientFunds, command);
            actor.Treasury -= Governments.ChangeCost;
            actor.Government = wanted;
            actor.Stability = (byte)Math.Max(0, actor.Stability - Governments.ChangeStabilityHit);
            World.Events.Append(new SimEvent(World.Tick, EventType.GovernmentChanged, actor.Id, 0, -1, -1,
                command.Amount, -1, Visibility.For(actor.Id)));
            return new CommandResult(CommandOutcome.Accepted, command);
        }

        /// <summary>Appoint a new minister to one post: costs treasury and draws a fresh competence and loyalty
        /// from the simulation's own generator, so the same seed still produces the same cabinet.</summary>
        private CommandResult AppointMinister(SimCommand command, NationState actor)
        {
            if (!Ministries.IsValid(command.Amount))
                return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
            if (actor.Treasury < Ministries.AppointCost)
                return new CommandResult(CommandOutcome.RejectedInsufficientFunds, command);
            actor.Treasury -= Ministries.AppointCost;
            actor.Ministers[command.Amount] = new Minister((byte)(20 + Rng.NextUInt() % 75), (byte)(30 + Rng.NextUInt() % 65));
            World.Events.Append(new SimEvent(World.Tick, EventType.MinisterAppointed, actor.Id, 0, -1, -1,
                command.Amount, -1, Visibility.For(actor.Id)));
            return new CommandResult(CommandOutcome.Accepted, command);
        }

        private CommandResult Select(SimCommand command)
        {
            if (command.ProvinceId < 0 || command.ProvinceId >= Map.ProvinceCount)
                return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
            World.SelectedProvince = command.ProvinceId;
            World.Events.Append(new SimEvent(World.Tick, EventType.ProvinceSelected, command.Actor, 0,
                command.ProvinceId, -1, World.Provinces[command.ProvinceId].Controller, -1, Visibility.Player(command.Actor)));
            return new CommandResult(CommandOutcome.Accepted, command);
        }

        /// <summary>What one order costs before it is given: the size he picks sets the bill, and the screen and the
        /// simulation read the same arithmetic, so the quote can never disagree with the charge.</summary>
        public static void RecruitQuote(SimulationConfig config, int strength, out int treasury, out int manpower)
        {
            int size = strength > 0 ? strength : config.StartingArmyStrength;
            if (size > config.MaxRecruitPerOrder) size = config.MaxRecruitPerOrder;
            treasury = size * config.RecruitCostPerThousand;
            manpower = size;
        }

        private CommandResult Recruit(SimCommand command, NationState actor)
        {
            int province = command.ProvinceId >= 0 ? command.ProvinceId : actor.CapitalProvince;
            if (province < 0 || province >= Map.ProvinceCount) return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
            ProvinceState state = World.Provinces[province];
            if (state.Controller != actor.Id) return new CommandResult(CommandOutcome.RejectedNotAllowed, command);
            int strength = Math.Max(1, command.Amount > 0 ? command.Amount : Config.StartingArmyStrength);
            if (strength > Config.MaxRecruitPerOrder) strength = Config.MaxRecruitPerOrder;
            int cost, manpowerCost;
            RecruitQuote(Config, strength, out cost, out manpowerCost);
            if (actor.Treasury < cost || actor.Manpower < manpowerCost)
                return new CommandResult(CommandOutcome.RejectedInsufficientFunds, command);

            actor.Treasury -= cost;
            actor.Manpower -= manpowerCost;
            // the commander he picks is the commander the army gets, and only if it is his and not already leading
            int generalId = -1;
            if (command.TextId > 0)
            {
                bool mine = false;
                for (int g = 0; g < World.Generals.Count; g++)
                    if (World.Generals[g].Id == command.TextId && World.Generals[g].Nation == actor.Id) mine = true;
                bool taken = false;
                for (int a = 0; a < World.Armies.Count; a++)
                    if (World.Armies[a].GeneralId == command.TextId) taken = true;
                if (mine && !taken) generalId = command.TextId;
            }
            Army army = new Army
            {
                Id = World.NextArmyId++,
                Nation = actor.Id,
                ProvinceId = province,
                Strength = strength,
                Morale = 70,
                Supply = state.SupplyLevel,
                Stance = ArmyStance.Defensive,
                MoveTarget = -1,
                GeneralId = generalId,
                Fuel = Army.FuelCapacity,
                CreatedTick = World.Tick
            };
            World.Armies.Add(army);
            actor.ArmyIds.Add(army.Id);
            World.Events.Append(new SimEvent(World.Tick, EventType.ArmyRecruited, actor.Id, 0, province, army.Id, strength, -1, Visibility.Public));
            return new CommandResult(CommandOutcome.Accepted, command, army.Id);
        }

        /// <summary>
        /// Take a share of an army out as its own force in the same province. The map asks for this when a player
        /// wants to leave a garrison behind and march with the rest, and it is the only way to split a unit.
        /// </summary>
        private CommandResult SplitArmy(SimCommand command, NationState actor)
        {
            Army army = World.ArmyById(command.ArmyId);
            if (army == null || army.Nation != actor.Id) return new CommandResult(CommandOutcome.RejectedNoSuchArmy, command);
            int share = command.Amount;
            if (share <= 0 || share >= 100) return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
            int take = army.Strength * share / 100;
            if (take < 1 || army.Strength - take < 1) return new CommandResult(CommandOutcome.RejectedNotAllowed, command);
            ProvinceState province = World.Provinces[army.ProvinceId];
            Army detachment = new Army
            {
                Id = World.NextArmyId++,
                Nation = actor.Id,
                ProvinceId = army.ProvinceId,
                Strength = take,
                Morale = army.Morale,
                Supply = army.Supply,
                Stance = army.Stance,
                MoveTarget = -1,
                GeneralId = -1,
                CreatedTick = World.Tick,
                Tanks = army.Tanks * share / 100,
                Planes = 0
            };
            army.Strength -= take;
            army.Tanks -= detachment.Tanks;
            World.Armies.Add(detachment);
            actor.ArmyIds.Add(detachment.Id);
            World.Events.Append(new SimEvent(World.Tick, EventType.ArmyRecruited, actor.Id, 0, province.Id, detachment.Id, take, -1, Visibility.Public));
            return new CommandResult(CommandOutcome.Accepted, command, detachment.Id);
        }

        private CommandResult OrderMove(SimCommand command, NationState actor)
        {
            Army army = World.ArmyById(command.ArmyId);
            if (army == null || army.Nation != actor.Id) return new CommandResult(CommandOutcome.RejectedNoSuchArmy, command);
            // a general who has refused his orders holds the army where it stands: loyalty is a real cost, not a number
            General refusing = GeneralOf(army);
            if (refusing != null && refusing.Refused)
            {
                World.Events.Append(new SimEvent(World.Tick, EventType.GeneralRefused, actor.Id, 0, army.ProvinceId, army.Id, refusing.Id, -1, Visibility.For(actor.Id)));
                return new CommandResult(CommandOutcome.RejectedNotAllowed, command);
            }
            int target = command.ProvinceId;
            if (target < 0 || target >= Map.ProvinceCount) return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
            if (!MovementSystem.CanReach(this, army.ProvinceId, target))
                return new CommandResult(CommandOutcome.RejectedNotAllowed, command);
            // a sea crossing needs the water: no fleet holding that coast, no landing
            if (!Map.AreAdjacent(army.ProvinceId, target) && !NavySystem.SeaControl(this, target, actor.Id))
                return new CommandResult(CommandOutcome.RejectedNotAllowed, command);
            ProvinceState targetState = World.Provinces[target];
            if (targetState.Controller != actor.Id && !actor.IsAtWarWith(targetState.Controller))
                return new CommandResult(CommandOutcome.RejectedNotAtWar, command);
            army.FrontTile = -1;
            army.MoveTarget = target;
            army.MoveProgress = 0;
            return new CommandResult(CommandOutcome.Accepted, command, army.Id);
        }

        private General GeneralOf(Army army)
        {
            if (army.GeneralId <= 0) return null;
            for (int i = 0; i < World.Generals.Count; i++)
                if (World.Generals[i].Id == army.GeneralId) return World.Generals[i];
            return null;
        }

        private CommandResult MergeArmies(SimCommand command, NationState actor)
        {
            Army first = World.ArmyById(command.ArmyId);
            Army second = World.ArmyById(command.TextId);
            if (first == null || second == null || first.Nation != actor.Id || second.Nation != actor.Id)
                return new CommandResult(CommandOutcome.RejectedNoSuchArmy, command);
            if (first.ProvinceId != second.ProvinceId) return new CommandResult(CommandOutcome.RejectedNotAllowed, command);
            first.Strength += second.Strength;
            first.Morale = (byte)Math.Max(first.Morale, second.Morale);
            World.Armies.Remove(second);
            actor.ArmyIds.Remove(second.Id);
            World.Events.Append(new SimEvent(World.Tick, EventType.ArmyMerged, actor.Id, 0, first.ProvinceId, first.Id, second.Strength, -1, Visibility.Public));
            return new CommandResult(CommandOutcome.Accepted, command, first.Id);
        }

        private CommandResult Disband(SimCommand command, NationState actor)
        {
            Army army = World.ArmyById(command.ArmyId);
            if (army == null || army.Nation != actor.Id) return new CommandResult(CommandOutcome.RejectedNoSuchArmy, command);
            World.Armies.Remove(army);
            actor.ArmyIds.Remove(army.Id);
            actor.Manpower += army.Strength / 2;
            World.Events.Append(new SimEvent(World.Tick, EventType.ArmyDisbanded, actor.Id, 0, army.ProvinceId, army.Id, army.Strength, -1, Visibility.Public));
            return new CommandResult(CommandOutcome.Accepted, command);
        }

        private CommandResult AssignGeneral(SimCommand command, NationState actor)
        {
            Army army = World.ArmyById(command.ArmyId);
            if (army == null || army.Nation != actor.Id) return new CommandResult(CommandOutcome.RejectedNoSuchArmy, command);
            General general = null;
            for (int i = 0; i < World.Generals.Count; i++)
                if (World.Generals[i].Id == command.TextId && World.Generals[i].Nation == actor.Id) { general = World.Generals[i]; break; }
            if (general == null) return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
            army.GeneralId = general.Id;
            World.Events.Append(new SimEvent(World.Tick, EventType.GeneralAppointed, actor.Id, 0, army.ProvinceId, army.Id, general.Id, -1, Visibility.Public));
            return new CommandResult(CommandOutcome.Accepted, command, army.Id);
        }

        private CommandResult SetStance(SimCommand command, NationState actor)
        {
            Army army = World.ArmyById(command.ArmyId);
            if (army == null || army.Nation != actor.Id) return new CommandResult(CommandOutcome.RejectedNoSuchArmy, command);
            army.Stance = (ArmyStance)Math.Max(0, Math.Min(3, command.Amount));
            return new CommandResult(CommandOutcome.Accepted, command, army.Id);
        }

        private CommandResult BuildStructure(SimCommand command, NationState actor)
        {
            int provinceId = command.ProvinceId;
            if (provinceId < 0 || provinceId >= World.Provinces.Length) return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
            ProvinceState province = World.Provinces[provinceId];
            if (province.Controller != actor.Id) return new CommandResult(CommandOutcome.RejectedNotAllowed, command);
            BuildingKind kind = (BuildingKind)command.Amount;
            BuildingSpec spec = Buildings.Of(kind);
            if (spec == null) return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
            if (province.Building != 0 && province.BuildProgress < 100) return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
            if (spec.NeedsCoast && !Map.Provinces[provinceId].IsCoastal) return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
            if (actor.Treasury < spec.Cost) return new CommandResult(CommandOutcome.RejectedInsufficientFunds, command);
            actor.Treasury -= spec.Cost;
            province.Building = (byte)kind;
            province.BuildProgress = 0;
            World.Events.Append(new SimEvent(World.Tick, EventType.BuildingStarted, actor.Id, 0, provinceId, -1, (int)kind, -1, Visibility.Public));
            return new CommandResult(CommandOutcome.Accepted, command);
        }

        /// <summary>Add or drop one province from the multi-selection. Only provinces the actor controls can be
        /// picked, so a batch order can never reach ground it does not hold.</summary>
        private CommandResult ToggleSelection(SimCommand command, NationState actor)
        {
            int provinceId = command.ProvinceId;
            if (provinceId < 0 || provinceId >= World.Provinces.Length)
                return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
            if (World.Provinces[provinceId].Controller != actor.Id)
                return new CommandResult(CommandOutcome.RejectedNotAllowed, command);
            if (!World.SelectedProvinces.Remove(provinceId)) World.SelectedProvinces.Add(provinceId);
            World.SelectedProvinces.Sort();
            return new CommandResult(CommandOutcome.Accepted, command);
        }

        /// <summary>One building order spread over the whole selection. Every province that can take it gets it
        /// and pays for it; the ones that cannot are skipped rather than failing the order, and when not one
        /// province can take it the reason for the first refusal is the answer.</summary>
        private CommandResult BatchBuild(SimCommand command, NationState actor)
        {
            BuildingSpec spec = Buildings.Of((BuildingKind)command.Amount);
            if (spec == null) return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
            if (World.SelectedProvinces.Count == 0) return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
            CommandResult? firstRefusal = null;
            bool any = false;
            for (int i = 0; i < World.SelectedProvinces.Count; i++)
            {
                int provinceId = World.SelectedProvinces[i];
                if (provinceId < 0 || provinceId >= World.Provinces.Length) continue;
                ProvinceState province = World.Provinces[provinceId];
                if (province.Controller != actor.Id) continue;
                if (province.Building != 0 && province.BuildProgress < 100) continue;
                if (spec.NeedsCoast && !Map.Provinces[provinceId].IsCoastal) continue;
                if (actor.Treasury < spec.Cost)
                {
                    if (firstRefusal == null) firstRefusal = new CommandResult(CommandOutcome.RejectedInsufficientFunds, command);
                    continue;
                }
                actor.Treasury -= spec.Cost;
                province.Building = (byte)spec.Kind;
                province.BuildProgress = 0;
                World.Events.Append(new SimEvent(World.Tick, EventType.BuildingStarted, actor.Id, 0, provinceId, -1,
                    (int)spec.Kind, -1, Visibility.Public));
                any = true;
            }
            if (any) return new CommandResult(CommandOutcome.Accepted, command);
            return firstRefusal ?? new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
        }

        /// <summary>The console. Refused outright unless the world was started with cheats enabled, so a straight
        /// campaign cannot be edited by accident.</summary>
        private CommandResult ApplyCheat(SimCommand command, NationState actor)
        {
            if (!World.CheatsEnabled) return new CommandResult(CommandOutcome.RejectedNotAllowed, command);
            int value = command.TextId;
            if (!Cheats.ValueValid(command.Amount, value))
                return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
            switch (command.Amount)
            {
                case Cheats.Money:
                    actor.Treasury = Math.Min(Config.MaxTreasury, actor.Treasury + value);
                    break;
                case Cheats.Manpower:
                    // the console takes men; manpower is kept in thousands
                    actor.Manpower += Math.Max(1, value / 1000);
                    break;
                case Cheats.Stability:
                    actor.Stability = (byte)Math.Max(0, Math.Min(100, value));
                    break;
                case Cheats.FinishBuilds:
                {
                    int left = value;
                    for (int i = 0; i < World.Provinces.Length && left > 0; i++)
                    {
                        ProvinceState province = World.Provinces[i];
                        if (province.Controller != actor.Id) continue;
                        if (province.Building == 0) continue;
                        if (province.BuildProgress >= 100) continue;
                        province.BuildProgress = 100;
                        left--;
                    }
                    break;
                }
                default:
                    return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
            }
            World.Events.Append(new SimEvent(World.Tick, EventType.CheatApplied, actor.Id, 0, -1, -1,
                command.Amount, -1, Visibility.For(actor.Id)));
            return new CommandResult(CommandOutcome.Accepted, command);
        }

        /// <summary>Answer a peace offer that is waiting: accept it and the war ends, refuse it and it is gone.</summary>
        private CommandResult AnswerPeaceOffer(SimCommand command, NationState actor, bool accept)
        {
            if (actor.PendingPeaceFrom == Subjects.NoOverlord)
                return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
            NationState offerer = World.Nation(actor.PendingPeaceFrom);
            actor.PendingPeaceFrom = Subjects.NoOverlord;
            actor.PeaceExpiresTick = 0;
            if (offerer == null || offerer.IsDefeated) return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
            if (accept && actor.IsAtWarWith(offerer.Id))
                GrandStrategy.Sim.Diplomacy.DiplomacySystem.SignPeace(this, actor.Id, offerer.Id);
            else if (!accept)
            {
                offerer.Grievances[actor.Id] = (byte)Math.Min(255, offerer.Grievances[actor.Id] + 30);
                World.Events.Append(new SimEvent(World.Tick, EventType.PeaceRefused, actor.Id, offerer.Id,
                    -1, -1, 0, -1, Visibility.Public));
            }
            else return new CommandResult(CommandOutcome.RejectedNotAtWar, command);
            return new CommandResult(CommandOutcome.Accepted, command);
        }

        /// <summary>Answer a machine nation's demand: submit and keep the country, or refuse and keep the war
        /// with the grievance that comes with it.</summary>
        private CommandResult AnswerDemand(SimCommand command, NationState actor, bool accept)
        {
            if (actor.PendingDemandFrom == Subjects.NoOverlord)
                return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
            NationState demander = World.Nation(actor.PendingDemandFrom);
            actor.PendingDemandFrom = Subjects.NoOverlord;
            actor.DemandExpiresTick = 0;
            if (demander == null || demander.IsDefeated)
                return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
            if (accept)
            {
                actor.Subject = SubjectKind.Vassal;
                actor.Overlord = demander.Id;
                actor.Grievances[demander.Id] = (byte)Math.Min(255, actor.Grievances[demander.Id] + 40);
                if (actor.IsAtWarWith(demander.Id)) GrandStrategy.Sim.Diplomacy.DiplomacySystem.SignPeace(this, actor.Id, demander.Id);
            }
            else
            {
                demander.Grievances[actor.Id] = (byte)Math.Min(255, demander.Grievances[actor.Id] + 60);
                actor.Stability = (byte)Math.Max(0, actor.Stability - 5);
            }
            World.Events.Append(new SimEvent(World.Tick, EventType.SubmissionAnswered, actor.Id, demander.Id, -1, -1,
                accept ? (int)SubjectKind.Vassal : 0, -1, Visibility.Public));
            return new CommandResult(CommandOutcome.Accepted, command);
        }

        /// <summary>Armour or aircraft for one of your armies. Both are bought out of the treasury and need a
        /// military industry somewhere in the country, so a nation with no industry cannot field a modern army.</summary>
        private CommandResult BuyEquipment(SimCommand command, NationState actor, bool tanks)
        {
            Army army = World.ArmyById(command.ArmyId);
            if (army == null || army.Nation != actor.Id)
                return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
            int cost = tanks ? Armament.TankCost : Armament.PlaneCost;
            int max = tanks ? Armament.MaxTanks : Armament.MaxPlanes;
            if ((tanks ? army.Tanks : army.Planes) >= max)
                return new CommandResult(CommandOutcome.RejectedNotAllowed, command);
            if (!Armament.HasMilitaryIndustry(World, actor.Id))
                return new CommandResult(CommandOutcome.RejectedNotAllowed, command);
            if (actor.Treasury < cost)
                return new CommandResult(CommandOutcome.RejectedInsufficientFunds, command);
            actor.Treasury -= cost;
            if (tanks) army.Tanks++; else army.Planes++;
            World.Events.Append(new SimEvent(World.Tick, EventType.EquipmentPurchased, actor.Id, 0, army.ProvinceId, army.Id,
                tanks ? army.Tanks : army.Planes, -1, Visibility.For(actor.Id)));
            return new CommandResult(CommandOutcome.Accepted, command);
        }

        /// <summary>One step of the nuclear programme: paid for, gated behind real industry, and slow.</summary>
        private CommandResult FundNuclear(SimCommand command, NationState actor)
        {
            string reason;
            if (!Nuclear.PrerequisiteMet(World, actor, out reason))
                return new CommandResult(CommandOutcome.RejectedNotAllowed, command);
            if (actor.Treasury < Nuclear.FundCost)
                return new CommandResult(CommandOutcome.RejectedInsufficientFunds, command);
            actor.Treasury -= Nuclear.FundCost;
            int before = actor.NuclearProgress;
            actor.NuclearProgress = (byte)Math.Min(Nuclear.ReadyAt, actor.NuclearProgress + Nuclear.ProgressPerFunding);
            if (before < Nuclear.ReadyAt && actor.NuclearProgress >= Nuclear.ReadyAt)
            {
                actor.HasWarhead = true;
                World.Events.Append(new SimEvent(World.Tick, EventType.NuclearProgrammeFunded, actor.Id, 0, -1, -1,
                    Nuclear.ReadyAt, -1, Visibility.Public));
            }
            else
            {
                World.Events.Append(new SimEvent(World.Tick, EventType.NuclearProgrammeFunded, actor.Id, 0, -1, -1,
                    actor.NuclearProgress, -1, Visibility.For(actor.Id)));
            }
            return new CommandResult(CommandOutcome.Accepted, command);
        }

        /// <summary>A strike on one province: the building goes, the population halves, the ground is poisoned
        /// with unrest, and every other nation remembers who did it.</summary>
        private CommandResult NuclearStrike(SimCommand command, NationState actor)
        {
            int provinceId = command.ProvinceId;
            if (provinceId < 0 || provinceId >= World.Provinces.Length)
                return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
            if (!actor.HasWarhead)
                return new CommandResult(CommandOutcome.RejectedNotAllowed, command);
            ProvinceState province = World.Provinces[provinceId];
            NationState victim = World.Nation(province.Controller);
            if (victim == null || victim.Id == actor.Id)
                return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
            if (!actor.IsAtWarWith(victim.Id))
                return new CommandResult(CommandOutcome.RejectedNotAtWar, command);

            actor.HasWarhead = false;
            actor.NuclearProgress = 0;
            province.Building = 0;
            province.BuildProgress = 0;
            province.Fortification = 0;
            province.Population = Math.Max(1, province.Population / 2);
            province.Unrest = (byte)Math.Min(100, province.Unrest + 50);
            victim.Grievances[actor.Id] = 255;
            victim.Stability = (byte)Math.Max(0, victim.Stability - 20);
            for (int i = 1; i < World.Nations.Length; i++)
            {
                NationState other = World.Nations[i];
                if (other.Id == actor.Id) continue;
                other.Grievances[actor.Id] = (byte)Math.Min(255, other.Grievances[actor.Id] + 60);
            }
            World.Events.Append(new SimEvent(World.Tick, EventType.NuclearStrike, actor.Id, victim.Id, provinceId, -1,
                province.Population, -1, Visibility.Public));
            return new CommandResult(CommandOutcome.Accepted, command);
        }

        private CommandResult BuildFort(SimCommand command, NationState actor)
        {
            const int cost = 30;
            if (command.ProvinceId < 0 || command.ProvinceId >= Map.ProvinceCount) return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
            ProvinceState province = World.Provinces[command.ProvinceId];
            if (province.Controller != actor.Id) return new CommandResult(CommandOutcome.RejectedNotAllowed, command);
            if (province.Fortification >= 10) return new CommandResult(CommandOutcome.RejectedNotAllowed, command);
            if (actor.Treasury < cost) return new CommandResult(CommandOutcome.RejectedInsufficientFunds, command);
            actor.Treasury -= cost;
            province.Fortification++;
            World.Events.Append(new SimEvent(World.Tick, EventType.FortificationBuilt, actor.Id, 0, province.Id, -1, province.Fortification, -1, Visibility.Public));
            return new CommandResult(CommandOutcome.Accepted, command);
        }

        private CommandResult SetStandingOrders(SimCommand command, NationState actor)
        {
            actor.Standing.AttackWhenStronger = (command.Amount & 1) != 0;
            actor.Standing.RecruitWhenRich = (command.Amount & 2) != 0;
            actor.Standing.Defend = (command.Amount & 4) != 0;
            actor.Standing.AggressionOverride = (byte)((command.Amount >> 8) & 0xFF);
            World.Events.Append(new SimEvent(World.Tick, EventType.StandingOrdersUpdated, actor.Id, 0, -1, -1, command.Amount, -1, Visibility.For(actor.Id)));
            return new CommandResult(CommandOutcome.Accepted, command);
        }

        // ------------------------------------------------------------------ the clock

        /// <summary>
        /// Advance game time to targetTick. Returns the number of ticks actually simulated, which is short of
        /// the target when an important event auto-paused the clock for the player.
        /// </summary>
        public int AdvanceTo(long targetTick, bool respectAutoPause = true)
        {
            int simulated = 0;
            while (World.Tick < targetTick)
            {
                if (respectAutoPause && World.Paused) break;
                int before = World.Events.Count;
                AdvanceOneTick();
                simulated++;
                if (respectAutoPause && AutoPaused(before)) break;
            }
            return simulated;
        }

        private bool AutoPaused(int firstEventOfTick)
        {
            for (int i = firstEventOfTick; i < World.Events.Count; i++)
            {
                SimEvent evt = World.Events[i];
                if (!evt.Visibility.IsVisibleTo(World.PlayerNation)) continue;
                switch (evt.Type)
                {
                    case EventType.WarDeclared:
                        if (evt.Target == World.PlayerNation) { World.Paused = true; return true; }
                        break;
                    case EventType.ProvinceOccupied:
                    case EventType.NationDefeated:
                    case EventType.Coup:
                        if (evt.Target == World.PlayerNation) { World.Paused = true; return true; }
                        break;
                }
            }
            return false;
        }

        /// <summary>Per-system timings for the perf probe: which part of a tick costs the player's frame.</summary>
        public static bool Profiling;
        public static readonly double[] ProfileMs = new double[17];
        public static readonly string[] ProfileNames =
        {
            "movement", "navy", "air", "combat", "supply", "ai", "economy", "research",
            "diplomacy", "press", "bank", "customs", "resources", "society", "betrayal", "politics", "factions"
        };

        private static void Profiled(int slot, Action work)
        {
            if (!Profiling) { work(); return; }
            long start = System.Diagnostics.Stopwatch.GetTimestamp();
            work();
            ProfileMs[slot] += (System.Diagnostics.Stopwatch.GetTimestamp() - start) * 1000.0 /
                               System.Diagnostics.Stopwatch.Frequency;
        }

        public void AdvanceOneTick()
        {
            World.Tick++;
            Profiled(0, delegate { MovementSystem.Tick(this); });
            if (World.Tick % GrandStrategy.Sim.Core.GameTime.TicksPerDay == 0) FrontSystem.Tick(this);
            Profiled(1, delegate { NavySystem.Tick(this); });
            Profiled(2, delegate { AirSystem.Tick(this); });
            Profiled(3, delegate { CombatSystem.Tick(this); });
            if (World.Tick % Config.SupplyRecalcTicks == 0) Profiled(4, delegate { SupplySystem.Recalculate(this); });
            if (World.Tick % Config.AiDecisionTicks == 0) Profiled(5, delegate { UtilityBrain.RunAll(this); });
            if (World.Tick % Config.EconomyTicks == 0) Profiled(6, delegate { EconomySystem.Monthly(this); });
            if (World.Tick % Config.EconomyTicks == 0) Profiled(7, delegate { Science.ResearchSystem.Monthly(this); });
            if (World.Tick % Config.EconomyTicks == 0) Profiled(8, delegate { Diplomacy.DiplomacySystem.MonthlyDrift(this); });
            if (World.Tick % Config.EconomyTicks == 0) Profiled(9, delegate { Politics.PressSystem.Monthly(World); });
            if (World.Tick % Config.EconomyTicks == 0) Profiled(10, delegate { Economy.CentralBank.Monthly(World); });
            if (World.Tick % Config.EconomyTicks == 0) Profiled(11, delegate { Economy.Customs.Monthly(World, Map); });
            if (World.Tick % Config.EconomyTicks == 0) Profiled(12, delegate { Economy.Resources.Monthly(this); });
            if (World.Tick % Config.EconomyTicks == 0) Profiled(13, delegate { GrandStrategy.Sim.World.Society.Monthly(this); });
            if (World.Tick % Config.EconomyTicks == 0) Profiled(14, delegate { Politics.Betrayal.Monthly(this); });
            if (World.Tick % Config.EconomyTicks == 0) GrandStrategy.Sim.Diplomacy.AllyBetrayal.Monthly(this);
            if (World.Tick % Config.EconomyTicks == 0) Politics.FocusSystem.Monthly(this);
            // the four factions get their month before the country's stability is read anywhere else
            if (World.Tick % Config.EconomyTicks == 0) Profiled(16, delegate { Politics.FactionSystem.Tick(this); });
            if (World.Tick % Config.EconomyTicks == 0)
            {
                Narrative.DecisionCards.Monthly(this);
                Narrative.PeopleMemory.Monthly(this);
            }
            if (World.Tick % Config.SituationCheckTicks == 0) SituationSystem.Check(this);
            Profiled(15, delegate
            {
                PoliticsSystem.Tick(this);
                GrandStrategy.Sim.Politics.UnrestSystem.Daily(this);
                GrandStrategy.Sim.Military.OccupationResistance.Daily(this);
                // elections are checked every tick so a term never runs long by a day
                for (int e = 1; e < World.Nations.Length; e++)
                    GrandStrategy.Sim.Politics.ElectionSystem.Step(this, World.Nations[e]);
            });
            World.RngState = _rng.State;
        }
    }
}
