using System;
using System.Collections.Generic;
using System.Text.Json;

namespace GrandStrategy.MapPipeline
{
    public sealed class NationMapping
    {
        public string Tag;
        public string Name;
        public string Arabic;
        public string Color;
        public string CapitalFrom;
        public string CapitalCity;
    }

    public sealed class MappingFile
    {
        public string Era;
        public readonly List<NationMapping> Nations = new List<NationMapping>();
        public readonly Dictionary<string, string> ModernTo1936 = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
        public readonly HashSet<string> Exclude = new HashSet<string>(StringComparer.OrdinalIgnoreCase);

        public static MappingFile Load(string path)
        {
            MappingFile file = new MappingFile();
            using (JsonDocument doc = JsonDocument.Parse(System.IO.File.ReadAllText(path)))
            {
                JsonElement root = doc.RootElement;
                file.Era = root.TryGetProperty("era", out JsonElement era) ? era.GetString() : "1936";

                foreach (JsonProperty nation in root.GetProperty("nations").EnumerateObject())
                {
                    NationMapping mapping = new NationMapping { Tag = nation.Name };
                    if (nation.Value.TryGetProperty("name", out JsonElement name)) mapping.Name = name.GetString();
                    if (nation.Value.TryGetProperty("arabic", out JsonElement arabic)) mapping.Arabic = arabic.GetString();
                    if (nation.Value.TryGetProperty("color", out JsonElement color) && color.ValueKind == JsonValueKind.String)
                        mapping.Color = color.GetString();
                    if (nation.Value.TryGetProperty("capitalFrom", out JsonElement capFrom) && capFrom.ValueKind == JsonValueKind.String)
                        mapping.CapitalFrom = capFrom.GetString();
                    if (nation.Value.TryGetProperty("capitalCity", out JsonElement capCity) && capCity.ValueKind == JsonValueKind.String)
                        mapping.CapitalCity = capCity.GetString();
                    file.Nations.Add(mapping);
                }

                foreach (JsonProperty pair in root.GetProperty("modernTo1936").EnumerateObject())
                {
                    if (pair.Value.ValueKind == JsonValueKind.String)
                        file.ModernTo1936[pair.Name] = pair.Value.GetString();
                }

                if (root.TryGetProperty("exclude", out JsonElement exclude) && exclude.ValueKind == JsonValueKind.Array)
                    foreach (JsonElement item in exclude.EnumerateArray())
                        file.Exclude.Add(item.GetString());
            }
            file.Nations.Sort((a, b) => string.CompareOrdinal(a.Tag, b.Tag));
            return file;
        }
    }
}
