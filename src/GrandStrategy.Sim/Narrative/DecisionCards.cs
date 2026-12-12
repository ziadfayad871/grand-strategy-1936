using System;
using System.Collections.Generic;
using GrandStrategy.Sim.Commands;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.World;

namespace GrandStrategy.Sim.Narrative
{
    /// <summary>One way to answer a card: what it costs and what it does.</summary>
    public sealed class CardOption
    {
        public string TextArabic;
        public string TextEnglish;
        public int Treasury;
        public int Stability;
        public int Unrest;
        public int Literacy;
        public int Health;
        public string ResultArabic;
    }

    /// <summary>A card that lands on the player's desk with a question and two or three real answers.</summary>
    public sealed class Card
    {
        public int Id;
        public string TitleArabic;
        public string TitleEnglish;
        public string BodyArabic;
        public string BodyEnglish;
        public CardOption[] Options;
    }

    /// <summary>
    /// Events and decision cards. A card is a question the country puts to its government, and every answer moves
    /// real state: money, order, unrest, schools, hospitals. One card waits at a time; a government that never
    /// answers stops getting asked, so the choice has a deadline of its own.
    /// </summary>
    public static class DecisionCards
    {
        public const int MonthsBetweenCards = 3;
        public const int ExpiryMonths = 6;

        public static readonly Card[] All = Build();

        public static Card ById(int id)
        {
            for (int i = 0; i < All.Length; i++) if (All[i].Id == id) return All[i];
            return null;
        }

        /// <summary>Monthly: a new card when the desk is clear and enough time has passed.</summary>
        public static void Monthly(Simulation simulation)
        {
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            if (player == null || player.IsDefeated) return;
            if (world.PendingCard != 0)
            {
                if (world.Tick - world.PendingCardSince > ExpiryMonths * simulation.Config.EconomyTicks)
                {
                    // an unanswered card is dropped: the country stops asking
                    world.PendingCard = 0;
                    world.PendingCardSince = 0;
                }
                return;
            }
            if (world.Tick - world.LastCardTick < MonthsBetweenCards * simulation.Config.EconomyTicks) return;
            int pick = simulation.Rng.NextInt(0, All.Length);
            world.PendingCard = All[pick].Id;
            world.PendingCardSince = world.Tick;
            world.LastCardTick = world.Tick;
        }

        /// <summary>The player answers the card on the desk.</summary>
        public static CommandResult Answer(Simulation simulation, SimCommand command, NationState actor)
        {
            WorldState world = simulation.World;
            if (world.PendingCard == 0) return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
            Card card = ById(world.PendingCard);
            if (card == null) return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
            if (command.Amount < 0 || command.Amount >= card.Options.Length)
                return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
            CardOption option = card.Options[command.Amount];
            if (option.Treasury < 0 && actor.Treasury + option.Treasury < 0)
                return new CommandResult(CommandOutcome.RejectedInsufficientFunds, command);

            actor.Treasury = Math.Max(0, actor.Treasury + option.Treasury);
            actor.Stability = (byte)Math.Max(0, Math.Min(100, actor.Stability + option.Stability));
            for (int p = 0; p < world.Provinces.Length; p++)
            {
                ProvinceState province = world.Provinces[p];
                if (province.Controller != actor.Id) continue;
                province.Unrest = (byte)Math.Max(0, Math.Min(100, province.Unrest + option.Unrest));
                province.Literacy = (byte)Math.Max(0, Math.Min(100, province.Literacy + option.Literacy));
                province.Health = (byte)Math.Max(0, Math.Min(100, province.Health + option.Health));
            }
            world.PendingCard = 0;
            world.PendingCardSince = 0;
            return new CommandResult(CommandOutcome.Accepted, command);
        }

        private static CardOption Opt(string ar, string en, string result, int treasury, int stability, int unrest, int literacy, int health)
        {
            return new CardOption
            {
                TextArabic = ar, TextEnglish = en, ResultArabic = result,
                Treasury = treasury, Stability = stability, Unrest = unrest, Literacy = literacy, Health = health
            };
        }

