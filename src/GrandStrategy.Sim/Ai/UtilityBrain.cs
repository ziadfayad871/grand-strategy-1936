using System;
using System.Collections.Generic;
using GrandStrategy.Sim.Commands;
using GrandStrategy.Sim.Diplomacy;
using GrandStrategy.Sim.Events;
using GrandStrategy.Sim.Military;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.World;

namespace GrandStrategy.Sim.Ai
{
    /// <summary>
    /// The whole AI. Each nation scores every legal action from world state and its four weights, then takes the
    /// best one. There is no if/else script that decides "attack Egypt": the numbers decide, and the record of
    /// the numbers is what the player is shown when they ask why.
    /// </summary>
    public static class UtilityBrain
    {
        private sealed class Candidate
        {
            public ActionType Action;
            public byte TargetNation;
            public int TargetProvince = -1;
            public int ArmyId = -1;
            public double Score;
            public List<ScoreContribution> Factors = new List<ScoreContribution>(6);
        }

        /// <summary>What one AI pass needs and should not recompute: the army total of every nation and the strength
        /// near a province. Scoring asked for both for every candidate province of every nation, and each answer
        /// walked the whole army list.</summary>
        /// <summary>Diagnostic split of the last pass, in milliseconds: build, attack scoring, the other scores,
        /// record and execute. Only the perf probe reads it.</summary>
        public static readonly double[] PhaseMs = new double[4];
        public static int PhaseCalls;

        private sealed class RunContext
        {
            public double[] Total = new double[256];
            public int[] Controlled = new int[256];
            public readonly Dictionary<int, double> Near = new Dictionary<int, double>();
        }

        public static void RunAll(Simulation simulation)
        {
            WorldState world = simulation.World;
            RunContext context = new RunContext();
            for (int a = 0; a < world.Armies.Count; a++)
            {
                Army army = world.Armies[a];
                context.Total[army.Nation] += army.Strength;
            }
            for (int p = 0; p < world.Provinces.Length; p++)
            {
                byte holder = world.Provinces[p].Controller;
                if (holder != 0) context.Controlled[holder]++;
            }
            long a0 = System.Diagnostics.Stopwatch.GetTimestamp();
            Dictionary<byte, List<int>> borders = BuildBorders(simulation);
            PhaseMs[3] += (System.Diagnostics.Stopwatch.GetTimestamp() - a0) * 1000.0 / System.Diagnostics.Stopwatch.Frequency;
            for (int i = 1; i < world.Nations.Length; i++)
            {
                NationState nation = world.Nations[i];
                if (nation.IsDefeated) continue;
                if (nation.Id == world.PlayerNation) continue;
                if (nation.IsHumanControlled && !nation.IsAway) continue;
                Decide(simulation, nation, borders, context);
            }
        }

        private static Dictionary<byte, List<int>> BuildBorders(Simulation simulation)
        {
            WorldState world = simulation.World;
            Dictionary<byte, List<int>> result = new Dictionary<byte, List<int>>();
            for (int p = 0; p < world.Provinces.Length; p++)
            {
                ProvinceState province = world.Provinces[p];
                byte owner = province.Controller;
                if (owner == 0) continue;
                int neighbourCount = simulation.Map.NeighborCount(p);
                bool border = false;
                for (int k = 0; k < neighbourCount; k++)
                {
                    if (world.Provinces[simulation.Map.NeighborAt(p, k)].Controller != owner) { border = true; break; }
                }
                if (!border) continue;
                List<int> list;
                if (!result.TryGetValue(owner, out list)) { list = new List<int>(); result[owner] = list; }
                list.Add(p);
            }
            return result;
        }

