using System;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.World;

namespace GrandStrategy.Sim.Diplomacy
{
    /// <summary>What is on the table when one side asks for peace.</summary>
    public enum PeaceTerm : byte
    {
        White = 0,          // nobody pays, nobody gives up ground
        Tribute = 1,        // the offerer pays the other side to stop
        CedeProvince = 2,   // the offerer hands over one province
        Truce = 3           // the fighting stops for a fixed time and the war is left unsettled
    }

    /// <summary>
    /// A peace offer is a bargain, not a switch: the other side weighs the terms against how the war is going.
    /// A nation that is winning refuses a white peace and only stops for ground; a nation that is losing takes
    /// almost anything.
    /// </summary>
    public static class PeaceTerms
    {
        public const long OfferWindowTicks = 24L * 30L;

        public static bool IsValid(int term) { return term >= 0 && term <= (int)PeaceTerm.Truce; }

        public static string NameArabic(PeaceTerm term)
        {
            if (term == PeaceTerm.Tribute) return "سلام بفلوس";
            if (term == PeaceTerm.CedeProvince) return "سلام بمحافظة";
            if (term == PeaceTerm.Truce) return "وقف إطلاق نار";
            return "سلام بدون شروط";
        }

        /// <summary>How much the terms are worth to the side being asked, 0 to 3. A losing nation needs little,
        /// a winning one needs a lot.</summary>
        public static double Appeal(Simulation simulation, NationState responder, NationState offerer, PeaceTerm term,
            int tribute, int provinceId)
        {
            WorldState world = simulation.World;
            int mine = world.CountControlledBy(responder.Id);
            int theirs = world.CountControlledBy(offerer.Id);
            double pressure = responder.WarExhaustion / 100.0;
            if (mine * 3 < theirs) pressure += 0.6;          // being overrun is its own argument
            if (responder.Treasury <= 0) pressure += 0.2;
            double value = 0;
            if (term == PeaceTerm.White) value = 0;
            else if (term == PeaceTerm.Tribute) value = Math.Min(1.2, tribute / 100.0);
            else if (term == PeaceTerm.CedeProvince) value = 1.4;
            return pressure + value;
        }

        /// <summary>The answer: a nation that is being beaten accepts, a nation that is winning holds out for
        /// more than a white peace.</summary>
        public static bool WouldAccept(Simulation simulation, NationState responder, NationState offerer, PeaceTerm term,
            int tribute, int provinceId)
        {
            double appeal = Appeal(simulation, responder, offerer, term, tribute, provinceId);
            // a ceasefire is the cheapest thing on the table: it settles nothing, so even a nation that thinks it is
            // winning will take a pause once the fighting has cost it something
            if (term == PeaceTerm.Truce) return appeal >= 0.3;
            if (term == PeaceTerm.White) return appeal >= 0.55;
            if (term == PeaceTerm.Tribute) return appeal >= 0.4;
            return appeal >= 0.3;
        }

        /// <summary>Why the answer was no, in the words the screen shows.</summary>
        public static string RefusalArabic(Simulation simulation, NationState responder, NationState offerer, PeaceTerm term)
        {
            WorldState world = simulation.World;
            int mine = world.CountControlledBy(responder.Id);
            int theirs = world.CountControlledBy(offerer.Id);
            if (mine > theirs && responder.WarExhaustion < 40)
                return "شايفين نفسهم كسبانين ومش هيقبلوا سلام من غير أرض أو فلوس";
            if (term == PeaceTerm.Truce)
                return "لسه مش مستعدين يوقفوا القتال من غير مقابل";
            if (term == PeaceTerm.White)
                return "السلام من غير مقابل مش كفاية، عايزين جزية أو محافظة";
            return "الشروط مش كفاية عندهم";
        }
    }
}
