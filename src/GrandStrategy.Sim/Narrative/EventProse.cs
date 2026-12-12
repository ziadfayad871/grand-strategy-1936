using System;
using System.Collections.Generic;
using GrandStrategy.Sim.Events;
using GrandStrategy.Sim.World;

namespace GrandStrategy.Sim.Narrative
{
    /// <summary>
    /// One readable line built from events. The player never sees an event type name: every line is Arabic prose
    /// that names the nation, the province and what happened, and repeated fighting over the same province in the
    /// same day is folded into a single line with an outcome instead of twenty identical ones.
    /// </summary>
    public sealed class DigestLine
    {
        public long Tick;
        public EventType Kind;
        public int ProvinceId = -1;
        public byte Actor;
        public byte Target;
        public int Casualties;
        public int Rounds;
        public bool Open;          // a battle that has not yet been decided
        public bool Occupied;      // the attacker took the province after the battle
        public int Occupations;    // how many times the province changed hands in this engagement
        public byte LastActor;
        public byte LastTarget;
        public byte Holder;        // who holds the province at the end of the engagement
        public string Text;
    }

    public sealed class CampaignStats
    {
        public int WarsDeclared;
        public int ProvincesTaken;
        public int BattlesFought;
        public int TreatiesBroken;
        public int NationsDefeated;
    }

    public static class EventProse
    {
        /// <summary>Counts the lines the player is about to read, so a summary can never contradict the list under
        /// it: one engagement that folded five skirmishes counts as one battle.</summary>
        public static CampaignStats Stats(List<DigestLine> lines)
        {
            CampaignStats stats = new CampaignStats();
            for (int i = 0; i < lines.Count; i++)
            {
                switch (lines[i].Kind)
                {
                    case EventType.WarDeclared: stats.WarsDeclared++; break;
                    case EventType.ProvinceOccupied: stats.ProvincesTaken++; break;
                    case EventType.BattleFought: stats.BattlesFought++; break;
                    case EventType.TreatyBroken: stats.TreatiesBroken++; break;
                    case EventType.NationDefeated: stats.NationsDefeated++; break;
                }
            }
            return stats;
        }

        /// <summary>
        /// The window as prose, one line per thing that changed: all the fighting over a single province folds into
        /// one entry that gives the arc and how it ended, and a province that was fought over but never changed
        /// hands does not fill the page with identical lines.
        /// </summary>
        public static List<DigestLine> Digest(WorldState world, long fromTick, long toTick, byte nation, int maxLines)
        {
            List<DigestLine> lines = new List<DigestLine>();
            Dictionary<int, DigestLine> battlesByProvince = new Dictionary<int, DigestLine>();
            List<SimEvent> events = world.Events.Between(fromTick, toTick);

            for (int i = 0; i < events.Count; i++)
            {
                SimEvent evt = events[i];
                if (!evt.Visibility.IsVisibleTo(nation)) continue;

                if (evt.Type == EventType.BattleFought)
                {
                    DigestLine line;
                    if (!battlesByProvince.TryGetValue(evt.ProvinceId, out line))
                    {
                        line = new DigestLine
                        {
                            Tick = evt.Tick, Kind = EventType.BattleFought, ProvinceId = evt.ProvinceId,
                            Actor = evt.Actor, Target = evt.Target
                        };
                        battlesByProvince[evt.ProvinceId] = line;
                        lines.Add(line);
                    }
                    line.Rounds++;
                    line.Casualties += evt.Value;
                    line.LastActor = evt.Actor;
                    line.LastTarget = evt.Target;
                    continue;
                }

                if (evt.Type == EventType.ProvinceOccupied)
                {
                    DigestLine battle;
                    if (battlesByProvince.TryGetValue(evt.ProvinceId, out battle) && battle.Actor == evt.Actor)
                    {
                        battle.Occupied = true;
                        battle.Occupations++;
                        battle.Holder = evt.Actor;
                        continue;   // the outcome is already inside the engagement's line
                    }
                }

                if (lines.Count >= maxLines) continue;
                string text = Line(world, evt);
                if (text == null) continue;
                lines.Add(new DigestLine { Tick = evt.Tick, Kind = evt.Type, ProvinceId = evt.ProvinceId, Actor = evt.Actor, Target = evt.Target, Text = text });
            }

            // keep only the engagements that changed something; the rest were noise
            List<DigestLine> kept = new List<DigestLine>(lines.Count);
            for (int i = 0; i < lines.Count; i++)
            {
                DigestLine line = lines[i];
                if (line.Kind == EventType.BattleFought)
                {
                    if (!line.Occupied) continue;
                    line.Text = BattleText(world, line);
                }
                kept.Add(line);
            }
            return kept;
        }

