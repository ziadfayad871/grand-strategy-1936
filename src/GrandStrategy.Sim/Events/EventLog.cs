using System;
using System.Collections.Generic;
using GrandStrategy.Sim.Serialization;

namespace GrandStrategy.Sim.Events
{
    /// <summary>
    /// The single append-only log. Nothing rewrites history: a save stores the log and reloads it unchanged,
    /// so a question about what happened last week is answered by the same rows that were written last week.
    /// </summary>
    public sealed class EventLog
    {
        private readonly List<SimEvent> _events = new List<SimEvent>();

        public int Count { get { return _events.Count; } }

        public SimEvent this[int index] { get { return _events[index]; } }

        public void Append(SimEvent evt) { _events.Add(evt); }

        public IReadOnlyList<SimEvent> All { get { return _events; } }

        public IEnumerable<SimEvent> Since(long tick)
        {
            for (int i = _events.Count - 1; i >= 0; i--)
            {
                if (_events[i].Tick < tick) yield break;
            }
            for (int i = 0; i < _events.Count; i++)
                if (_events[i].Tick >= tick) yield return _events[i];
        }

        public List<SimEvent> Between(long fromTick, long toTick)
        {
            List<SimEvent> result = new List<SimEvent>();
            for (int i = 0; i < _events.Count; i++)
            {
                SimEvent evt = _events[i];
                if (evt.Tick >= fromTick && evt.Tick <= toTick) result.Add(evt);
            }
            return result;
        }

        public List<SimEvent> ForProvince(int provinceId)
        {
            List<SimEvent> result = new List<SimEvent>();
            for (int i = 0; i < _events.Count; i++)
                if (_events[i].ProvinceId == provinceId) result.Add(_events[i]);
            return result;
        }

        public List<SimEvent> OfType(EventType type)
        {
            List<SimEvent> result = new List<SimEvent>();
            for (int i = 0; i < _events.Count; i++)
                if (_events[i].Type == type) result.Add(_events[i]);
            return result;
        }

        /// <summary>The last N rows a given nation is allowed to see, newest first. Fog of war is applied here.</summary>
        public List<SimEvent> VisibleTo(byte nation, int max)
        {
            List<SimEvent> result = new List<SimEvent>(max);
            for (int i = _events.Count - 1; i >= 0 && result.Count < max; i--)
                if (_events[i].Visibility.IsVisibleTo(nation)) result.Add(_events[i]);
            return result;
        }

        public int CountVisibleTo(byte nation)
        {
            int count = 0;
            for (int i = 0; i < _events.Count; i++) if (_events[i].Visibility.IsVisibleTo(nation)) count++;
            return count;
        }

        public void Write(ByteWriter writer)
        {
            writer.WriteVarUInt((uint)_events.Count);
            for (int i = 0; i < _events.Count; i++)
            {
                SimEvent evt = _events[i];
                writer.WriteInt64(evt.Tick);
                writer.WriteUInt16((ushort)evt.Type);
                writer.WriteByte(evt.Actor);
                writer.WriteByte(evt.Target);
                writer.WriteVarInt(evt.ProvinceId);
                writer.WriteVarInt(evt.ArmyId);
                writer.WriteVarInt(evt.Value);
                writer.WriteVarInt(evt.CauseDecisionId);
                writer.WriteByte((byte)evt.Visibility.Scope);
                writer.WriteByte(evt.Visibility.Nation);
            }
        }

        public static EventLog Read(ByteReader reader)
        {
            EventLog log = new EventLog();
            int count = (int)reader.ReadVarUInt();
            for (int i = 0; i < count; i++)
            {
                long tick = reader.ReadInt64();
                EventType type = (EventType)reader.ReadUInt16();
                byte actor = reader.ReadByte();
                byte target = reader.ReadByte();
                int province = reader.ReadVarInt();
                int army = reader.ReadVarInt();
                int value = reader.ReadVarInt();
                int cause = reader.ReadVarInt();
                VisibilityScope scope = (VisibilityScope)reader.ReadByte();
                byte nation = reader.ReadByte();
                log.Append(new SimEvent(tick, type, actor, target, province, army, value, cause, new Visibility(scope, nation)));
            }
            return log;
        }
    }
}
