using System;
using System.Collections.Generic;
using GrandStrategy.Sim.Ai;
using GrandStrategy.Sim.Events;

namespace GrandStrategy.Sim.World
{
    /// <summary>
    /// Everything that changes. Geography lives in the map file; this is the world on top of it, and the save
    /// file is exactly this object serialized. Two worlds with the same state and the same commands stay identical.
    /// </summary>
    public sealed class WorldState
    {
        public long Tick;
        public bool Paused;
        /// <summary>Set before the game starts. With it off, every cheat command is refused, so a world played
        /// straight can never be edited by one by accident.</summary>
        public bool CheatsEnabled;
        public byte Speed = 2;          // 1..5, the client turns this into real seconds per tick
        /// <summary>Easy / Normal / Hard, chosen before the world starts and stored with it.</summary>
        public byte DifficultyLevel = Difficulty.Normal;
        public ulong RngState;
        public ulong Seed;

        public NationState[] Nations = Array.Empty<NationState>();
        public ProvinceState[] Provinces = Array.Empty<ProvinceState>();
        public List<Army> Armies = new List<Army>();
        public List<Treaty> Treaties = new List<Treaty>();
        public List<War> Wars = new List<War>();
        public List<Alliance> Alliances = new List<Alliance>();
        public List<Organization> Organizations = new List<Organization>();
        public List<GrandStrategy.Sim.Economy.Loan> Loans = new List<GrandStrategy.Sim.Economy.Loan>();
        public List<General> Generals = new List<General>();
        public List<GrandStrategy.Sim.Economy.Sanction> Sanctions = new List<GrandStrategy.Sim.Economy.Sanction>();
        public List<GrandStrategy.Sim.Economy.TradePact> TradePacts = new List<GrandStrategy.Sim.Economy.TradePact>();
        /// <summary>What the press is running with in each country right now.</summary>
        public List<GrandStrategy.Sim.Politics.PressItem> Press = new List<GrandStrategy.Sim.Politics.PressItem>();
        /// <summary>The embassies each nation keeps on another nation's soil. One per pair.</summary>
        public List<GrandStrategy.Sim.Diplomacy.Embassy> Embassies = new List<GrandStrategy.Sim.Diplomacy.Embassy>();
        public List<MilitaryBase> Bases = new List<MilitaryBase>();
        public List<GrandStrategy.Sim.Military.Fleet> Fleets = new List<GrandStrategy.Sim.Military.Fleet>();
        public List<GrandStrategy.Sim.Military.AirWing> AirWings = new List<GrandStrategy.Sim.Military.AirWing>();

        public int NextArmyId = 1;
        public int NextTreatyId = 1;
        public int NextGeneralId = 1;
        public int NextLoanId = 1;
        public int NextBaseId = 1;
        public int NextFleetId = 1;
        public int NextWingId = 1;

        public readonly EventLog Events = new EventLog();
        public readonly DecisionLog Decisions = new DecisionLog();

        public byte PlayerNation;
        public int SelectedProvince = -1;
        /// <summary>The provinces held in a multi-selection, so one order can be given to several at once.
        /// The single selected province is the one the drawer is showing; this is what a batch order acts on.</summary>
        public readonly List<int> SelectedProvinces = new List<int>();

        /// <summary>Tick of the newest checkpoint the host has persisted. Catch-up starts from here.</summary>
        public long LastCheckpointTick;

        /// <summary>Hops from a supply source per province, -1 when cut off. Recomputed, never authored.</summary>
        public int[] SupplyDistance = Array.Empty<int>();

        /// <summary>How each pair of nations stands with the other, -100 (war to the knife) to +100 (union in all
        /// but name). Stored flat: A * Nations.Length + B, and B * Nations.Length + A holds the same value.</summary>
        public sbyte[] Relations = Array.Empty<sbyte>();

        public NationState Nation(byte id) { return id < Nations.Length ? Nations[id] : null; }

        /// <summary>The relation between two nations, 0 when they have never dealt with each other.</summary>
        public int Relation(byte a, byte b)
        {
            if (a == b) return 100;
            int index = a * Nations.Length + b;
            return index >= 0 && index < Relations.Length ? Relations[index] : 0;
        }

        /// <summary>Sets the relation both ways, clamped to what a relation can be.</summary>
        public void SetRelation(byte a, byte b, int value)
        {
            if (a == b) return;
            if (value > 100) value = 100;
            if (value < -100) value = -100;
            int forward = a * Nations.Length + b;
            int backward = b * Nations.Length + a;
            if (forward < 0 || forward >= Relations.Length) return;
            Relations[forward] = (sbyte)value;
            Relations[backward] = (sbyte)value;
        }

        /// <summary>Sizes the relation grid to the nations the world holds.</summary>
        public void ResizeRelations()
        {
            Relations = new sbyte[Nations.Length * Nations.Length];
        }

        /// <summary>The body with this id, or null.</summary>
        public Organization Organization(string id)
        {
            for (int i = 0; i < Organizations.Count; i++)
                if (string.Equals(Organizations[i].Id, id, StringComparison.Ordinal)) return Organizations[i];
            return null;
        }