        /// <summary>One event as a sentence, or null for the bookkeeping events the player never needs to read.</summary>
        public static string Line(WorldState world, SimEvent evt)
        {
            NationState actor = world.Nation(evt.Actor);
            NationState target = world.Nation(evt.Target);
            string actorName = actor != null ? actor.NameArabic : "";
            string targetName = target != null ? target.NameArabic : "";
            switch (evt.Type)
            {
                case EventType.WarDeclared: return actorName + " أعلنت الحرب على " + targetName;
                case EventType.PeaceSigned: return "سلام بين " + actorName + " و" + targetName;
                case EventType.AllianceFormed: return "حلف بين " + actorName + " و" + targetName;
                case EventType.TreatyBroken: return actorName + " نقضت معاهدة مع " + targetName;
                case EventType.ProvinceOccupied:
                    return actorName + " احتلت " + ProvinceName(world, evt.ProvinceId) + " من " + targetName;
                case EventType.ProvinceClaimed:
                    return actorName + " طالبت بـ" + ProvinceName(world, evt.ProvinceId) + " اللي في إيد " + targetName;
                case EventType.TruceSigned:
                    return "وقف إطلاق نار بين " + actorName + " و" + targetName;
                case EventType.FocusCompleted:
                {
                    Focus focus = FocusTree.ById(evt.Value);
                    return (focus != null ? focus.NameAr : "تركيز وطني") + " خلص في " + actorName;
                }
                case EventType.AllianceBroken:
                    return actorName + " خرجت من الحلف وسابت " + targetName;
                case EventType.ProvinceRevolted:
                    return ProvinceName(world, evt.ProvinceId) + " قامت ضد " + targetName + " ورجعت لـ" + actorName;
                case EventType.BattleFought:
                    return "معركة في " + ProvinceName(world, evt.ProvinceId) + ": " + actorName + " بتهجم على " + targetName;
                case EventType.NationDefeated: return "عاصمة " + targetName + " وقعت في إيد " + actorName;
                case EventType.CoalitionFormed: return "تحالف دولي ضد " + targetName;
                case EventType.Coup: return "انقلاب في " + actorName;
                case EventType.Strike: return "إضرابات في " + actorName;
                case EventType.SpyExposed: return "جاسوس لـ" + actorName + " اتكشف في " + targetName;
                default: return null;
            }
        }

        /// <summary>The province as the player knows it: its Arabic name, never a bare index.</summary>
        public static string ProvinceName(WorldState world, int provinceId)
        {
            if (provinceId < 0 || provinceId >= world.Provinces.Length) return "أرض مجهولة";
            ProvinceState province = world.Provinces[provinceId];
            if (!string.IsNullOrEmpty(province.NameArabic)) return province.NameArabic;
            return "ولاية " + ArabicText.Digits(provinceId);
        }

        private static string BattleText(WorldState world, DigestLine line)
        {
            NationState attacker = world.Nation(line.Actor);
            NationState defender = world.Nation(line.Target);
            string attackerName = attacker != null ? attacker.NameArabic : "";
            string defenderName = defender != null ? defender.NameArabic : "";
            string text = "معركة " + ProvinceName(world, line.ProvinceId) + ": " + attackerName + " بتهجم على " + defenderName;
            if (line.Rounds > 1) text += " على مدى " + ArabicText.Digits(line.Rounds) + " جولة";
            text += "، والخساير " + ArabicText.Digits(line.Casualties);
            if (line.Occupations > 1)
            {
                NationState holder = world.Nation(line.Holder);
                text += "، وتبدلت الإيد " + ArabicText.Digits(line.Occupations) + " مرات وانتهت في إيد " +
                        (holder != null ? holder.NameArabic : "");
            }
            else if (line.Occupied)
            {
                NationState holder = world.Nation(line.Holder);
                text += "، و" + (holder != null ? holder.NameArabic : attackerName) + " احتلها";
            }
            else text += "، و" + defenderName + " صمدت";
            return text;
        }

    }
}
