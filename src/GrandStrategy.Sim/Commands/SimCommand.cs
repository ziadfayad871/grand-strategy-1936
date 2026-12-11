using System;

namespace GrandStrategy.Sim.Commands
{
    /// <summary>
    /// One command with its arguments. Deliberately flat and fixed size so the byte encoding is trivial and
    /// stable: no reflection, no polymorphic payloads, nothing that can change shape between builds.
    /// </summary>
    public readonly struct SimCommand : IEquatable<SimCommand>
    {
        public readonly CommandType Type;
        public readonly byte Actor;        // nation issuing the order
        public readonly byte TargetNation; // the other nation, when the command is diplomatic or covert
        public readonly int ProvinceId;    // -1 when unused
        public readonly int ArmyId;        // -1 when unused
        public readonly int Amount;        // tax rate, speed, strength, spy budget
        public readonly long IssuedTick;   // when the order was given, in game ticks
        public readonly int TextId;        // scenario goal id, spy mission type, general id

        public SimCommand(CommandType type, byte actor, long issuedTick, byte targetNation = 0, int provinceId = -1,
            int armyId = -1, int amount = 0, int textId = 0)
        {
            Type = type;
            Actor = actor;
            TargetNation = targetNation;
            ProvinceId = provinceId;
            ArmyId = armyId;
            Amount = amount;
            IssuedTick = issuedTick;
            TextId = textId;
        }

        public static SimCommand Select(byte actor, int provinceId, long tick)
        {
            return new SimCommand(CommandType.SelectProvince, actor, tick, 0, provinceId);
        }

        public bool Equals(SimCommand other)
        {
            return Type == other.Type && Actor == other.Actor && TargetNation == other.TargetNation &&
                   ProvinceId == other.ProvinceId && ArmyId == other.ArmyId && Amount == other.Amount &&
                   IssuedTick == other.IssuedTick && TextId == other.TextId;
        }

        public override bool Equals(object obj) { return obj is SimCommand other && Equals(other); }

        public override int GetHashCode()
        {
            unchecked
            {
                int hash = (int)Type;
                hash = (hash * 397) ^ Actor;
                hash = (hash * 397) ^ TargetNation;
                hash = (hash * 397) ^ ProvinceId;
                hash = (hash * 397) ^ ArmyId;
                hash = (hash * 397) ^ Amount;
                hash = (hash * 397) ^ IssuedTick.GetHashCode();
                hash = (hash * 397) ^ TextId;
                return hash;
            }
        }

        public override string ToString()
        {
            return Type + "(actor=" + Actor + ", target=" + TargetNation + ", prov=" + ProvinceId +
                   ", army=" + ArmyId + ", amount=" + Amount + ", tick=" + IssuedTick + ", text=" + TextId + ")";
        }
    }
}
