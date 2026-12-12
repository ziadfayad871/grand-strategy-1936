using System;
using GrandStrategy.Sim.Commands;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.Events;
using GrandStrategy.Sim.World;

namespace GrandStrategy.Sim.Diplomacy
{
    /// <summary>
    /// A claim is a nation saying, before it moves a soldier, that a province is its own. It costs the holder's
    /// goodwill and buys three things: taking that province angers its people less, the war for it reads as a
    /// recovery rather than a conquest, and a beaten enemy gives it up more readily.
    /// </summary>
    public static class Claims
    {
        public const byte None = 255;
        public const int Grievance = 12;          // what the holder feels about being claimed
        public const int OccupationUnrest = 8;    // taking a claimed province angers it this much, not the usual 20

        public static bool IsClaimedBy(ProvinceState province, byte nation)
        {
            return province != null && province.ClaimedBy == nation;
        }

        /// <summary>A claim has to be arguable: the province touches ground you hold. Anything further away is
        /// not a claim, it is a wish.</summary>
        public static bool Borders(Simulation simulation, byte nation, int provinceId)
        {
            int[] neighbours = simulation.Map.Neighbors(provinceId);
            for (int i = 0; i < neighbours.Length; i++)
            {
                ProvinceState next = simulation.World.Provinces[neighbours[i]];
                if (next.Controller == nation) return true;
            }
            return false;
        }

        public static bool CanClaim(Simulation simulation, NationState actor, ProvinceState province, out string reasonArabic)
        {
            reasonArabic = "";
            if (province == null) { reasonArabic = "مفيش محافظة بالرقم ده"; return false; }
            if (province.Controller == actor.Id) { reasonArabic = "المحافظة في إيدك أصلاً"; return false; }
            if (province.ClaimedBy == actor.Id) { reasonArabic = "إنت طالبها بالفعل"; return false; }
            if (province.Owner == actor.Id) { reasonArabic = "المحافظة ملكك، محتاجة تحرير مش مطالبة"; return false; }
            if (!Borders(simulation, actor.Id, province.Id))
            {
                reasonArabic = "المحافظة مش على حدودك، المطالبة لازم تكون على أرض جيرانك";
                return false;
            }
            return true;
        }

        /// <summary>Declaring the claim: recorded on the province, felt by the nation that holds it.</summary>
        public static CommandResult Declare(Simulation simulation, SimCommand command, NationState actor)
        {
            WorldState world = simulation.World;
            int provinceId = command.ProvinceId;
            if (provinceId < 0 || provinceId >= world.Provinces.Length)
                return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
            ProvinceState province = world.Provinces[provinceId];
            string reason;
            if (!CanClaim(simulation, actor, province, out reason))
                return new CommandResult(CommandOutcome.RejectedNotAllowed, command);

            province.ClaimedBy = actor.Id;
            province.ClaimedSince = world.Tick;
            NationState holder = world.Nation(province.Owner);
            if (holder != null && holder.Id != actor.Id)
                holder.Grievances[actor.Id] = (byte)Math.Min(255, holder.Grievances[actor.Id] + Grievance);
            world.Events.Append(new SimEvent(world.Tick, EventType.ProvinceClaimed, actor.Id, province.Owner,
                provinceId, -1, 0, -1, Visibility.Public));
            return new CommandResult(CommandOutcome.Accepted, command);
        }

        /// <summary>What the people of a province feel when it changes hands: less, when the taker had claimed it.</summary>
        public static int OccupationUnrestFor(ProvinceState province, byte occupier)
        {
            return province.ClaimedBy == occupier ? OccupationUnrest : 20;
        }
    }
}
