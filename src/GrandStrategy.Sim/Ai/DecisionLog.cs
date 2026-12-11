using System;
using System.Collections.Generic;
using GrandStrategy.Sim.Serialization;

namespace GrandStrategy.Sim.Ai
{
    /// <summary>
    /// Every scored decision, persisted. This is the game's memory of why: it is written by the AI, read by the
    /// explanation panel, the campaign book and the defeat analysis, and it is never edited after the fact.
    /// </summary>
    public sealed class DecisionLog
    {
        private readonly List<DecisionRecord> _records = new List<DecisionRecord>();
        private readonly Dictionary<int, DecisionRecord> _byId = new Dictionary<int, DecisionRecord>();
        private readonly Dictionary<byte, List<DecisionRecord>> _byNation = new Dictionary<byte, List<DecisionRecord>>();

        public int Count { get { return _records.Count; } }
        public IReadOnlyList<DecisionRecord> All { get { return _records; } }

        public int NextId { get; set; }

        public void Add(DecisionRecord record)
        {
            if (record.Id <= 0) record.Id = ++NextId;
            else if (record.Id > NextId) NextId = record.Id;
            _records.Add(record);
            _byId[record.Id] = record;
            List<DecisionRecord> list;
            if (!_byNation.TryGetValue(record.Nation, out list))
            {
                list = new List<DecisionRecord>();
                _byNation[record.Nation] = list;
            }
            list.Add(record);
        }

        public DecisionRecord ById(int id)
        {
            DecisionRecord record;
            return _byId.TryGetValue(id, out record) ? record : null;
        }

        public List<DecisionRecord> ForNation(byte nation)
        {
            List<DecisionRecord> list;
            return _byNation.TryGetValue(nation, out list) ? list : new List<DecisionRecord>();
        }

        /// <summary>The newest decision this nation took that concerned the given nation, which is what the player asks about.</summary>
        public DecisionRecord LatestAgainst(byte nation, byte target, ActionType action)
        {
            List<DecisionRecord> list = ForNation(nation);
            for (int i = list.Count - 1; i >= 0; i--)
                if (list[i].TargetNation == target && (action == ActionType.Idle || list[i].Action == action)) return list[i];
            return null;
        }

        public DecisionRecord LatestFor(byte nation)
        {
            List<DecisionRecord> list = ForNation(nation);
            return list.Count == 0 ? null : list[list.Count - 1];
        }

        public List<DecisionRecord> Between(long fromTick, long toTick)
        {
            List<DecisionRecord> result = new List<DecisionRecord>();
            for (int i = 0; i < _records.Count; i++)
                if (_records[i].Tick >= fromTick && _records[i].Tick <= toTick) result.Add(_records[i]);
            return result;
        }

        public void Write(ByteWriter writer)
        {
            writer.WriteVarUInt((uint)_records.Count);
            for (int i = 0; i < _records.Count; i++)
            {
                DecisionRecord r = _records[i];
                writer.WriteVarInt(r.Id);
                writer.WriteInt64(r.Tick);
                writer.WriteByte(r.Nation);
                writer.WriteByte((byte)r.Action);
                writer.WriteByte(r.TargetNation);
                writer.WriteVarInt(r.TargetProvince);
                writer.WriteSingle((float)r.Score);
                writer.WriteSingle((float)r.WeightAggression);
                writer.WriteSingle((float)r.WeightCaution);
                writer.WriteSingle((float)r.WeightTrade);
                writer.WriteSingle((float)r.WeightRevenge);
                writer.WriteBool(r.Chosen);
                writer.WriteVarUInt((uint)r.Factors.Length);
                for (int k = 0; k < r.Factors.Length; k++)
                {
                    writer.WriteByte((byte)r.Factors[k].Factor);
                    writer.WriteSingle((float)r.Factors[k].RawValue);
                    writer.WriteSingle((float)r.Factors[k].Weight);
                    writer.WriteSingle((float)r.Factors[k].Points);
                }
                writer.WriteVarUInt((uint)r.Alternatives.Length);
                for (int k = 0; k < r.Alternatives.Length; k++)
                {
                    writer.WriteByte((byte)r.Alternatives[k].Action);
                    writer.WriteByte(r.Alternatives[k].TargetNation);
                    writer.WriteVarInt(r.Alternatives[k].TargetProvince);
                    writer.WriteSingle((float)r.Alternatives[k].Score);
                }
            }
        }

        public static DecisionLog Read(ByteReader reader)
        {
            DecisionLog log = new DecisionLog();
            int count = (int)reader.ReadVarUInt();
            for (int i = 0; i < count; i++)
            {
                DecisionRecord r = new DecisionRecord();
                r.Id = reader.ReadVarInt();
                r.Tick = reader.ReadInt64();
                r.Nation = reader.ReadByte();
                r.Action = (ActionType)reader.ReadByte();
                r.TargetNation = reader.ReadByte();
                r.TargetProvince = reader.ReadVarInt();
                r.Score = reader.ReadSingle();
                r.WeightAggression = reader.ReadSingle();
                r.WeightCaution = reader.ReadSingle();
                r.WeightTrade = reader.ReadSingle();
                r.WeightRevenge = reader.ReadSingle();
                r.Chosen = reader.ReadBool();
                int factors = (int)reader.ReadVarUInt();
                r.Factors = new ScoreContribution[factors];
                for (int k = 0; k < factors; k++)
                {
                    ScoreFactor factor = (ScoreFactor)reader.ReadByte();
                    double raw = reader.ReadSingle();
                    double weight = reader.ReadSingle();
                    double points = reader.ReadSingle();
                    r.Factors[k] = new ScoreContribution(factor, raw, weight, points);
                }
                int alternatives = (int)reader.ReadVarUInt();
                r.Alternatives = new ScoredAlternative[alternatives];
                for (int k = 0; k < alternatives; k++)
                {
                    ActionType action = (ActionType)reader.ReadByte();
                    byte target = reader.ReadByte();
                    int province = reader.ReadVarInt();
                    double score = reader.ReadSingle();
                    r.Alternatives[k] = new ScoredAlternative(action, target, province, score);
                }
                log.Add(r);
            }
            return log;
        }
    }
}