        private static Card Make(int id, string titleAr, string titleEn, string bodyAr, string bodyEn, params CardOption[] options)
        {
            return new Card { Id = id, TitleArabic = titleAr, TitleEnglish = titleEn, BodyArabic = bodyAr, BodyEnglish = bodyEn, Options = options };
        }

        private static Card[] Build()
        {
            return new Card[]
            {
                Make(1, "إضراب عمال المحالج", "The textile strike",
                    "عمال المحالج وقفوا الشغل وعايزين زيادة. صاحب المصنع بيقول إنه هيسيب البلد لو الأجور زادت.",
                    "The mills have stopped and the workers want more pay. The owners say they will take their money elsewhere.",
                    Opt("وافق على الزيادة", "Meet the wage", "الأجور زادت والغضب نزل", -60, 0, -12, 0, 0),
                    Opt("ابعث البوليس", "Send the police", "الشغل رجع بالقوة والغضب زاد", 0, -4, 10, 0, 0),
                    Opt("اسكت ومتعملش حاجة", "Say nothing", "الإضراب كبر لوحده", 0, -2, 6, 0, 0)),

                Make(2, "وباء في الدلتا", "Fever in the delta",
                    "مستشفيات المحافظات بتقول إن حالات الحمى زادت والسيرم خلص.",
                    "Provincial hospitals report more fever cases and no serum left.",
                    Opt("اشتري سيرم من بره", "Buy serum abroad", "السيرم وصل والصحة اتحسنت", -80, 0, 0, 0, 4),
                    Opt("اقفل المحافظات", "Close the provinces", "الوباء وقف والتجارة اتعطلت", -20, -3, 3, 0, 2),
                    Opt("استنى", "Wait it out", "الوباء خد وقته", 0, -2, 4, 0, -2)),

                Make(3, "مدارس القرى", "Village schools",
                    "وفد من المعلمين طلب فلوس لبناء مدارس في القرى.",
                    "A delegation of teachers asks for money for village schools.",
                    Opt("اموّلهم", "Fund them", "مدارس جديدة فتحت", -70, 2, -4, 3, 0),
                    Opt("نص المبلغ", "Half of it", "مدارس أقل وكلام أقل", -35, 0, -1, 1, 0),
                    Opt("ارفض", "Refuse", "الوفد مشي زعلان", 0, -2, 3, 0, 0)),

                Make(4, "طلب قرض من بنك أجنبي", "A foreign loan",
                    "بنك في لندن عرض قرض بشروط: فلوس النهارده وسيطرة أكتر بعدين.",
                    "A bank in London offers money today and a say in your budget later.",
                    Opt("خد القرض", "Take the loan", "الخزنة اتملت والقرار بقى مش بإيدك لوحدك", 200, -3, 0, 0, 0),
                    Opt("ارفض", "Refuse", "رفضت القرض وفضلت حر", 0, 2, 0, 0, 0)),

                Make(5, "أرض المزارعين", "The farmers' land",
                    "مزارعين بيشتكوا إن الضرايب على الأرض عالية وإنهم هيسيبوا الأرض.",
                    "Farmers say the land tax is too high and they will leave the land.",
                    Opt("خفّض الضريبة", "Cut the tax", "الأرض اتزرعت تاني", -50, 1, -8, 0, 0),
                    Opt("شيل الأرض منهم", "Take the land", "الأرض بقت في إيد الدولة والفلاحين زعلانين", 40, -2, 12, 0, 0)),

                Make(6, "قناة السويس", "The canal",
                    "شركة القناة عايزة توسّع المجرى وبتطلب مشاركة الحكومة.",
                    "The canal company wants to widen the channel and asks the government to share the cost.",
                    Opt("شارك", "Share the cost", "المجرى وسع والمراكب زادت", -90, 3, 0, 0, 0),
                    Opt("خليهم يعملوها لوحدهم", "Let them pay", "القناة اتوسعت من غير فلوسك", 0, 0, 0, 0, 0))
            };
        }
    }
}
