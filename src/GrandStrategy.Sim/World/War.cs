using System;

namespace GrandStrategy.Sim.World
{
    /// <summary>What a nation says it is fighting for. The goal is picked before the first shot and decides what a
    /// settlement has to hand over before the war counts as won.</summary>
    public enum WarGoal : byte
    {
        Recover = 0,    // the province it claims
        Conquest = 1,   // ground, as much as the score buys
        Tribute = 2,    // money
        Puppet = 3,     // the government
        Punish = 4      // no ground: weaken them and stop
    }

    /// <summary>One war between two nations: when it started, what it is for, and when it ended. The score is
    /// worked out from the map and the battle log, so it is always the same answer for the same world.</summary>
    public sealed class War
    {
        public int Id;
        public byte Attacker;
        public byte Defender;
        public long StartTick;
        public WarGoal Goal;
        public int GoalProvince;   // -1 when the goal is not about one province
        public long EndTick = -1;

        public bool IsRunning { get { return EndTick < 0; } }

        public bool Involves(byte nation) { return Attacker == nation || Defender == nation; }

        public byte Other(byte nation) { return Attacker == nation ? Defender : Attacker; }
    }
}