        private static void Decide(Simulation simulation, NationState nation, Dictionary<byte, List<int>> borders, RunContext context)
        {
            long a0 = System.Diagnostics.Stopwatch.GetTimestamp();
            WorldState world = simulation.World;
            List<Candidate> candidates = new List<Candidate>(16);

            List<int> border = null;
            if (!borders.TryGetValue(nation.Id, out border)) border = new List<int>();
            // The ground worth attacking is across the border, not the nation's own border provinces. Scoring only
            // its own provinces meant a nation at war scored no attack at all unless an enemy had already walked
            // into it, so wars were declared and never fought.
            long a1 = System.Diagnostics.Stopwatch.GetTimestamp();
            int sample = Math.Min(simulation.Config.BorderProvinceSample, border.Count);
            HashSet<int> considered = new HashSet<int>();
            for (int s = 0; s < sample; s++)
            {
                int index = sample == 0 ? 0 : (int)((long)s * border.Count / sample);
                int[] neighbours = simulation.Map.Neighbors(border[index]);
                for (int k = 0; k < neighbours.Length; k++)
                {
                    int target = neighbours[k];
                    if (world.Provinces[target].Controller == nation.Id) continue;
                    if (!considered.Add(target)) continue;
                    Candidate attack = ScoreAttack(simulation, nation, target, context);
                    if (attack != null) candidates.Add(attack);
                }
            }

            long a2 = System.Diagnostics.Stopwatch.GetTimestamp();
            candidates.Add(ScoreRecruit(simulation, nation, context));
            candidates.Add(ScoreFortify(simulation, nation, border));
            candidates.Add(ScoreEquipment(simulation, nation));
            candidates.Add(ScoreNuclear(simulation, nation));
            Candidate peace = ScorePeace(simulation, nation, context);
            if (peace != null) candidates.Add(peace);
            Candidate alliance = ScoreAlliance(simulation, nation, border, context);
            if (alliance != null) candidates.Add(alliance);
            Candidate rebels = ScoreRebels(simulation, nation, border);
            if (rebels != null) candidates.Add(rebels);
            Candidate spy = ScoreSpy(simulation, nation, border, context);
            if (spy != null) candidates.Add(spy);
            Candidate build = ScoreBuild(simulation, nation);
            Candidate declare = ScoreDeclareWar(simulation, nation, border, context);
            if (declare != null) candidates.Add(declare);
            Candidate march = ScoreMarch(simulation, nation, border);
            if (march != null) candidates.Add(march);
            if (build != null) candidates.Add(build);
            candidates.Add(ScoreTax(simulation, nation));
            Candidate relief = ScoreTaxRelief(nation);
            if (relief != null) candidates.Add(relief);
            candidates.Add(new Candidate { Action = ActionType.Idle, Score = 0.0, TargetProvince = -1 });

            Candidate best = candidates[0];
            for (int i = 1; i < candidates.Count; i++)
            {
                Candidate candidate = candidates[i];
                if (candidate.Score > best.Score + 1e-9) { best = candidate; continue; }
                if (Math.Abs(candidate.Score - best.Score) <= 1e-9)
                {
                    if (candidate.Action < best.Action) { best = candidate; continue; }
                    if (candidate.Action == best.Action && candidate.TargetProvince < best.TargetProvince) best = candidate;
                }
            }

            DecisionRecord record = new DecisionRecord
            {
                Tick = world.Tick,
                Nation = nation.Id,
                Action = best.Action,
                TargetNation = best.TargetNation,
                TargetProvince = best.TargetProvince,
                Score = best.Score,
                WeightAggression = nation.Weights.Aggression,
                WeightCaution = nation.Weights.Caution,
                WeightTrade = nation.Weights.Trade,
                WeightRevenge = nation.Weights.Revenge,
                Factors = best.Factors.ToArray(),
                Chosen = true
            };
            List<ScoredAlternative> alternatives = new List<ScoredAlternative>(candidates.Count);
            for (int i = 0; i < candidates.Count; i++)
                alternatives.Add(new ScoredAlternative(candidates[i].Action, candidates[i].TargetNation, candidates[i].TargetProvince, candidates[i].Score));
            record.Alternatives = alternatives.ToArray();
            world.Decisions.Add(record);

            Execute(simulation, nation, best, record);
            long a3 = System.Diagnostics.Stopwatch.GetTimestamp();
            double ms = 1000.0 / System.Diagnostics.Stopwatch.Frequency;
            PhaseMs[0] += (a1 - a0) * ms;
            PhaseMs[1] += (a2 - a1) * ms;
            PhaseMs[2] += (a3 - a2) * ms;
            PhaseCalls++;
        }

        // ------------------------------------------------------------------ scoring