        /// <summary>Every body this nation belongs to, suspended seats included.</summary>
        public List<Organization> OrganizationsOf(byte nation)
        {
            List<Organization> result = new List<Organization>();
            for (int i = 0; i < Organizations.Count; i++)
                if (Organizations[i].Contains(nation)) result.Add(Organizations[i]);
            return result;
        }

        /// <summary>True while the United Nations has this nation under sanctions.</summary>
        public bool IsSanctioned(byte nation)
        {
            for (int i = 0; i < Organizations.Count; i++)
            {
                Organization organization = Organizations[i];
                if (!organization.CanSanction) continue;
                for (int s = 0; s < organization.Sanctioned.Count; s++)
                    if (organization.Sanctioned[s] == nation) return true;
            }
            return false;
        }

        /// <summary>The bloc this nation belongs to, or null.</summary>
        public Alliance AllianceOf(byte nation)
        {
            for (int i = 0; i < Alliances.Count; i++)
                if (Alliances[i].Contains(nation)) return Alliances[i];
            return null;
        }

        /// <summary>Every nation that answers to this one, in id order. Derived from the world, never stored.</summary>
        public List<byte> SubjectsOf(byte nation)
        {
            List<byte> result = new List<byte>();
            for (int i = 1; i < Nations.Length; i++)
            {
                NationState subject = Nations[i];
                if (subject == null || subject.IsDefeated) continue;
                if (subject.Overlord == nation) result.Add(subject.Id);
            }
            return result;
        }

        /// <summary>The faith most of each nation's people follow, summed over the provinces it owns. Derived
        /// from the map every time a world is created or loaded, so it never has to be saved.</summary>
        public void RecalculateStateReligions()
        {
            int slots = Map.ReligionSlot.Count;
            long[] totals = new long[Nations.Length * slots];
            for (int p = 0; p < Provinces.Length; p++)
            {
                ProvinceState province = Provinces[p];
                if (province.Religion == null) continue;
                int nation = province.Owner;
                if (nation <= 0 || nation >= Nations.Length) continue;
                for (int slot = 0; slot < slots && slot < province.Religion.Length; slot++)
                    totals[nation * slots + slot] += province.Religion[slot] * (long)Math.Max(1, province.Population);
            }
            for (int n = 1; n < Nations.Length; n++)
            {
                int best = 0;
                long bestValue = -1;
                for (int slot = 0; slot < slots; slot++)
                    if (totals[n * slots + slot] > bestValue) { bestValue = totals[n * slots + slot]; best = slot; }
                Nations[n].StateReligion = (byte)best;
            }
        }

        public ProvinceState Province(int id) { return id >= 0 && id < Provinces.Length ? Provinces[id] : null; }

        public Army ArmyById(int id)
        {
            for (int i = 0; i < Armies.Count; i++) if (Armies[i].Id == id) return Armies[i];
            return null;
        }

        public List<Army> ArmiesOf(byte nation)
        {
            List<Army> result = new List<Army>();
            for (int i = 0; i < Armies.Count; i++) if (Armies[i].Nation == nation) result.Add(Armies[i]);
            return result;
        }

        public List<Army> ArmiesIn(int provinceId)
        {
            List<Army> result = new List<Army>();
            for (int i = 0; i < Armies.Count; i++) if (Armies[i].ProvinceId == provinceId) result.Add(Armies[i]);
            return result;
        }

        /// <summary>The running war between two nations, whichever of them started it.</summary>
        public War FindWar(byte a, byte b)
        {
            for (int i = Wars.Count - 1; i >= 0; i--)
            {
                War war = Wars[i];
                if (!war.IsRunning) continue;
                if ((war.Attacker == a && war.Defender == b) || (war.Attacker == b && war.Defender == a)) return war;
            }
            return null;
        }

        /// <summary>Every war a nation is still fighting.</summary>
        public List<War> WarsOf(byte nation)
        {
            List<War> list = new List<War>();
            for (int i = 0; i < Wars.Count; i++)
                if (Wars[i].IsRunning && Wars[i].Involves(nation)) list.Add(Wars[i]);
            return list;
        }

        public Treaty FindTreaty(TreatyKind kind, byte a, byte b)
        {
            for (int i = 0; i < Treaties.Count; i++)
            {
                Treaty treaty = Treaties[i];
                if (treaty.Kind != kind || treaty.IsBroken) continue;
                if ((treaty.A == a && treaty.B == b) || (treaty.A == b && treaty.B == a)) return treaty;
            }
            return null;
        }

        /// <summary>The decision card on the player's desk (0 when there is none), when it landed, and when the last one did.</summary>
        public int PendingCard;
        public long PendingCardSince;
        public long LastCardTick;

        public int CountProvincesOf(byte nation)
        {
            int count = 0;
            for (int i = 0; i < Provinces.Length; i++) if (Provinces[i].Owner == nation) count++;
            return count;
        }

        public int CountControlledBy(byte nation)
        {
            int count = 0;
            for (int i = 0; i < Provinces.Length; i++) if (Provinces[i].Controller == nation) count++;
            return count;
        }

        public long TotalPopulationOf(byte nation)
        {
            long total = 0;
            for (int i = 0; i < Provinces.Length; i++) if (Provinces[i].Owner == nation) total += Provinces[i].Population;
            return total;
        }
    }
}
