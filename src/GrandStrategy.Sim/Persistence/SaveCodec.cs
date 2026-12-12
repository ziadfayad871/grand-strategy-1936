using System.Collections.Generic;
using System;
using GrandStrategy.Sim.Ai;
using GrandStrategy.Sim.Core;
using GrandStrategy.Sim.Events;
using GrandStrategy.Sim.Map;
using GrandStrategy.Sim.Serialization;
using GrandStrategy.Sim.World;

namespace GrandStrategy.Sim.Persistence
{
    /// <summary>
    /// A save is the whole world as bytes: every nation, province, army, treaty, the full event log and the full
    /// decision log. Loading it restores the exact state, so saving anywhere and reloading gives the same future.
    /// </summary>
    public static class SaveCodec
    {
        // 2: provinces carry their Arabic name, so a reloaded campaign still reads as places and not as numbers.
        public const int Version = 39;
        private static readonly byte[] Magic = { (byte)'G', (byte)'S', (byte)'S', (byte)'V' };

        public static byte[] Write(GrandStrategy.Sim.Engine.Simulation simulation)
        {
            WorldState world = simulation.World;
            ByteWriter writer = new ByteWriter(1024 * 1024);
            writer.WriteRaw(Magic);
            writer.WriteUInt16((ushort)Version);
            writer.WriteUInt16(0);
            writer.WriteUInt64(world.Seed);
            writer.WriteUInt64(world.RngState);
            writer.WriteInt64(world.Tick);
            writer.WriteInt64(world.LastCheckpointTick);
            writer.WriteBool(world.Paused);
            writer.WriteBool(world.CheatsEnabled);
            writer.WriteByte(world.DifficultyLevel);
            writer.WriteByte(world.Speed);
            writer.WriteByte(world.PlayerNation);
            writer.WriteVarInt(world.SelectedProvince);
            writer.WriteVarUInt((uint)world.SelectedProvinces.Count);
            for (int i = 0; i < world.SelectedProvinces.Count; i++) writer.WriteVarInt(world.SelectedProvinces[i]);
            writer.WriteVarInt(world.NextArmyId);
            writer.WriteVarInt(world.NextTreatyId);
            writer.WriteVarInt(world.NextGeneralId);
            writer.WriteVarInt(world.NextLoanId);
            writer.WriteVarUInt((uint)world.Sanctions.Count);
            for (int i = 0; i < world.Sanctions.Count; i++)
            {
                writer.WriteByte(world.Sanctions[i].Imposer);
                writer.WriteByte(world.Sanctions[i].Target);
                writer.WriteInt64(world.Sanctions[i].SinceTick);
            }
            writer.WriteVarUInt((uint)world.TradePacts.Count);
            for (int i = 0; i < world.TradePacts.Count; i++)
            {
                writer.WriteByte(world.TradePacts[i].First);
                writer.WriteByte(world.TradePacts[i].Second);
                writer.WriteInt64(world.TradePacts[i].SinceTick);
            }
            writer.WriteVarUInt((uint)world.Loans.Count);
            for (int i = 0; i < world.Loans.Count; i++)
            {
                GrandStrategy.Sim.Economy.Loan loan = world.Loans[i];
                writer.WriteVarInt(loan.Id);
                writer.WriteByte(loan.Lender);
                writer.WriteByte(loan.Borrower);
                writer.WriteVarInt((int)loan.Principal);
                writer.WriteVarInt((int)loan.Outstanding);
                writer.WriteVarInt(loan.RatePermille);
                writer.WriteVarInt(loan.TermMonths);
                writer.WriteVarInt((int)loan.MonthlyPayment);
                writer.WriteVarInt((int)loan.OriginatedTick);
                writer.WriteByte(loan.Kind);
                writer.WriteVarInt(loan.MissedPayments);
                writer.WriteVarInt(loan.ConditionBreaches);
                writer.WriteBool(loan.Defaulted);
            }
            writer.WriteVarInt(world.NextBaseId);
            writer.WriteVarUInt((uint)world.Bases.Count);
            for (int i = 0; i < world.Bases.Count; i++)
            {
                MilitaryBase b = world.Bases[i];
                writer.WriteVarInt(b.Id);
                writer.WriteVarInt(b.ProvinceId);
                writer.WriteByte(b.Owner);
                writer.WriteByte(b.Host);
                writer.WriteByte(b.Kind);
                writer.WriteString(b.Name);
                writer.WriteVarInt((int)b.BuiltTick);
                writer.WriteBool(b.Granted);
            }
            writer.WriteVarInt(world.NextFleetId);
            writer.WriteVarUInt((uint)world.Fleets.Count);
            for (int i = 0; i < world.Fleets.Count; i++)
            {
                GrandStrategy.Sim.Military.Fleet fleet = world.Fleets[i];
                writer.WriteVarInt(fleet.Id);
                writer.WriteByte(fleet.Nation);
                writer.WriteVarInt(fleet.ProvinceId);
                writer.WriteVarInt(fleet.Ships);
                writer.WriteVarInt(fleet.Strength);
                writer.WriteByte(fleet.Mission);
                writer.WriteVarInt(fleet.MoveTarget);
                writer.WriteByte(fleet.MoveProgress);
            }
            writer.WriteVarInt(world.NextWingId);
            writer.WriteVarUInt((uint)world.AirWings.Count);
            for (int i = 0; i < world.AirWings.Count; i++)
            {
                GrandStrategy.Sim.Military.AirWing wing = world.AirWings[i];
                writer.WriteVarInt(wing.Id);
                writer.WriteByte(wing.Nation);
                writer.WriteVarInt(wing.ProvinceId);
                writer.WriteVarInt(wing.Planes);
                writer.WriteByte(wing.Mission);
            }
            writer.WriteVarUInt((uint)world.Nations.Length);
            for (int i = 0; i < world.Nations.Length; i++)
            {
                NationState nation = world.Nations[i];
                writer.WriteByte(nation.Id);
                writer.WriteString(nation.Tag);
                writer.WriteString(nation.Name);
                writer.WriteString(nation.NameArabic);
                writer.WriteVarInt(nation.CapitalProvince);
                writer.WriteVarInt(nation.Treasury);
                writer.WriteVarInt(nation.Manpower);
                writer.WriteByte(nation.Stability);
                for (int f = 0; f < GrandStrategy.Sim.Politics.FactionSystem.Count; f++) writer.WriteByte(nation.FactionMood[f]);
                for (int f = 0; f < GrandStrategy.Sim.Politics.FactionSystem.Count; f++) writer.WriteByte(nation.FactionInfluence[f]);
                writer.WriteByte(nation.WarExhaustion);
                writer.WriteByte(nation.TaxRate);
                writer.WriteByte((byte)nation.Government);
                writer.WriteByte((byte)nation.Subject);
                writer.WriteByte(nation.Overlord);
                writer.WriteByte(nation.PendingDemandFrom);
                writer.WriteInt64(nation.DemandExpiresTick);
                writer.WriteByte(nation.PendingPeaceFrom);
                writer.WriteInt64(nation.PeaceExpiresTick);
                writer.WriteByte(nation.RulingParty);
                for (int party = 0; party < 4; party++) writer.WriteByte(nation.PartyShare[party]);
                writer.WriteInt64(nation.NextElectionTick);
                writer.WriteVarInt(nation.MissilesShort);
                writer.WriteVarInt(nation.MissilesLong);
                writer.WriteByte(nation.NuclearProgress);
                writer.WriteBool(nation.HasWarhead);
                for (int m = 0; m < GrandStrategy.Sim.World.Ministries.Count; m++)
                {
                    Minister minister = nation.Ministers[m];
                    writer.WriteByte(minister == null ? (byte)0 : minister.Competence);
                    writer.WriteByte(minister == null ? (byte)0 : minister.Loyalty);
                }
                writer.WriteDouble(nation.Weights.Aggression);
                writer.WriteDouble(nation.Weights.Caution);
                writer.WriteDouble(nation.Weights.Trade);
                writer.WriteDouble(nation.Weights.Revenge);
                writer.WriteBool(nation.IsPlayer);
                writer.WriteBool(nation.IsHumanControlled);
                writer.WriteBool(nation.IsAway);
                writer.WriteBool(nation.IsDefeated);
                writer.WriteInt64(nation.DefeatedTick);
                writer.WriteVarInt(nation.TreatyBreaks);
                writer.WriteVarInt(nation.AllyBetrayals);
                writer.WriteVarInt(nation.ProvincesTaken);
                writer.WriteVarInt(nation.WarsDeclared);
                writer.WriteByte((byte)nation.Goal.Kind);
                writer.WriteVarInt(nation.Goal.Target);
                writer.WriteInt64(nation.Goal.DeadlineTick);
                writer.WriteBool(nation.GoalAchieved);
                writer.WriteVarInt(nation.TradeIncome);
                writer.WriteRaw(nation.Grievances);
                writer.WriteVarUInt((uint)nation.Allies.Count);
                for (int k = 0; k < nation.Allies.Count; k++) writer.WriteByte(nation.Allies[k]);
                writer.WriteVarUInt((uint)nation.AtWarWith.Count);
                for (int k = 0; k < nation.AtWarWith.Count; k++) writer.WriteByte(nation.AtWarWith[k]);
                writer.WriteBool(nation.Standing.Defend);
                writer.WriteBool(nation.Standing.AttackWhenStronger);
                writer.WriteBool(nation.Standing.RecruitWhenRich);
                writer.WriteByte(nation.Standing.AggressionOverride);
                writer.WriteVarInt(nation.Standing.MinimumGarrison);
                writer.WriteVarInt(nation.Food);
                writer.WriteVarInt(nation.Water);
                writer.WriteVarInt(nation.Goods);
                writer.WriteVarInt(nation.Weapons);
                writer.WriteBool(nation.AutoBuild);
                writer.WriteBool(nation.AutoArmy);
                writer.WriteVarInt(nation.AutoBuildReserve);
                writer.WriteByte(nation.ResearchTech);
                writer.WriteVarInt(nation.ResearchProgress);
                writer.WriteVarUInt((uint)nation.Techs.Count);
                for (int k = 0; k < nation.Techs.Count; k++) writer.WriteByte(nation.Techs[k]);
            }

            writer.WriteVarUInt((uint)world.Provinces.Length);
            for (int i = 0; i < world.Provinces.Length; i++)
            {
                ProvinceState province = world.Provinces[i];
                writer.WriteVarInt(province.Id);
                writer.WriteByte(province.Owner);
                writer.WriteByte(province.Controller);
                writer.WriteByte(province.Fortification);
                writer.WriteByte(province.Unrest);
                writer.WriteByte(province.SupplyLevel);
                writer.WriteVarInt(province.Population);
                writer.WriteVarInt(province.Wealth);
                writer.WriteInt64(province.OccupiedSince);
                writer.WriteByte(province.OccupiedFrom);
                writer.WriteBool(province.IsCapital);
                writer.WriteString(province.NameArabic ?? "");
                writer.WriteString(province.Name ?? "");
                writer.WriteByte(province.Building);
                writer.WriteByte(province.BuildProgress);
                writer.WriteVarInt(province.Food);
                writer.WriteVarInt(province.Water);
                writer.WriteVarInt(province.Goods);
                writer.WriteVarInt(province.Weapons);
                // schools and hospitals: what the people can read and how well they live
                writer.WriteByte(province.Literacy);
                writer.WriteByte(province.Health);
                writer.WriteVarUInt((uint)province.Memory.Count);
                for (int k = 0; k < province.Memory.Count; k++)
                {
                    ProvinceMemoryEntry entry = province.Memory[k];
                    writer.WriteInt64(entry.Tick);
                    writer.WriteByte((byte)entry.Kind);
                    writer.WriteByte(entry.Actor);
                    writer.WriteByte(entry.Victim);
                    writer.WriteVarInt(entry.Value);
                }
                writer.WriteByte(province.ClaimedBy);
                writer.WriteInt64(province.ClaimedSince);
                writer.WriteByte(province.Resistance);
            }

            writer.WriteVarUInt((uint)world.Armies.Count);
            for (int i = 0; i < world.Armies.Count; i++)
            {
                Army army = world.Armies[i];
                writer.WriteVarInt(army.Id);
                writer.WriteByte(army.Nation);
                writer.WriteVarInt(army.ProvinceId);
                writer.WriteVarInt(army.Strength);
                writer.WriteByte(army.Morale);
                writer.WriteByte(army.Supply);
                writer.WriteByte((byte)army.Stance);
                writer.WriteByte((byte)(army.UseRoads ? 1 : 0));
                writer.WriteVarInt(army.MoveTarget);
                writer.WriteByte(army.MoveProgress);
                writer.WriteVarInt(army.GeneralId);
                writer.WriteVarInt(army.Experience);
                writer.WriteInt64(army.CreatedTick);
                writer.WriteVarInt(army.Tanks);
                writer.WriteVarInt(army.Planes);
                writer.WriteVarInt(army.Fuel);
                writer.WriteByte(army.FastPace ? (byte)1 : (byte)0);
                writer.WriteVarInt(army.FrontTile);
            }

            writer.WriteVarUInt((uint)world.Treaties.Count);
            for (int i = 0; i < world.Treaties.Count; i++)
            {
                Treaty treaty = world.Treaties[i];
                writer.WriteVarInt(treaty.Id);
                writer.WriteByte((byte)treaty.Kind);
                writer.WriteByte(treaty.A);
                writer.WriteByte(treaty.B);
                writer.WriteInt64(treaty.SinceTick);
                writer.WriteInt64(treaty.ExpiryTick);
                writer.WriteByte(treaty.BrokenBy);
                writer.WriteInt64(treaty.BrokenTick);
            }

            writer.WriteVarUInt((uint)world.Generals.Count);
            for (int i = 0; i < world.Generals.Count; i++)
            {
                General general = world.Generals[i];
                writer.WriteVarInt(general.Id);
                writer.WriteByte(general.Nation);
                writer.WriteString(general.NameKey);
                writer.WriteByte(general.Skill);
                writer.WriteByte(general.Loyalty);
                writer.WriteVarInt(general.Battles);
                writer.WriteBool(general.Refused);
            }

            writer.WriteVarUInt((uint)world.SupplyDistance.Length);
            for (int i = 0; i < world.SupplyDistance.Length; i++) writer.WriteVarInt(world.SupplyDistance[i]);

            // only the pairs that were ever set: a fresh world writes one zero and reads it back the same
            // counted exactly the way they are written: one line per pair, upper triangle only. Counting the
            // whole symmetric matrix wrote twice the pairs the reader expected and shifted every byte after it.
            int relationPairs = 0;
            for (int a = 0; a < world.Nations.Length; a++)
                for (int b = a + 1; b < world.Nations.Length; b++)
                    if (world.Relations[a * world.Nations.Length + b] != 0) relationPairs++;
            writer.WriteVarUInt((uint)relationPairs);
            for (int a = 0; a < world.Nations.Length; a++)
            {
                for (int b = a + 1; b < world.Nations.Length; b++)
                {
                    sbyte value = world.Relations[a * world.Nations.Length + b];
                    if (value == 0) continue;
                    writer.WriteByte((byte)a);
                    writer.WriteByte((byte)b);
                    writer.WriteByte((byte)(value < 0 ? value + 256 : value));
                }
            }
            // embassies: one pair per line, written after the relations they keep moving
            writer.WriteVarUInt((uint)world.Embassies.Count);
            for (int i = 0; i < world.Embassies.Count; i++)
            {
                writer.WriteByte(world.Embassies[i].Owner);
                writer.WriteByte(world.Embassies[i].Host);
                writer.WriteVarInt((int)world.Embassies[i].SinceTick);
            }

            // what the press is running with, and how often each government has shut it up
            writer.WriteVarUInt((uint)world.Press.Count);
            for (int i = 0; i < world.Press.Count; i++)
            {
                writer.WriteByte(world.Press[i].Nation);
                writer.WriteByte(world.Press[i].Kind);
                writer.WriteVarInt(world.Press[i].Heat);
                writer.WriteVarInt((int)world.Press[i].SinceTick);
            }
            int muzzled = 0;
            for (int n = 1; n < world.Nations.Length; n++) if (world.Nations[n].PressMuzzles > 0) muzzled++;
            writer.WriteVarUInt((uint)muzzled);
            for (int n = 1; n < world.Nations.Length; n++)
            {
                if (world.Nations[n].PressMuzzles <= 0) continue;
                writer.WriteByte((byte)n);
                writer.WriteVarInt(world.Nations[n].PressMuzzles);
            }

            // the money: a rate the player moved, and prices that moved on their own
            int moneyRows = 0;
            for (int n = 1; n < world.Nations.Length; n++)
            {
                NationState row = world.Nations[n];
                bool moved = row.InterestRate != GrandStrategy.Sim.Economy.CentralBank.NeutralRate || row.Inflation != 0 ||
                             row.TariffRate != GrandStrategy.Sim.Economy.Customs.DefaultTariff ||
                             row.EducationSpend != GrandStrategy.Sim.World.Society.DefaultSpend ||
                             row.HealthSpend != GrandStrategy.Sim.World.Society.DefaultSpend;
                if (moved) moneyRows++;
            }
            writer.WriteVarUInt((uint)moneyRows);
            for (int n = 1; n < world.Nations.Length; n++)
            {
                NationState state = world.Nations[n];
                if (state.InterestRate == GrandStrategy.Sim.Economy.CentralBank.NeutralRate && state.Inflation == 0 &&
                    state.TariffRate == GrandStrategy.Sim.Economy.Customs.DefaultTariff &&
                    state.EducationSpend == GrandStrategy.Sim.World.Society.DefaultSpend &&
                    state.HealthSpend == GrandStrategy.Sim.World.Society.DefaultSpend) continue;
                writer.WriteByte((byte)n);
                writer.WriteByte(state.InterestRate);
                writer.WriteVarInt(state.Inflation);
                writer.WriteVarUInt((uint)state.InflationHistory.Count);
                for (int h = 0; h < state.InflationHistory.Count; h++) writer.WriteVarInt(state.InflationHistory[h]);
                writer.WriteByte(state.TariffRate);
                writer.WriteByte(state.EducationSpend);
                writer.WriteByte(state.HealthSpend);
            }

            writer.WriteVarUInt((uint)world.Nations.Length);
            for (int i = 0; i < world.Nations.Length; i++)
            {
                NationState focused = world.Nations[i];
                writer.WriteVarInt(focused != null ? focused.FocusId : 0);
                writer.WriteByte(focused != null ? focused.FocusProgress : (byte)0);
                writer.WriteVarInt(focused != null ? focused.FocusesDone : 0);
            }
            writer.WriteVarUInt((uint)world.Wars.Count);
            for (int i = 0; i < world.Wars.Count; i++)
            {
                War war = world.Wars[i];
                writer.WriteVarInt(war.Id);
                writer.WriteByte(war.Attacker);
                writer.WriteByte(war.Defender);
                writer.WriteInt64(war.StartTick);
                writer.WriteByte((byte)war.Goal);
                writer.WriteVarInt(war.GoalProvince);
                writer.WriteInt64(war.EndTick);
            }
            foreach (NationState nation in world.Nations)
            {
                writer.WriteBool(nation != null && nation.FrontActive);
                writer.WriteVarUInt((uint)(nation == null ? 0 : nation.FrontTiles.Count));
                if (nation != null) foreach (int tile in nation.FrontTiles) writer.WriteVarInt(tile);
            }
            world.Events.Write(writer);
            world.Decisions.Write(writer);

            byte[] body = writer.ToArray();
            ulong checksum = Hashing.Fnv1a64(body);
            ByteWriter final = new ByteWriter(body.Length + 8);
            final.WriteRaw(body);
            final.WriteUInt64(checksum);
            return final.ToArray();
        }