        private static Candidate ScoreAttack(Simulation simulation, NationState nation, int provinceId, RunContext context)
        {
            WorldState world = simulation.World;
            ProvinceState province = world.Provinces[provinceId];
            byte ownerId = province.Controller;
            if (ownerId == 0 || ownerId == nation.Id) return null;
            NationState owner = world.Nation(ownerId);
            if (owner == null) return null;

            double ourStrength = StrengthNearCached(simulation, nation.Id, provinceId, context);
            double theirStrength = StrengthNearCached(simulation, ownerId, provinceId, context) + province.Population / 200.0 + province.Fortification * 1.5;
            double forceBalance = (ourStrength - theirStrength) / Math.Max(1.0, theirStrength);
            if (forceBalance < -1) forceBalance = -1;
            if (forceBalance > 2) forceBalance = 2;
            double wealth = Math.Min(3.0, province.Wealth / 20.0);
            double noAlly = owner.Allies.Count == 0 ? 1.0 : 0.0;
            double borderPressure = 1.0;
            double revenge = Math.Min(2.0, nation.Grievances[ownerId] / 60.0);
            double risk = 0.2 + province.Fortification * 0.1 + (1.0 - province.SupplyLevel / 100.0);
            double coalitionRisk = CoalitionRisk(context.Controlled[nation.Id]);

            double aggression = nation.Weights.Aggression;
            double caution = nation.Weights.Caution;
            double revengeWeight = nation.Weights.Revenge;

            Candidate candidate = new Candidate { Action = ActionType.AttackProvince, TargetNation = ownerId, TargetProvince = provinceId };
            double points = 0;
            Add(candidate, ScoreFactor.ForceBalance, forceBalance, aggression * 6, ref points);
            Add(candidate, ScoreFactor.ProvinceWealth, wealth, aggression * 2, ref points);
            Add(candidate, ScoreFactor.NoAlly, noAlly, aggression * 2, ref points);
            Add(candidate, ScoreFactor.BorderPressure, borderPressure, aggression * 1, ref points);
            Add(candidate, ScoreFactor.Revenge, revenge, revengeWeight * 5, ref points);
            Add(candidate, ScoreFactor.Caution, risk, -caution * 4, ref points);
            Add(candidate, ScoreFactor.CoalitionRisk, coalitionRisk, -caution * 3, ref points);
            Add(candidate, ScoreFactor.SupplyRisk, 1.0 - province.SupplyLevel / 100.0, -caution * 2, ref points);
            // a war is picked against an enemy it can plausibly beat: the whole enemy army counts, not just what
            // stands in the province being attacked
            double odds = context.Total[nation.Id] / Math.Max(1.0, context.Total[ownerId]);
            if (odds < 1.0) Add(candidate, ScoreFactor.Caution, 1.0 - odds, -caution * 8, ref points);
            candidate.Score = points;
            return candidate;
        }

        private static Candidate ScoreRecruit(Simulation simulation, NationState nation, RunContext context)
        {
            WorldState world = simulation.World;
            Candidate candidate = new Candidate { Action = ActionType.RecruitArmy };
            double points = 0;
            double need = nation.AtWarWith.Count > 0 ? 1.0 : 0.45;
            // A nation that already fields as many armies as its ground needs does not keep recruiting forever:
            // without this the army bonus outbids every attack and the war never moves.
            int wanted = Math.Max(2, context.Controlled[nation.Id] / 6);
            if (CountArmies(world, nation.Id) >= wanted) need *= 0.2;
            double affordability = Math.Min(2.0, nation.Treasury / 60.0);
            double manpower = Math.Min(1.0, nation.Manpower / 40.0);
            Add(candidate, ScoreFactor.Manpower, manpower, nation.Weights.Aggression * 4, ref points);
            Add(candidate, ScoreFactor.Treasury, affordability, nation.Weights.Caution * 2, ref points);
            Add(candidate, ScoreFactor.WarExhaustion, need, nation.Weights.Aggression * 3, ref points);
            Add(candidate, ScoreFactor.Caution, 1.0 - manpower, -nation.Weights.Caution * 2, ref points);
            candidate.Score = points - 1.0;
            return candidate;
        }

        /// <summary>Every man this nation has under arms, anywhere.</summary>
        public static double TotalStrength(WorldState world, byte nation)
        {
            double total = 0;
            for (int i = 0; i < world.Armies.Count; i++)
                if (world.Armies[i].Nation == nation) total += world.Armies[i].Strength;
            return total;
        }

        private static int CountArmies(WorldState world, byte nation)
        {
            int count = 0;
            for (int i = 0; i < world.Armies.Count; i++) if (world.Armies[i].Nation == nation) count++;
            return count;
        }

        /// <summary>The score the machine gives buying equipment right now: below zero means it will not.</summary>
        public static double EquipmentScore(Simulation simulation, NationState nation)
        {
            return ScoreEquipment(simulation, nation).Score;
        }

        /// <summary>The score the machine gives funding the nuclear programme right now.</summary>
        public static double NuclearScore(Simulation simulation, NationState nation)
        {
            return ScoreNuclear(simulation, nation).Score;
        }

        /// <summary>Armour and aircraft for a nation that already has the industry to buy them.</summary>
        private static Candidate ScoreEquipment(Simulation simulation, NationState nation)
        {
            WorldState world = simulation.World;
            if (!Armament.HasMilitaryIndustry(world, nation.Id)) return new Candidate { Action = ActionType.BuyEquipment, Score = -50 };
            Army army = StrongestArmy(simulation, nation.Id);
            if (army == null) return new Candidate { Action = ActionType.BuyEquipment, Score = -50 };
            if (army.Tanks >= Armament.MaxTanks && army.Planes >= Armament.MaxPlanes)
                return new Candidate { Action = ActionType.BuyEquipment, Score = -50 };
            // it needs money left over after the army is paid for, not just the price of one tank
            if (nation.Treasury < Armament.TankCost + 80)
                return new Candidate { Action = ActionType.BuyEquipment, Score = -50 };
            Candidate candidate = new Candidate { Action = ActionType.BuyEquipment, TargetProvince = army.ProvinceId };
            double points = 0;
            double atWar = nation.AtWarWith.Count > 0 ? 1.0 : 0.4;
            double affordable = Math.Min(1.5, nation.Treasury / (double)Armament.PlaneCost);
            Add(candidate, ScoreFactor.Manpower, atWar, nation.Weights.Aggression * 3, ref points);
            Add(candidate, ScoreFactor.Treasury, affordable, nation.Weights.Caution * 2, ref points);
            candidate.Score = points + 4.0;
            return candidate;
        }

