namespace GrandStrategy.Sim.Events
{
    public enum VisibilityScope : byte
    {
        /// <summary>Every nation may read the event.</summary>
        Public = 0,
        /// <summary>Only the named nation may read the event.</summary>
        NationOnly = 1,
        /// <summary>Only the player who issued the command may read the event.</summary>
        PlayerOnly = 2
    }

    /// <summary>Who is allowed to see an event. Fog of war and spy reports are enforced by this field, not by the UI.</summary>
    public readonly struct Visibility
    {
        public readonly VisibilityScope Scope;
        public readonly byte Nation;

        public Visibility(VisibilityScope scope, byte nation)
        {
            Scope = scope;
            Nation = nation;
        }

        public static Visibility Public { get { return new Visibility(VisibilityScope.Public, 0); } }
        public static Visibility For(byte nation) { return new Visibility(VisibilityScope.NationOnly, nation); }
        public static Visibility Player(byte nation) { return new Visibility(VisibilityScope.PlayerOnly, nation); }

        public bool IsVisibleTo(byte nation)
        {
            switch (Scope)
            {
                case VisibilityScope.Public: return true;
                case VisibilityScope.NationOnly: return Nation == nation;
                case VisibilityScope.PlayerOnly: return Nation == nation;
                default: return false;
            }
        }
    }
}
