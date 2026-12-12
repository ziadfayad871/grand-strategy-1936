using System;
using System.Collections.Generic;
using GrandStrategy.Sim.Events;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.World;

namespace GrandStrategy.Sim.Military
{
    /// <summary>
    /// Battles are decided from strength, morale, supply and fortification, with one seeded roll per battle.
    /// Supply is the lever that matters: a cut-off army fights at a heavy disadvantage, so a war can be won by
    /// taking the corridor behind it instead of by outnumbering it.
    /// </summary>
    public static class CombatSystem
    {
        // Reused between ticks: scanning every province allocated a list per province per tick (four and a half
        // thousand of them, twenty-four times a day), which is what the phone felt as a stutter.
        private static readonly List<Army> Buffer = new List<Army>();
        private static readonly List<int> BusyProvinces = new List<int>();

        public static void Tick(Simulation simulation)
        {
            WorldState world = simulation.World;
            BusyProvinces.Clear();
            for (int a = 0; a < world.Armies.Count; a++)
            {
                int id = world.Armies[a].ProvinceId;
                if (id < 0 || id >= world.Provinces.Length) continue;
                if (!BusyProvinces.Contains(id)) BusyProvinces.Add(id);
            }
            // province order, so a battle resolves in the same order it always did
            BusyProvinces.Sort();
            for (int b = 0; b < BusyProvinces.Count; b++)
            {
                int provinceId = BusyProvinces[b];
                Buffer.Clear();
                for (int a = 0; a < world.Armies.Count; a++)
                    if (world.Armies[a].ProvinceId == provinceId) Buffer.Add(world.Armies[a]);
                if (Buffer.Count == 1) { TryUnopposedOccupation(simulation, provinceId, Buffer[0]); continue; }
                ResolveProvince(simulation, provinceId, Buffer);
            }
            RemoveDestroyedArmies(world);
        }

        /// <summary>
        /// Ground is never free. A province with no army still defends itself with local resistance scaled to its
        /// population and its fortifications, and that resistance fights: it costs the attacker casualties, and it
        /// can hold an under-strength army out entirely. A march into a defended province therefore forces an
        /// engagement before the flag changes, instead of the province walking over.
        /// </summary>
        private static void TryUnopposedOccupation(Simulation simulation, int provinceId, Army army)
        {
            WorldState world = simulation.World;
            ProvinceState province = world.Provinces[provinceId];
            if (province.Controller == army.Nation) return;
            NationState attackerNation = world.Nation(army.Nation);
            if (attackerNation == null || !attackerNation.IsAtWarWith(province.Controller)) return;

            // local resistance fights in watches, not on every tick, so an occupation is an event and not a hum
            if (world.Tick % simulation.Config.ResistanceIntervalTicks != 0) return;

            double resistance = (province.Population / 200.0 + province.Fortification * 2.0) / 10.0 + 1.0;
            double power = EstimatePower(simulation, army, province, false);
            double roll = resistance * (0.85 + simulation.Rng.NextDouble() * 0.30);

            int resistanceLosses = Math.Max(1, (int)Math.Round(resistance / 8.0));
            world.Events.Append(new SimEvent(world.Tick, EventType.BattleFought, army.Nation, province.Controller,
                provinceId, army.Id, resistanceLosses, -1, Visibility.Public));

            if (power < roll)
            {
                int losses = Math.Max(1, (int)Math.Round(army.Strength * 0.08));
                army.Strength -= losses;
                army.Morale = (byte)Math.Max(0, army.Morale - 6);
                return;
            }

            int cost = Math.Max(1, (int)Math.Round(army.Strength * 0.03));
            army.Strength -= cost;
            army.Morale = (byte)Math.Max(0, army.Morale - 2);
            Occupy(simulation, province, army.Nation, province.Controller);
        }