        /// <summary>The nuclear programme, only for a nation that already has the industry and the money behind
        /// it: it is the most expensive thing in the game and the machine treats it that way.</summary>
        private static Candidate ScoreNuclear(Simulation simulation, NationState nation)
        {
            WorldState world = simulation.World;
            string reason;
            if (!Nuclear.PrerequisiteMet(world, nation, out reason))
                return new Candidate { Action = ActionType.FundNuclear, Score = -50 };
            if (nation.Treasury < Nuclear.FundCost * 12)
                return new Candidate { Action = ActionType.FundNuclear, Score = -50 };
            Candidate candidate = new Candidate { Action = ActionType.FundNuclear, TargetProvince = nation.CapitalProvince };
            double points = 0;
            Add(candidate, ScoreFactor.Treasury, Math.Min(2.0, nation.Treasury / 400.0), nation.Weights.Aggression * 2, ref points);
            candidate.Score = points + 1.0;
            return candidate;
        }

        private static Candidate ScoreFortify(Simulation simulation, NationState nation, List<int> border)
        {
            WorldState world = simulation.World;
            int target = nation.CapitalProvince;
            if (border != null && border.Count > 0) target = border[0];
            if (target < 0 || target >= world.Provinces.Length) return new Candidate { Action = ActionType.BuildFortification, Score = -50 };
            ProvinceState province = world.Provinces[target];
            Candidate candidate = new Candidate { Action = ActionType.BuildFortification, TargetProvince = target };
            double points = 0;
            Add(candidate, ScoreFactor.Fortification, province.Fortification, -nation.Weights.Caution * 2, ref points);
            Add(candidate, ScoreFactor.Treasury, Math.Min(2.0, nation.Treasury / 60.0), nation.Weights.Caution * 2, ref points);
            candidate.Score = points - 2.0;
            return candidate;
        }

        /// <summary>
        /// Building something. A nation that never invests just piles up money and sends men at a border, which is
        /// what the other countries looked like from the map: a treasury nobody spent. The province chosen is the
        /// crowded one of ours with nothing on it yet.
        /// </summary>
        private static int CostOf(GrandStrategy.Sim.Economy.BuildingKind kind)
        {
            GrandStrategy.Sim.Economy.BuildingSpec spec = GrandStrategy.Sim.Economy.Buildings.Of(kind);
            return spec != null ? spec.Cost : 999;
        }

        private static Candidate ScoreBuild(Simulation simulation, NationState nation)
        {
            WorldState world = simulation.World;
            int target = -1;
            int bestPopulation = 0;
            for (int p = 0; p < world.Provinces.Length; p++)
            {
                ProvinceState province = world.Provinces[p];
                if (province.Controller != nation.Id) continue;
                if (province.Building != 0 || province.BuildProgress > 0) continue;
                if (province.Population < 150) continue;
                if (province.Population <= bestPopulation) continue;
                bestPopulation = province.Population;
                target = p;
            }
            if (target < 0) return null;
            int cost = nation.Treasury >= 130 ? CostOf(GrandStrategy.Sim.Economy.BuildingKind.CivilianFactory)
                                              : CostOf(GrandStrategy.Sim.Economy.BuildingKind.Farm);
            // the army comes first: a nation with no money to fight does not start a factory
            if (nation.Treasury < cost + 60) return null;
            Candidate candidate = new Candidate { Action = ActionType.BuildBuilding, TargetProvince = target };
            double points = 0;
            Add(candidate, ScoreFactor.Treasury, Math.Min(2.0, nation.Treasury / 300.0), nation.Weights.Trade * 8, ref points);
            Add(candidate, ScoreFactor.Aggression, 1.0, -nation.Weights.Aggression * 2, ref points);
            // a war outranks a factory: a nation that builds while the enemy sits on its border loses the border
            bool atWar = nation.AtWarWith != null && nation.AtWarWith.Count > 0;
            candidate.Score = (points + 2.5) * (atWar ? 0.35 : 1.0);
            return candidate;
        }

