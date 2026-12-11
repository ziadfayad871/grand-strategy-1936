namespace GrandStrategy.Sim.Commands
{
    public enum CommandOutcome
    {
        Accepted = 0,
        RejectedUnknownType = 1,
        RejectedInvalidActor = 2,
        RejectedInvalidTarget = 3,
        RejectedNotAllowed = 4,
        RejectedNoSuchArmy = 5,
        RejectedNoSupply = 6,
        RejectedInsufficientFunds = 7,
        RejectedAtWar = 8,
        RejectedNotAtWar = 9
    }

    /// <summary>What happened to a command. The reason is a machine value, never a sentence: the Arabic UI renders it.</summary>
    public readonly struct CommandResult
    {
        public readonly CommandOutcome Outcome;
        public readonly SimCommand Command;
        public readonly int AffectedArmyId;

        public CommandResult(CommandOutcome outcome, SimCommand command, int affectedArmyId = -1)
        {
            Outcome = outcome;
            Command = command;
            AffectedArmyId = affectedArmyId;
        }

        public bool Accepted { get { return Outcome == CommandOutcome.Accepted; } }
    }
}