        public static WorldState ReadWorld(byte[] bytes, ProvinceMap map)
        {
            if (bytes == null || bytes.Length < 24) throw new InvalidOperationException("save file is too small");
            if (bytes[0] != Magic[0] || bytes[1] != Magic[1] || bytes[2] != Magic[2] || bytes[3] != Magic[3])
                throw new InvalidOperationException("not a GSSV save file");
            byte[] body = new byte[bytes.Length - 8];
            Buffer.BlockCopy(bytes, 0, body, 0, body.Length);
            ulong expected = BitConverter.ToUInt64(new byte[]
            {
                bytes[bytes.Length - 8], bytes[bytes.Length - 7], bytes[bytes.Length - 6], bytes[bytes.Length - 5],
                bytes[bytes.Length - 4], bytes[bytes.Length - 3], bytes[bytes.Length - 2], bytes[bytes.Length - 1]
            }, 0);
            if (Hashing.Fnv1a64(body) != expected) throw new InvalidOperationException("save file checksum mismatch");

            ByteReader reader = new ByteReader(bytes);
            reader.ReadRaw(4);
            int version = reader.ReadUInt16();
            if (version < 1 || version > Version) throw new InvalidOperationException("unsupported save version " + version);
            reader.ReadUInt16();

            WorldState world = new WorldState();
            world.Seed = reader.ReadUInt64();
            world.RngState = reader.ReadUInt64();
            world.Tick = reader.ReadInt64();
            world.LastCheckpointTick = reader.ReadInt64();
            world.Paused = reader.ReadBool();
            if (version >= 14) world.CheatsEnabled = reader.ReadBool();
            if (version >= 24) world.DifficultyLevel = reader.ReadByte();
            world.Speed = reader.ReadByte();
            world.PlayerNation = reader.ReadByte();
            world.SelectedProvince = reader.ReadVarInt();
            if (version >= 8)
            {
                int selectionCount = (int)reader.ReadVarUInt();
                for (int i = 0; i < selectionCount; i++) world.SelectedProvinces.Add(reader.ReadVarInt());
            }
            world.NextArmyId = reader.ReadVarInt();
            world.NextTreatyId = reader.ReadVarInt();
            world.NextGeneralId = reader.ReadVarInt();
            if (version >= 15)
            {
                world.NextLoanId = reader.ReadVarInt();
                if (version >= 23)
                {
                    int sanctionCount = (int)reader.ReadVarUInt();
                    for (int i = 0; i < sanctionCount; i++)
                    {
                        world.Sanctions.Add(new GrandStrategy.Sim.Economy.Sanction
                        {
                            Imposer = reader.ReadByte(),
                            Target = reader.ReadByte(),
                            SinceTick = reader.ReadInt64()
                        });
                    }
                    int pactCount = (int)reader.ReadVarUInt();
                    for (int i = 0; i < pactCount; i++)
                    {
                        world.TradePacts.Add(new GrandStrategy.Sim.Economy.TradePact
                        {
                            First = reader.ReadByte(),
                            Second = reader.ReadByte(),
                            SinceTick = reader.ReadInt64()
                        });
                    }
                }
                int loanCount = (int)reader.ReadVarUInt();
                for (int i = 0; i < loanCount; i++)
                {
                    world.Loans.Add(new GrandStrategy.Sim.Economy.Loan
                    {
                        Id = reader.ReadVarInt(),
                        Lender = reader.ReadByte(),
                        Borrower = reader.ReadByte(),
                        Principal = reader.ReadVarInt(),
                        Outstanding = reader.ReadVarInt(),
                        RatePermille = reader.ReadVarInt(),
                        TermMonths = reader.ReadVarInt(),
                        MonthlyPayment = reader.ReadVarInt(),
                        OriginatedTick = reader.ReadVarInt(),
                        Kind = reader.ReadByte(),
                        MissedPayments = reader.ReadVarInt(),
                        ConditionBreaches = reader.ReadVarInt(),
                        Defaulted = reader.ReadBool()
                    });
                }
            }
            if (version >= 16)
            {
                world.NextBaseId = reader.ReadVarInt();
                int baseCount = (int)reader.ReadVarUInt();
                for (int i = 0; i < baseCount; i++)
                {
                    world.Bases.Add(new MilitaryBase
                    {
                        Id = reader.ReadVarInt(),
                        ProvinceId = reader.ReadVarInt(),
                        Owner = reader.ReadByte(),
                        Host = reader.ReadByte(),
                        Kind = reader.ReadByte(),
                        Name = reader.ReadString(),
                        BuiltTick = reader.ReadVarInt(),
                        Granted = reader.ReadBool()
                    });
                }
            }
            if (version >= 17)
            {
                world.NextFleetId = reader.ReadVarInt();
                int fleetCount = (int)reader.ReadVarUInt();
                for (int i = 0; i < fleetCount; i++)
                {
                    world.Fleets.Add(new GrandStrategy.Sim.Military.Fleet
                    {
                        Id = reader.ReadVarInt(),
                        Nation = reader.ReadByte(),
                        ProvinceId = reader.ReadVarInt(),
                        Ships = reader.ReadVarInt(),
                        Strength = reader.ReadVarInt(),
                        Mission = reader.ReadByte(),
                        MoveTarget = reader.ReadVarInt(),
                        MoveProgress = reader.ReadByte()
                    });
                }
            }
            if (version >= 18)
            {
                world.NextWingId = reader.ReadVarInt();
                int wingCount = (int)reader.ReadVarUInt();
                for (int i = 0; i < wingCount; i++)
                {
                    world.AirWings.Add(new GrandStrategy.Sim.Military.AirWing
                    {
                        Id = reader.ReadVarInt(),
                        Nation = reader.ReadByte(),
                        ProvinceId = reader.ReadVarInt(),
                        Planes = reader.ReadVarInt(),
                        Mission = reader.ReadByte()
                    });
                }
            }

            int nationCount = (int)reader.ReadVarUInt();
            world.Nations = new NationState[nationCount];
            for (int i = 0; i < nationCount; i++)
            {
                NationState nation = new NationState();
                nation.Id = reader.ReadByte();
                nation.Tag = reader.ReadString();
                nation.Name = reader.ReadString();
                nation.NameArabic = reader.ReadString();
                nation.CapitalProvince = reader.ReadVarInt();
                nation.Treasury = reader.ReadVarInt();
                nation.Manpower = reader.ReadVarInt();
                nation.Stability = reader.ReadByte();
                if (version >= 38)
                {
                    for (int f = 0; f < GrandStrategy.Sim.Politics.FactionSystem.Count; f++) nation.FactionMood[f] = reader.ReadByte();
                    for (int f = 0; f < GrandStrategy.Sim.Politics.FactionSystem.Count; f++) nation.FactionInfluence[f] = reader.ReadByte();
                }
                nation.WarExhaustion = reader.ReadByte();
                nation.TaxRate = reader.ReadByte();
                nation.Government = version >= 5 ? (Government)reader.ReadByte() : Government.Monarchy;
                if (version >= 7)
                {
                    nation.Subject = (SubjectKind)reader.ReadByte();
                    nation.Overlord = reader.ReadByte();
                }
                if (version >= 11) nation.PendingDemandFrom = reader.ReadByte();
                if (version >= 12) nation.DemandExpiresTick = reader.ReadInt64();
                if (version >= 13)
                {
                    nation.PendingPeaceFrom = reader.ReadByte();
                    nation.PeaceExpiresTick = reader.ReadInt64();
                }
                if (version >= 21)
                {
                    nation.RulingParty = reader.ReadByte();
                    for (int party = 0; party < 4; party++) nation.PartyShare[party] = reader.ReadByte();
                    nation.NextElectionTick = reader.ReadInt64();
                }
                if (version >= 22)
                {
                    nation.MissilesShort = reader.ReadVarInt();
                    nation.MissilesLong = reader.ReadVarInt();
                }
                if (version >= 9)
                {
                    nation.NuclearProgress = reader.ReadByte();
                    nation.HasWarhead = reader.ReadBool();
                }
                for (int m = 0; m < GrandStrategy.Sim.World.Ministries.Count; m++)
                {
                    byte competence = version >= 6 ? reader.ReadByte() : (byte)50;
                    byte loyalty = version >= 6 ? reader.ReadByte() : (byte)50;
                    nation.Ministers[m] = new Minister(competence, loyalty);
                }
                nation.Weights = new NationWeights(reader.ReadDouble(), reader.ReadDouble(), reader.ReadDouble(), reader.ReadDouble());
                nation.IsPlayer = reader.ReadBool();
                nation.IsHumanControlled = reader.ReadBool();
                nation.IsAway = reader.ReadBool();
                nation.IsDefeated = reader.ReadBool();
                nation.DefeatedTick = reader.ReadInt64();
                nation.TreatyBreaks = reader.ReadVarInt();
                nation.AllyBetrayals = reader.ReadVarInt();
                nation.ProvincesTaken = reader.ReadVarInt();
                nation.WarsDeclared = reader.ReadVarInt();
                nation.Goal = new ScenarioGoal((GoalKind)reader.ReadByte(), reader.ReadVarInt(), reader.ReadInt64());
                nation.GoalAchieved = reader.ReadBool();
                nation.TradeIncome = version >= 4 ? reader.ReadVarInt() : 0;
                byte[] grievances = reader.ReadRaw(256);
                Array.Copy(grievances, nation.Grievances, 256);
                int allies = (int)reader.ReadVarUInt();
                for (int k = 0; k < allies; k++) nation.Allies.Add(reader.ReadByte());
                int enemies = (int)reader.ReadVarUInt();
                for (int k = 0; k < enemies; k++) nation.AtWarWith.Add(reader.ReadByte());
                nation.Standing = new StandingOrders
                {
                    Defend = reader.ReadBool(),
                    AttackWhenStronger = reader.ReadBool(),
                    RecruitWhenRich = reader.ReadBool(),
                    AggressionOverride = reader.ReadByte(),
                    MinimumGarrison = reader.ReadVarInt()
                };
                if (version >= 3)
                {
                    nation.Food = reader.ReadVarInt();
                    nation.Water = reader.ReadVarInt();
                    nation.Goods = reader.ReadVarInt();
                    nation.Weapons = reader.ReadVarInt();
                    nation.AutoBuild = reader.ReadBool();
                    nation.AutoArmy = reader.ReadBool();
                    nation.AutoBuildReserve = reader.ReadVarInt();
                }
                if (version >= 19)
                {
                    nation.ResearchTech = reader.ReadByte();
                    nation.ResearchProgress = reader.ReadVarInt();
                    int techCount = (int)reader.ReadVarUInt();
                    for (int k = 0; k < techCount; k++) nation.Techs.Add(reader.ReadByte());
                }
                world.Nations[i] = nation;
            }

            int provinceCount = (int)reader.ReadVarUInt();
            world.Provinces = new ProvinceState[provinceCount];
            for (int i = 0; i < provinceCount; i++)
            {
                ProvinceState province = new ProvinceState();
                province.Id = reader.ReadVarInt();
                province.Owner = reader.ReadByte();
                province.Controller = reader.ReadByte();
                province.Fortification = reader.ReadByte();
                province.Unrest = reader.ReadByte();
                province.SupplyLevel = reader.ReadByte();
                province.Population = reader.ReadVarInt();
                province.Wealth = reader.ReadVarInt();
                province.OccupiedSince = reader.ReadInt64();
                province.OccupiedFrom = reader.ReadByte();
                province.IsCapital = reader.ReadBool();
                if (version >= 2) province.NameArabic = reader.ReadString();
                if (version >= 20) province.Name = reader.ReadString();
                // a save written before the English name was stored, or a world built without one, reads it from the map
                if (string.IsNullOrEmpty(province.Name) && map != null && province.Id >= 0 && province.Id < map.ProvinceCount)
                    province.Name = map.Provinces[province.Id].Name;
                // religion is map data, not save data: copy it back from the map the save was loaded with
                if (map != null && province.Id >= 0 && province.Id < map.ProvinceCount && map.Provinces[province.Id].Religion != null)
                    province.Religion = (byte[])map.Provinces[province.Id].Religion.Clone();
                if (version >= 3)
                {
                    province.Building = reader.ReadByte();
                    province.BuildProgress = reader.ReadByte();
                    province.Food = reader.ReadVarInt();
                    province.Water = reader.ReadVarInt();
                    province.Goods = reader.ReadVarInt();
                    province.Weapons = reader.ReadVarInt();
                }
                if (version >= 31)
                {
                    province.Literacy = reader.ReadByte();
                    province.Health = reader.ReadByte();
                }
                int memory = (int)reader.ReadVarUInt();
                for (int k = 0; k < memory; k++)
                {
                    long tick = reader.ReadInt64();
                    ProvinceMemoryKind kind = (ProvinceMemoryKind)reader.ReadByte();
                    byte actor = reader.ReadByte();
                    byte victim = reader.ReadByte();
                    int value = reader.ReadVarInt();
                    province.Memory.Add(new ProvinceMemoryEntry(tick, kind, actor, victim, value));
                }
                if (version >= 32)
                {
                    province.ClaimedBy = reader.ReadByte();
                    province.ClaimedSince = reader.ReadInt64();
                }
                if (version >= 34) province.Resistance = reader.ReadByte();
                world.Provinces[i] = province;
            }

            int armyCount = (int)reader.ReadVarUInt();
            for (int i = 0; i < armyCount; i++)
            {
                Army army = new Army();
                army.Id = reader.ReadVarInt();
                army.Nation = reader.ReadByte();
                army.ProvinceId = reader.ReadVarInt();
                army.Strength = reader.ReadVarInt();
                army.Morale = reader.ReadByte();
                army.Supply = reader.ReadByte();
                army.Stance = (ArmyStance)reader.ReadByte();
                army.UseRoads = version < 37 || reader.ReadByte() != 0;
                army.MoveTarget = reader.ReadVarInt();
                army.MoveProgress = reader.ReadByte();
                army.GeneralId = reader.ReadVarInt();
                army.Experience = reader.ReadVarInt();
                army.CreatedTick = reader.ReadInt64();
                if (version >= 10)
                {
                    army.Tanks = reader.ReadVarInt();
                    army.Planes = reader.ReadVarInt();
                }
                // an army from an older save has no fuel recorded: it starts full rather than dry
                army.Fuel = version >= 36 ? reader.ReadVarInt() : Army.FuelCapacity;
                army.FastPace = version >= 36 && reader.ReadByte() != 0;
                if (version >= 39) army.FrontTile = reader.ReadVarInt();
                world.Armies.Add(army);
            }

            int treatyCount = (int)reader.ReadVarUInt();
            for (int i = 0; i < treatyCount; i++)
            {
                Treaty treaty = new Treaty();
                treaty.Id = reader.ReadVarInt();
                treaty.Kind = (TreatyKind)reader.ReadByte();
                treaty.A = reader.ReadByte();
                treaty.B = reader.ReadByte();
                treaty.SinceTick = reader.ReadInt64();
                treaty.ExpiryTick = reader.ReadInt64();
                treaty.BrokenBy = reader.ReadByte();
                treaty.BrokenTick = reader.ReadInt64();
                world.Treaties.Add(treaty);
            }

            int generalCount = (int)reader.ReadVarUInt();
            for (int i = 0; i < generalCount; i++)
            {
                General general = new General();
                general.Id = reader.ReadVarInt();
                general.Nation = reader.ReadByte();
                general.NameKey = reader.ReadString();
                general.Skill = reader.ReadByte();
                general.Loyalty = reader.ReadByte();
                general.Battles = reader.ReadVarInt();
                general.Refused = reader.ReadBool();
                world.Generals.Add(general);
            }

            int supplyCount = (int)reader.ReadVarUInt();
            world.SupplyDistance = new int[supplyCount];
            for (int i = 0; i < supplyCount; i++) world.SupplyDistance[i] = reader.ReadVarInt();

            if (version >= 25)
            {
                world.ResizeRelations();
                int relationPairs = (int)reader.ReadVarUInt();
                for (int i = 0; i < relationPairs; i++)
                {
                    byte a = reader.ReadByte();
                    byte b = reader.ReadByte();
                    int raw = reader.ReadByte();
                    world.SetRelation(a, b, raw > 127 ? raw - 256 : raw);
                }
            }

            if (version >= 26)
            {
                int embassyCount = (int)reader.ReadVarUInt();
                for (int i = 0; i < embassyCount; i++)
                {
                    byte owner = reader.ReadByte();
                    byte host = reader.ReadByte();
                    long since = reader.ReadVarInt();
                    world.Embassies.Add(new GrandStrategy.Sim.Diplomacy.Embassy { Owner = owner, Host = host, SinceTick = since });
                }
            }

            if (version >= 27)
            {
                int storyCount = (int)reader.ReadVarUInt();
                for (int i = 0; i < storyCount; i++)
                {
                    byte nation = reader.ReadByte();
                    byte kind = reader.ReadByte();
                    int heat = reader.ReadVarInt();
                    long since = reader.ReadVarInt();
                    world.Press.Add(new GrandStrategy.Sim.Politics.PressItem { Nation = nation, Kind = kind, Heat = heat, SinceTick = since });
                }
                int muzzledCount = (int)reader.ReadVarUInt();
                for (int i = 0; i < muzzledCount; i++)
                {
                    byte nation = reader.ReadByte();
                    int muzzles = reader.ReadVarInt();
                    NationState state = world.Nation(nation);
                    if (state != null) state.PressMuzzles = muzzles;
                }
            }

            if (version >= 28)
            {
                int moneyCount = (int)reader.ReadVarUInt();
                for (int i = 0; i < moneyCount; i++)
                {
                    byte nation = reader.ReadByte();
                    byte rate = reader.ReadByte();
                    int inflation = reader.ReadVarInt();
                    byte tariff = GrandStrategy.Sim.Economy.Customs.DefaultTariff;
                    byte education = GrandStrategy.Sim.World.Society.DefaultSpend;
                    byte health = GrandStrategy.Sim.World.Society.DefaultSpend;
                    NationState state = world.Nation(nation);
                    if (version >= 29)
                    {
                        int historyCount = (int)reader.ReadVarUInt();
                        List<int> history = new List<int>();
                        for (int h = 0; h < historyCount; h++) history.Add(reader.ReadVarInt());
                        if (state != null)
                        {
                            state.InflationHistory.Clear();
                            state.InflationHistory.AddRange(history);
                        }
                    }
                    // the tariff byte is read before the null check: the stream must advance either way
                    if (version >= 30) tariff = reader.ReadByte();
                    if (version >= 31) { education = reader.ReadByte(); health = reader.ReadByte(); }
                    if (state == null) continue;
                    state.InterestRate = rate;
                    state.Inflation = inflation;
                    if (version >= 30) state.TariffRate = tariff;
                    if (version >= 31) { state.EducationSpend = education; state.HealthSpend = health; }
                }
            }

            if (version >= 35)
            {
                int focusCount = (int)reader.ReadVarUInt();
                for (int i = 0; i < focusCount; i++)
                {
                    int focusId = reader.ReadVarInt();
                    byte focusProgress = reader.ReadByte();
                    int focusesDone = reader.ReadVarInt();
                    NationState focused = i < world.Nations.Length ? world.Nations[i] : null;
                    if (focused == null) continue;
                    focused.FocusId = focusId;
                    focused.FocusProgress = focusProgress;
                    focused.FocusesDone = focusesDone;
                }
            }

            if (version >= 33)
            {
                int warCount = (int)reader.ReadVarUInt();
                for (int i = 0; i < warCount; i++)
                {
                    War war = new War();
                    war.Id = reader.ReadVarInt();
                    war.Attacker = reader.ReadByte();
                    war.Defender = reader.ReadByte();
                    war.StartTick = reader.ReadInt64();
                    war.Goal = (WarGoal)reader.ReadByte();
                    war.GoalProvince = reader.ReadVarInt();
                    war.EndTick = reader.ReadInt64();
                    world.Wars.Add(war);
                }
            }

            if (version >= 39)
            {
                foreach (NationState nation in world.Nations)
                {
                    nation.FrontActive = reader.ReadBool();
                    int tiles = (int)reader.ReadVarUInt();
                    if (tiles < 0 || tiles > Military.FrontSystem.MaxTiles) throw new InvalidOperationException("invalid front size");
                    for (int j = 0; j < tiles; j++) nation.FrontTiles.Add(reader.ReadVarInt());
                }
            }
            EventLog events = EventLog.Read(reader);
            for (int i = 0; i < events.Count; i++) world.Events.Append(events[i]);
            DecisionLog decisions = DecisionLog.Read(reader);
            for (int i = 0; i < decisions.Count; i++) world.Decisions.Add(decisions.All[i]);
            // the blocs are era data, not save data: rebuilt from the same table the world was created with
            if (map != null)
            {
                world.Alliances = Alliances.Build(map);
                world.Organizations = Organizations.Build(map);
            }
            world.RecalculateStateReligions();
            return world;
        }
    }
}