        /// <summary>
        /// Going to war on purpose. Nothing in the action set could start one, so the other countries only ever walked
        /// into empty ground and never fought a real neighbour. The target is the weaker one across the border that is
        /// not a friend, and the step has to be worth it clearly before a nation takes it.
        /// </summary>
        private static Candidate ScoreDeclareWar(Simulation simulation, NationState nation, List<int> border, RunContext context)
        {
            WorldState world = simulation.World;
            if (border == null || border.Count == 0) return null;
            if (nation.AtWarWith.Count >= 2) return null;          // one war at a time is enough
            if (nation.Overlord != Subjects.NoOverlord) return null; // a subject does not declare wars
            byte target = 0;
            double bestRatio = 0;
            for (int b = 0; b < border.Count; b++)
            {
                int[] neighbours = simulation.Map.Neighbors(border[b]);
                for (int k = 0; k < neighbours.Length; k++)
                {
                    ProvinceState province = world.Provinces[neighbours[k]];
                    byte owner = province.Controller != 0 ? province.Controller : province.Owner;
                    if (owner == 0 || owner == nation.Id) continue;
                    if (nation.IsAtWarWith(owner)) continue;
                    if (nation.IsAlliedWith(owner)) continue;
                    Alliance bloc = world.AllianceOf(nation.Id);
                    if (bloc != null && bloc.Contains(owner)) continue;
                    double ratio = (double)context.Controlled[nation.Id] / Math.Max(1, context.Controlled[owner]);
                    if (ratio < 1.2) continue;
                    if (ratio <= bestRatio) continue;
                    bestRatio = ratio;
                    target = owner;
                }
            }
            if (target == 0) return null;
            Candidate candidate = new Candidate { Action = ActionType.DeclareWar, TargetNation = target };
            double points = 0;
            Add(candidate, ScoreFactor.Aggression, Math.Min(2.0, bestRatio - 1.0), nation.Weights.Aggression * 7, ref points);
            Add(candidate, ScoreFactor.WarExhaustion, nation.WarExhaustion / 100.0, -nation.Weights.Caution * 8, ref points);
            candidate.Score = points - 2.5;
            return candidate;
        }

        /// <summary>
        /// Marching the army to the front. Without this a nation only ever attacks with an army that happens to stand
        /// next to an enemy, so a war it declared sat still: the men were somewhere in the middle of the country and
        /// nothing told them to go. The target is our own border province that touches the enemy.
        /// </summary>
        private static bool CanStrikeFrom(Simulation simulation, NationState nation, int provinceId)
        {
            if (provinceId < 0) return false;
            int[] neighbours = simulation.Map.Neighbors(provinceId);
            for (int k = 0; k < neighbours.Length; k++)
            {
                byte held = simulation.World.Provinces[neighbours[k]].Controller;
                if (held == 0 || held == nation.Id) continue;
                if (nation.IsAtWarWith(held)) return true;
            }
            return false;
        }

        private static Candidate ScoreMarch(Simulation simulation, NationState nation, List<int> border)
        {
            WorldState world = simulation.World;
            if (nation.AtWarWith.Count == 0) return null;
            if (border == null || border.Count == 0) return null;

            // the front: one of our provinces that touches ground held by someone we are fighting
            int front = -1;
            for (int b = 0; b < border.Count && front < 0; b++)
            {
                int[] neighbours = simulation.Map.Neighbors(border[b]);
                for (int k = 0; k < neighbours.Length; k++)
                {
                    byte held = world.Provinces[neighbours[k]].Controller;
                    if (held == 0 || held == nation.Id) continue;
                    if (!nation.IsAtWarWith(held)) continue;
                    front = border[b];
                    break;
                }
            }
            if (front < 0) return null;

            // march with the army that cannot fight where it stands. An army already touching an enemy province
            // attacks; ordering it to walk away from the enemy it is next to is how ground stops changing hands.
            Army strongest = null;
            for (int i = 0; i < world.Armies.Count; i++)
            {
                Army army = world.Armies[i];
                if (army.Nation != nation.Id || army.Strength <= 0) continue;
                if (CanStrikeFrom(simulation, nation, army.ProvinceId)) continue;
                if (strongest == null || army.Strength > strongest.Strength) strongest = army;
            }
            if (strongest == null) return null;
            if (strongest.ProvinceId == front) return null;     // standing on the front line with nothing in reach
            Candidate candidate = new Candidate { Action = ActionType.MoveArmy, TargetProvince = front };
            double points = 0;
            Add(candidate, ScoreFactor.Aggression, 1.0, nation.Weights.Aggression * 6, ref points);
            Add(candidate, ScoreFactor.WarExhaustion, nation.WarExhaustion / 100.0, -nation.Weights.Caution * 4, ref points);
            candidate.Score = points + 2.0;
            candidate.ArmyId = strongest.Id;
            return candidate;
        }