        private static void ResolveProvince(Simulation simulation, int provinceId, List<Army> armies)
        {
            WorldState world = simulation.World;
            ProvinceState province = world.Provinces[provinceId];

            Army defender = null;
            for (int i = 0; i < armies.Count; i++)
                if (armies[i].Nation == province.Controller) { defender = armies[i]; break; }
            if (defender == null) defender = armies[0];

            Army attacker = null;
            for (int i = 0; i < armies.Count; i++)
            {
                Army candidate = armies[i];
                if (candidate.Nation == defender.Nation) continue;
                if (!world.Nations[defender.Nation].IsAtWarWith(candidate.Nation)) continue;
                attacker = candidate;
                break;
            }
            if (attacker == null) return;

            double attackerPower = EstimatePower(simulation, attacker, province, false);
            double defenderPower = EstimatePower(simulation, defender, province, true);
            double attackerRoll = attackerPower * (0.85 + simulation.Rng.NextDouble() * 0.30);
            double defenderRoll = defenderPower * (0.85 + simulation.Rng.NextDouble() * 0.30);
            bool attackerWins = attackerRoll > defenderRoll;

            Army winner = attackerWins ? attacker : defender;
            Army loser = attackerWins ? defender : attacker;
            int casualties = Math.Max(1, (int)Math.Round(loser.Strength * (simulation.Config.CombatAttritionPercent / 100.0)));
            loser.Strength -= casualties;
            loser.Morale = (byte)Math.Max(0, loser.Morale - 12);
            winner.Morale = (byte)Math.Max(0, winner.Morale - 4);
            winner.Experience++;
            loser.Experience++;

            world.Events.Append(new SimEvent(world.Tick, EventType.BattleFought, attacker.Nation, defender.Nation, provinceId,
                loser.Id, casualties, -1, Visibility.Public));

            if (attackerWins && attackerPower * 100 >= defenderPower * simulation.Config.OccupationStrengthRatioPercent)
                Occupy(simulation, province, attacker.Nation, defender.Nation);
        }

        /// <summary>
        /// What a supply level is worth in a fight: a fully supplied army brings all of its strength, a dry one
        /// brings 45% of it. One place computes it, so the province card and the battle read the same number.
        /// </summary>
        public static double SupplyFactor(int supply)
        {
            if (supply < 0) supply = 0;
            if (supply > 100) supply = 100;
            return 0.45 + 0.55 * (supply / 100.0);
        }

        public static double EstimatePower(Simulation simulation, Army army, ProvinceState province, bool defending)
        {
            double morale = army.Morale / 100.0;
            double supply = SupplyFactor(army.Supply);
            double power = army.Strength * morale * supply * army.EquipmentMultiplier;
            // the stance the player chose changes what the army is worth on this ground
            power *= StanceSystem.PowerMultiplier(army.Stance, defending);
            // an air base covers the ground around it: ten percent while the army fights inside its reach
            power *= GrandStrategy.Sim.World.BaseSystem.AirSupportMultiplier(simulation, army.Nation, army.ProvinceId);
            // wings on superiority cover the ground they can reach, on top of what the airfield itself gives
            power *= AirSystem.CombatMultiplier(simulation, army.Nation, army.ProvinceId);
            // what the nation has learned: weapons, doctrine, armour, fighters, radar
            power *= GrandStrategy.Sim.Science.ResearchSystem.ArmyMultiplier(simulation.World, army.Nation);
            if (defending)
            {
                power *= simulation.Config.CombatDefenderBonus;
                power *= 1.0 + province.Fortification * simulation.Config.FortificationBonus;
            }
            else power *= simulation.Config.CombatAttackerBonus;
            if (army.GeneralId >= 0)
            {
                for (int i = 0; i < simulation.World.Generals.Count; i++)
                {
                    General general = simulation.World.Generals[i];
                    if (general.Id != army.GeneralId) continue;
                    power *= 1.0 + general.Skill / 250.0;
                    break;
                }
            }
            return power;
        }

        public static void Occupy(Simulation simulation, ProvinceState province, byte newController, byte oldController)
        {
            WorldState world = simulation.World;
            province.OccupiedFrom = province.Controller;
            province.Controller = newController;
            province.OccupiedSince = world.Tick;
            province.Unrest = (byte)Math.Min(100, province.Unrest +
                GrandStrategy.Sim.Diplomacy.Claims.OccupationUnrestFor(province, newController));
            province.Memory.Add(new ProvinceMemoryEntry(world.Tick, ProvinceMemoryKind.Occupied, newController, oldController, province.Id));

            world.Events.Append(new SimEvent(world.Tick, EventType.ProvinceOccupied, newController, oldController, province.Id, -1,
                province.Population, -1, Visibility.Public));

            NationState conqueror = world.Nation(newController);
            if (conqueror != null) conqueror.ProvincesTaken++;

            if (province.IsCapital && province.Owner == oldController)
                world.Events.Append(new SimEvent(world.Tick, EventType.NationDefeated, newController, oldController, province.Id, -1, 0, -1, Visibility.Public));
        }

        private static void RemoveDestroyedArmies(WorldState world)
        {
            for (int i = world.Armies.Count - 1; i >= 0; i--)
            {
                Army army = world.Armies[i];
                if (army.Strength > 0) continue;
                world.Armies.RemoveAt(i);
                NationState nation = world.Nation(army.Nation);
                if (nation != null) nation.ArmyIds.Remove(army.Id);
                world.Events.Append(new SimEvent(world.Tick, EventType.ArmyDisbanded, army.Nation, 0, army.ProvinceId, army.Id, 0, -1, Visibility.Public));
            }
        }
    }
}
