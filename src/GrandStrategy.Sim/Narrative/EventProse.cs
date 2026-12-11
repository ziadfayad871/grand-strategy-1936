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

        /// <summary>The events of a window as prose lines, with consecutive fighting over one province folded
        /// together. Every line carries the tick it started at.</summary>
        public static List<DigestLine> Digest(WorldState world, long fromTick, long toTick, byte nation, int maxLines)
        {
            List<DigestLine> lines = new List<DigestLine>();
            List<SimEvent> events = world.Events.Between(fromTick, toTick);
            for (int i = 0; i < events.Count; i++)
            {
                SimEvent evt = events[i];
                if (!evt.Visibility.IsVisibleTo(nation)) continue;

                if (evt.Type == EventType.BattleFought)
                {
                    DigestLine open = OpenBattle(lines, evt);
                    if (open != null)
                    {
                        open.Casualties += evt.Value;
                        open.Rounds++;
                        open.Text = BattleText(world, open);
                        continue;
                    }
                    if (lines.Count >= maxLines) continue;
                    DigestLine line = new DigestLine
                    {
                        Tick = evt.Tick, Kind = evt.Type, ProvinceId = evt.ProvinceId,
                        Actor = evt.Actor, Target = evt.Target, Casualties = evt.Value, Rounds = 1, Open = true
                    };
                    line.Text = BattleText(world, line);
                    lines.Add(line);
                    continue;
                }

                if (evt.Type == EventType.ProvinceOccupied)
                {
                    DigestLine battle = RecentBattle(lines, evt.ProvinceId);
                    if (battle != null && battle.Actor == evt.Actor)
                    {
                        battle.Occupied = true;
                        battle.Open = false;
                        battle.Text = BattleText(world, battle);
                    }
                }

                CloseOpenBattles(world, lines);
                if (lines.Count >= maxLines) continue;
                string text = Line(world, evt);
                if (text == null) continue;
                lines.Add(new DigestLine { Tick = evt.Tick, Kind = evt.Type, ProvinceId = evt.ProvinceId, Actor = evt.Actor, Target = evt.Target, Text = text });
            }
            CloseOpenBattles(world, lines);
            return lines;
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
                case EventType.WarDeclared: return "أعلنت " + actorName + " الحرب على " + targetName;
                case EventType.PeaceSigned: return "صُلح بين " + actorName + " و" + targetName;
                case EventType.AllianceFormed: return "تحالف بين " + actorName + " و" + targetName;
                case EventType.TreatyBroken: return "نقضت " + actorName + " معاهدة مع " + targetName;
                case EventType.ProvinceOccupied:
                    return "احتلت " + actorName + " " + ProvinceName(world, evt.ProvinceId) + " من " + targetName;
                case EventType.BattleFought:
                    return "معركة في " + ProvinceName(world, evt.ProvinceId) + ": هجوم " + actorName + " على " + targetName;
                case EventType.NationDefeated: return "سقطت عاصمة " + targetName + " في يد " + actorName;
                case EventType.CoalitionFormed: return "تحالف دولي ضد " + targetName;
                case EventType.Coup: return "انقلاب في " + actorName;
                case EventType.Strike: return "إضرابات في " + actorName;
                case EventType.SpyExposed: return "انكشف جاسوس لـ" + actorName + " في " + targetName;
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
            string text = "معركة " + ProvinceName(world, line.ProvinceId) + ": هجوم " + attackerName + " على " + defenderName;
            if (line.Rounds > 1) text += " في " + ArabicText.Digits(line.Rounds) + " اشتباكات";
            text += "، خسائر " + ArabicText.Digits(line.Casualties);
            if (line.Occupied) text += "، واحتلتها " + attackerName;
            else if (!line.Open) text += "، وصمدت " + defenderName;
            return text;
        }

        private static DigestLine OpenBattle(List<DigestLine> lines, SimEvent evt)
        {
            if (lines.Count == 0) return null;
            DigestLine last = lines[lines.Count - 1];
            if (last.Kind != EventType.BattleFought || !last.Open) return null;
            if (last.ProvinceId != evt.ProvinceId || last.Actor != evt.Actor || last.Target != evt.Target) return null;
            if (last.Tick / 1440 != evt.Tick / 1440) return null;   // a new day is a new entry
            return last;
        }

        private static DigestLine RecentBattle(List<DigestLine> lines, int provinceId)
        {
            for (int i = lines.Count - 1; i >= 0 && i >= lines.Count - 3; i--)
            {
                DigestLine line = lines[i];
                if (line.Kind == EventType.BattleFought && line.ProvinceId == provinceId) return line;
            }
            return null;
        }

        private static void CloseOpenBattles(WorldState world, List<DigestLine> lines)
        {
            for (int i = 0; i < lines.Count; i++)
            {
                DigestLine line = lines[i];
                if (line.Kind != EventType.BattleFought || !line.Open) continue;
                line.Open = false;
                line.Text = BattleText(world, line);
            }
        }
    }
}