        private static Candidate ScorePeace(Simulation simulation, NationState nation, RunContext context)
        {
            WorldState world = simulation.World;
            if (nation.AtWarWith.Count == 0) return null;
            byte enemy = nation.AtWarWith[0];
            Candidate candidate = new Candidate { Action = ActionType.OfferPeace, TargetNation = enemy };
            double points = 0;
            Add(candidate, ScoreFactor.WarExhaustion, nation.WarExhaustion / 100.0, nation.Weights.Caution * 8, ref points);
            double ratio = (double)context.Controlled[nation.Id] / Math.Max(1, context.Controlled[enemy]);
            double losing = ratio < 1 ? 1.0 - ratio : 0.0;
            Add(candidate, ScoreFactor.EnemyWeakness, losing, nation.Weights.Caution * 6, ref points);
            Add(candidate, ScoreFactor.Aggression, 1.0, -nation.Weights.Aggression * 6, ref points);
            // peace is the way out of a bad war, not a habit: a nation that is neither worn out nor losing its ground
            // keeps fighting. Without this gate every war ended in a truce within days and the map stopped changing.
            bool spent = nation.WarExhaustion >= 30;
            bool losingGround = ratio < 0.6;
            if (!spent && !losingGround) return null;
            // a nation that is spent, or losing its ground, wants out of the war more than it wants one more attack
            if (nation.WarExhaustion >= 30) points += 5.0;
            if (nation.WarExhaustion >= 50) points += 5.0;
            if (ratio < 0.6) points += 4.0;
            if (ratio < 0.3) points += 4.0;
            candidate.Score = points;
            return candidate;
        }

        private static Candidate ScoreAlliance(Simulation simulation, NationState nation, List<int> border, RunContext context)
        {
            WorldState world = simulation.World;
            if (border == null || border.Count == 0) return null;
            int provinceId = border[0];
            byte neighbour = world.Provinces[provinceId].Controller;
            if (neighbour == 0 || neighbour == nation.Id) return null;
            if (nation.IsAtWarWith(neighbour) || nation.IsAlliedWith(neighbour)) return null;
            if (nation.Allies.Count >= 3) return null;
            Candidate candidate = new Candidate { Action = ActionType.ProposeAlliance, TargetNation = neighbour, TargetProvince = provinceId };
            double points = 0;
            double weakness = Math.Min(1.5, 1.0 / Math.Max(0.5, context.Controlled[nation.Id] / 8.0));
            Add(candidate, ScoreFactor.AllySupport, weakness, nation.Weights.Caution * 5, ref points);
            Add(candidate, ScoreFactor.Reputation, world.Nation(neighbour).ReputationScore(), nation.Weights.Trade * 3, ref points);
            Add(candidate, ScoreFactor.Aggression, 1.0, -nation.Weights.Aggression * 3, ref points);
            candidate.Score = points - 4.0;
            return candidate;
        }

        private static Candidate ScoreRebels(Simulation simulation, NationState nation, List<int> border)
        {
            WorldState world = simulation.World;
            if (border == null || border.Count == 0 || nation.Treasury < 60) return null;
            int provinceId = border[0];
            byte owner = world.Provinces[provinceId].Controller;
            if (owner == 0 || owner == nation.Id) return null;
            Candidate candidate = new Candidate { Action = ActionType.FundRebels, TargetNation = owner, TargetProvince = provinceId };
            double points = 0;
            Add(candidate, ScoreFactor.ProvinceWealth, Math.Min(2.0, world.Provinces[provinceId].Wealth / 20.0), nation.Weights.Aggression * 2, ref points);
            Add(candidate, ScoreFactor.Caution, 1.0, -nation.Weights.Caution * 5, ref points);
            Add(candidate, ScoreFactor.Revenge, Math.Min(2.0, nation.Grievances[owner] / 60.0), nation.Weights.Revenge * 4, ref points);
            candidate.Score = points - 6.0;
            return candidate;
        }

        private static Candidate ScoreSpy(Simulation simulation, NationState nation, List<int> border, RunContext context)
        {
            WorldState world = simulation.World;
            if (border == null || border.Count == 0 || nation.Treasury < 40) return null;
            int provinceId = border[0];
            byte owner = world.Provinces[provinceId].Controller;
            if (owner == 0 || owner == nation.Id) return null;
            Candidate candidate = new Candidate { Action = ActionType.RunSpyMission, TargetNation = owner, TargetProvince = provinceId };
            double points = 0;
            Add(candidate, ScoreFactor.Caution, 1.0, -nation.Weights.Caution * 4, ref points);
            Add(candidate, ScoreFactor.EnemyWeakness, Math.Min(1.5, 1.0 / Math.Max(0.5, context.Controlled[owner] / 8.0)), nation.Weights.Aggression * 3, ref points);
            candidate.Score = points - 7.0;
            return candidate;
        }

        private static Candidate ScoreTax(Simulation simulation, NationState nation)
        {
            Candidate candidate = new Candidate { Action = ActionType.RaiseTaxes };
            double points = 0;
            double room = (100 - nation.TaxRate) / 100.0;
            double strain = nation.Stability < 50 ? 1.0 : 0.0;
            Add(candidate, ScoreFactor.Treasury, room, nation.Weights.Trade * 3, ref points);
            Add(candidate, ScoreFactor.Caution, strain, -nation.Weights.Caution * 4, ref points);
            candidate.Score = points - 9.0;
            return candidate;
        }

