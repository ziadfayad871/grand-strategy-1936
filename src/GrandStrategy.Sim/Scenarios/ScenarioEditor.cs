using System;
using System.Collections.Generic;
using System.Text;
using GrandStrategy.Sim.Serialization;
using GrandStrategy.Sim.World;

namespace GrandStrategy.Sim.Scenarios
{
    public sealed class ScenarioProvinceOverride
    {
        public int ProvinceId;
        public byte Owner;
    }

    /// <summary>
    /// A scenario is a starting world described as data: the era, the seed, who the player is, and the province
    /// ownership changes the author made. It serializes to a short code that can be shared as a link, and it is
    /// applied by the same code that creates a normal world, so a shared scenario is exactly reproducible.
    /// </summary>
    public sealed class ScenarioDefinition
    {
        public string Name = "";
        public string Era = "1936";
        public ulong Seed = 1936;
        public byte PlayerNation = 1;
        public List<ScenarioProvinceOverride> Overrides = new List<ScenarioProvinceOverride>();
        public List<byte> HumanNations = new List<byte>();
    }

    public static class ScenarioCodec
    {
        private const byte Version = 1;

        /// <summary>Compact binary, then URL-safe base64: short enough to paste into a chat as a link.</summary>
        public static string Encode(ScenarioDefinition scenario)
        {
            ByteWriter writer = new ByteWriter(256);
            writer.WriteByte(Version);
            writer.WriteString(scenario.Name);
            writer.WriteString(scenario.Era);
            writer.WriteUInt64(scenario.Seed);
            writer.WriteByte(scenario.PlayerNation);
            writer.WriteVarUInt((uint)scenario.Overrides.Count);
            for (int i = 0; i < scenario.Overrides.Count; i++)
            {
                writer.WriteVarInt(scenario.Overrides[i].ProvinceId);
                writer.WriteByte(scenario.Overrides[i].Owner);
            }
            writer.WriteVarUInt((uint)scenario.HumanNations.Count);
            for (int i = 0; i < scenario.HumanNations.Count; i++) writer.WriteByte(scenario.HumanNations[i]);
            return ToBase64Url(writer.ToArray());
        }

        public static ScenarioDefinition Decode(string code)
        {
            byte[] bytes = FromBase64Url(code);
            ByteReader reader = new ByteReader(bytes);
            byte version = reader.ReadByte();
            if (version != Version) throw new InvalidOperationException("unsupported scenario code version " + version);
            ScenarioDefinition scenario = new ScenarioDefinition();
            scenario.Name = reader.ReadString();
            scenario.Era = reader.ReadString();
            scenario.Seed = reader.ReadUInt64();
            scenario.PlayerNation = reader.ReadByte();
            int overrides = (int)reader.ReadVarUInt();
            for (int i = 0; i < overrides; i++)
                scenario.Overrides.Add(new ScenarioProvinceOverride { ProvinceId = reader.ReadVarInt(), Owner = reader.ReadByte() });
            int humans = (int)reader.ReadVarUInt();
            for (int i = 0; i < humans; i++) scenario.HumanNations.Add(reader.ReadByte());
            return scenario;
        }

        /// <summary>The share link. The host serves this path; the code is the whole scenario.</summary>
        public static string ShareLink(string baseUrl, ScenarioDefinition scenario)
        {
            return baseUrl.TrimEnd('/') + "/scenario/" + Encode(scenario);
        }

        public static void Apply(WorldState world, ScenarioDefinition scenario)
        {
            for (int i = 0; i < scenario.Overrides.Count; i++)
            {
                ScenarioProvinceOverride change = scenario.Overrides[i];
                if (change.ProvinceId < 0 || change.ProvinceId >= world.Provinces.Length) continue;
                world.Provinces[change.ProvinceId].Owner = change.Owner;
                world.Provinces[change.ProvinceId].Controller = change.Owner;
            }
            world.PlayerNation = scenario.PlayerNation;
            for (int i = 0; i < scenario.HumanNations.Count; i++)
            {
                NationState nation = world.Nation(scenario.HumanNations[i]);
                if (nation != null) nation.IsHumanControlled = true;
            }
        }

        private static string ToBase64Url(byte[] bytes)
        {
            return Convert.ToBase64String(bytes).Replace('+', '-').Replace('/', '_').TrimEnd('=');
        }

        private static byte[] FromBase64Url(string code)
        {
            string padded = code.Replace('-', '+').Replace('_', '/');
            switch (padded.Length % 4)
            {
                case 2: padded += "=="; break;
                case 3: padded += "="; break;
            }
            return Convert.FromBase64String(padded);
        }
    }
}
