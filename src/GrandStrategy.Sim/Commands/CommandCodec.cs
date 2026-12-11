using System;
using System.Collections.Generic;
using GrandStrategy.Sim.Serialization;

namespace GrandStrategy.Sim.Commands
{
    /// <summary>Commands on the wire. One batch is one player action group; the server stores the bytes verbatim.</summary>
    public static class CommandCodec
    {
        public const byte Version = 1;

        public static byte[] Encode(SimCommand command)
        {
            ByteWriter writer = new ByteWriter(32);
            Write(writer, command);
            return writer.ToArray();
        }

        public static byte[] EncodeBatch(IList<SimCommand> commands)
        {
            ByteWriter writer = new ByteWriter(32 * (commands.Count + 1));
            writer.WriteByte(Version);
            writer.WriteVarUInt((uint)commands.Count);
            for (int i = 0; i < commands.Count; i++) Write(writer, commands[i]);
            return writer.ToArray();
        }

        public static SimCommand Decode(byte[] bytes)
        {
            ByteReader reader = new ByteReader(bytes);
            return Read(reader);
        }

        public static List<SimCommand> DecodeBatch(byte[] bytes)
        {
            ByteReader reader = new ByteReader(bytes);
            byte version = reader.ReadByte();
            if (version != Version) throw new InvalidOperationException("unknown command batch version " + version);
            int count = (int)reader.ReadVarUInt();
            List<SimCommand> commands = new List<SimCommand>(count);
            for (int i = 0; i < count; i++) commands.Add(Read(reader));
            return commands;
        }

        private static void Write(ByteWriter writer, SimCommand command)
        {
            writer.WriteUInt16((ushort)command.Type);
            writer.WriteByte(command.Actor);
            writer.WriteByte(command.TargetNation);
            writer.WriteVarInt(command.ProvinceId);
            writer.WriteVarInt(command.ArmyId);
            writer.WriteVarInt(command.Amount);
            writer.WriteInt64(command.IssuedTick);
            writer.WriteVarInt(command.TextId);
        }

        private static SimCommand Read(ByteReader reader)
        {
            CommandType type = (CommandType)reader.ReadUInt16();
            byte actor = reader.ReadByte();
            byte target = reader.ReadByte();
            int province = reader.ReadVarInt();
            int army = reader.ReadVarInt();
            int amount = reader.ReadVarInt();
            long tick = reader.ReadInt64();
            int text = reader.ReadVarInt();
            return new SimCommand(type, actor, tick, target, province, army, amount, text);
        }
    }
}