        private static Candidate ScoreTaxRelief(NationState nation)
        {
            int workers = nation.FactionMood[(int)Politics.Faction.Workers];
            if (nation.TaxRate <= 30 || nation.Treasury < 75 || workers >= 45 || nation.Stability >= 55) return null;
            var candidate = new Candidate { Action = ActionType.LowerTaxes };
            double points = 0;
            Add(candidate, ScoreFactor.WorkerDiscontent, (45 - workers) / 45.0, 8 + nation.Weights.Caution * 14, ref points);
            Add(candidate, ScoreFactor.Caution, (55 - nation.Stability) / 55.0, 6 + nation.Weights.Caution * 14, ref points);
            Add(candidate, ScoreFactor.Treasury, Math.Min(1.0, nation.Treasury / 300.0), 4 + nation.Weights.Trade * 4, ref points);
            candidate.Score = points - 7;
            return candidate;
        }

        private static void Add(Candidate candidate, ScoreFactor factor, double raw, double weight, ref double points)
        {
            double contribution = raw * weight;
            candidate.Factors.Add(new ScoreContribution(factor, raw, weight, contribution));
            points += contribution;
        }

        private static double StrengthNearCached(Simulation simulation, byte nation, int provinceId, RunContext context)
        {
            int key = (nation << 16) | provinceId;
            double cached;
            if (context.Near.TryGetValue(key, out cached)) return cached;
            double value = StrengthNear(simulation, nation, provinceId);
            context.Near[key] = value;
            return value;
        }

        private static double StrengthNear(Simulation simulation, byte nation, int provinceId)
        {
            WorldState world = simulation.World;
            double total = 0;
            for (int i = 0; i < world.Armies.Count; i++)
            {
                Army army = world.Armies[i];
                if (army.Nation != nation) continue;
                if (army.ProvinceId == provinceId) total += army.Strength;
                else if (simulation.Map.AreAdjacent(army.ProvinceId, provinceId)) total += army.Strength * 0.6;
                else total += army.Strength * 0.15;
            }
            return total;
        }

        /// <summary>How exposed a nation is to a coalition: only its province count matters, and that is counted once
        /// for the whole AI pass instead of once per candidate province.</summary>
        private static double CoalitionRisk(int provincesHeld)
        {
            double risk = Math.Min(1.0, Math.Max(0.0, (provincesHeld - 25) / 60.0));
            return risk;
        }

        // ------------------------------------------------------------------ execution

        private static void Execute(Simulation simulation, NationState nation, Candidate choice, DecisionRecord record)
        {
            WorldState world = simulation.World;
            long tick = world.Tick;
            switch (choice.Action)
            {
                case ActionType.AttackProvince:
                {
                    byte target = world.Provinces[choice.TargetProvince].Controller;
                    if (target == 0 || target == nation.Id) return;
                    double warBar = simulation.Config.AggressionWarThreshold *
                                    (nation.Id == world.PlayerNation ? 1.0 : Difficulty.AiAggression(world.DifficultyLevel));
                    if (!nation.IsAtWarWith(target) && choice.Score >= warBar)
                        simulation.Apply(new SimCommand(CommandType.DeclareWar, nation.Id, tick, target));
                    if (!nation.IsAtWarWith(target)) return;
                    // never send the last army out: a nation that empties its own line loses the ground it holds
                    if (CountArmies(world, nation.Id) <= 1) return;
                    Army army = StrongestArmy(simulation, nation.Id);
                    if (army == null) return;
                    int hop = army.ProvinceId == choice.TargetProvince
                        ? choice.TargetProvince
                        : MovementSystem.NextHopToward(simulation, nation.Id, army.ProvinceId, choice.TargetProvince, 600);
                    if (hop < 0)
                    {
                        // No route to the target itself: march to the friendly province that borders it and go in
                        // from there. Without this an army that does not already stand on the border never moves,
                        // which is how a war could be declared and then never fought.
                        int staging = BorderProvinceToward(simulation, nation.Id, choice.TargetProvince);
                        if (staging >= 0)
                        {
                            hop = army.ProvinceId == staging
                                ? choice.TargetProvince
                                : MovementSystem.NextHopToward(simulation, nation.Id, army.ProvinceId, staging, 600);
                        }
                    }
                    if (hop >= 0) simulation.Apply(new SimCommand(CommandType.MoveArmy, nation.Id, tick, 0, hop, army.Id));
                    return;
                }
                case ActionType.RecruitArmy:
                {
                    if (nation.Treasury < 20 || nation.Manpower < 2) return;
                    simulation.Apply(new SimCommand(CommandType.RecruitArmy, nation.Id, tick, 0, nation.CapitalProvince, -1,
                        simulation.Config.StartingArmyStrength));
                    return;
                }
                case ActionType.MoveArmy:
                {
                    if (choice.ArmyId < 0 || choice.TargetProvince < 0) return;
                    simulation.Apply(new SimCommand(CommandType.MoveArmy, nation.Id, tick, 0, choice.TargetProvince, choice.ArmyId));
                    return;
                }
                case ActionType.DeclareWar:
                {
                    if (choice.TargetNation == 0) return;
                    simulation.Apply(new SimCommand(CommandType.DeclareWar, nation.Id, tick, choice.TargetNation,
                        -1, -1, 0, (int)WarGoal.Conquest));
                    return;
                }
                case ActionType.BuildBuilding:
                {
                    int cost = nation.Treasury >= 130
                        ? CostOf(GrandStrategy.Sim.Economy.BuildingKind.CivilianFactory)
                        : CostOf(GrandStrategy.Sim.Economy.BuildingKind.Farm);
                    if (nation.Treasury < cost) return;
                    int kind = (int)(nation.Treasury >= 130
                        ? GrandStrategy.Sim.Economy.BuildingKind.CivilianFactory
                        : GrandStrategy.Sim.Economy.BuildingKind.Farm);
                    simulation.Apply(new SimCommand(CommandType.BuildBuilding, nation.Id, tick, 0,
                        choice.TargetProvince, -1, kind));
                    return;
                }
                case ActionType.BuildFortification:
                {
                    if (nation.Treasury < 30) return;
                    simulation.Apply(new SimCommand(CommandType.BuildFortification, nation.Id, tick, 0, choice.TargetProvince));
                    return;
                }
                case ActionType.OfferPeace:
                {
                    simulation.Apply(new SimCommand(CommandType.OfferPeace, nation.Id, tick, choice.TargetNation));
                    return;
                }
                case ActionType.ProposeAlliance:
                {
                    simulation.Apply(new SimCommand(CommandType.ProposeAlliance, nation.Id, tick, choice.TargetNation));
                    return;
                }
                case ActionType.FundRebels:
                {
                    if (nation.Treasury < 25) return;
                    simulation.Apply(new SimCommand(CommandType.FundRebels, nation.Id, tick, 0, choice.TargetProvince));
                    return;
                }
                case ActionType.RunSpyMission:
                {
                    if (nation.Treasury < 15) return;
                    simulation.Apply(new SimCommand(CommandType.RunSpyMission, nation.Id, tick, 0, choice.TargetProvince, -1, 0, (int)SpyMission.Scout));
                    return;
                }
                case ActionType.BuyEquipment:
                {
                    Army army = StrongestArmy(simulation, nation.Id);
                    if (army == null) return;
                    // aircraft first when the treasury allows it: it is the bigger multiplier
                    bool plane = nation.Treasury >= Armament.PlaneCost + 60 && army.Planes < Armament.MaxPlanes;
                    CommandType kind = plane ? CommandType.BuyPlanes : CommandType.BuyTanks;
                    simulation.Apply(new SimCommand(kind, nation.Id, tick, 0, -1, army.Id));
                    return;
                }
                case ActionType.FundNuclear:
                {
                    simulation.Apply(new SimCommand(CommandType.FundNuclearProgramme, nation.Id, tick));
                    return;
                }
                case ActionType.RaiseTaxes:
                case ActionType.LowerTaxes:
                {
                    int next = Math.Max(0, Math.Min(100, nation.TaxRate + (choice.Action == ActionType.RaiseTaxes ? 5 : -5)));
                    if (next != nation.TaxRate) simulation.Apply(new SimCommand(CommandType.SetTaxRate, nation.Id, tick, 0, -1, -1, next));
                    return;
                }
                default:
                    return;
            }
        }

        /// <summary>
        /// The nation's own province that touches the target, so an army can stage there and attack from it.
        /// Prefers a province that already holds one of the nation's armies.
        /// </summary>
        private static int BorderProvinceToward(Simulation simulation, byte nation, int targetProvince)
        {
            WorldState world = simulation.World;
            if (targetProvince < 0 || targetProvince >= world.Provinces.Length) return -1;
            int best = -1;
            int[] neighbours = simulation.Map.Neighbors(targetProvince);
            for (int i = 0; i < neighbours.Length; i++)
            {
                int candidate = neighbours[i];
                ProvinceState province = world.Provinces[candidate];
                if (province.Controller != nation) continue;
                if (world.ArmiesIn(candidate).Count > 0) return candidate;
                if (best < 0) best = candidate;
            }
            return best;
        }

        private static Army StrongestArmy(Simulation simulation, byte nation)
        {
            WorldState world = simulation.World;
            Army best = null;
            for (int i = 0; i < world.Armies.Count; i++)
            {
                Army army = world.Armies[i];
                if (army.Nation != nation) continue;
                if (best == null || army.Strength > best.Strength) best = army;
            }
            return best;
        }
    }
}
