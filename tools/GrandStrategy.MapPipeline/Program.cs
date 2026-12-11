using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Globalization;
using System.IO;
using System.Security.Cryptography;
using System.Text.Json;
using GrandStrategy.Sim.Map;

namespace GrandStrategy.MapPipeline
{
    /// <summary>
    /// Converts real Natural Earth admin-1 provinces into the game's compact binary map.
    ///   dotnet run --project tools/GrandStrategy.MapPipeline -- --admin1 ne_10m_admin_1_states_provinces.geojson
    ///       --places ne_10m_populated_places.geojson --mapping data/mappings/nations-1936.json
    ///       --out data/provinces/world-1936.gsmap --manifest data/provinces/world-1936.manifest.json
    /// No province geometry, name or number is invented here: everything comes from the source files, and the
    /// only authored input is which 1936 nation owns each modern admin-1 unit (data/mappings/nations-1936.json).
    /// </summary>
    public static class Program
    {
        private const double GridCell = 0.05;          // degrees, adjacency raster
        private const int GridWidth = 7200;
        private const int GridHeight = 3600;
        private const double MinRingArea = 0.0005;     // deg^2, drops specks that cannot be tapped
        private const int MaxRingsPerProvince = 60;

        private static readonly string[] Palette =
        {
            "#C9B99A", "#B7A98C", "#D3C4A3", "#A8B49B", "#9BAE9F", "#C3A99B", "#B3A2A8", "#A9AEC0",
            "#C8BFA8", "#BFA98F", "#A79E8F", "#CBBBA0", "#9FA89A", "#B6A78E", "#C0AF95", "#ADA192",
            "#A2A79B", "#C4B49C", "#B0A79B", "#BFB3A0"
        };

        public static int Main(string[] args)
        {
            Dictionary<string, string> options = ParseOptions(args);
            string admin1Path = Required(options, "admin1");
            string placesPath = Required(options, "places");
            string mappingPath = Required(options, "mapping");
            string outPath = Required(options, "out");
            string manifestPath = Required(options, "manifest");
            double tolerance = options.ContainsKey("tolerance") ? double.Parse(options["tolerance"], CultureInfo.InvariantCulture) : 0.008;

            Stopwatch watch = Stopwatch.StartNew();
            MappingFile mapping = MappingFile.Load(mappingPath);
            Console.WriteLine("mapping: " + mapping.Nations.Count + " nations, " + mapping.ModernTo1936.Count + " modern codes, era " + mapping.Era);

            Dictionary<string, CapitalPoint> capitals = LoadCapitals(placesPath);
            Console.WriteLine("capitals: " + capitals.Count + " admin-0 capital points");

            MapBuilder builder = new MapBuilder { Era = mapping.Era };
            builder.AddNation("---", "Unclaimed", "غير تابع", 200, 200, 200, 0); // nation 0 is the neutral slot

            Dictionary<string, byte> nationIdByTag = new Dictionary<string, byte>(StringComparer.Ordinal);
            for (int i = 0; i < mapping.Nations.Count; i++)
            {
                NationMapping nation = mapping.Nations[i];
                string hex = nation.Color ?? Palette[i % Palette.Length];
                byte r, g, b;
                ParseColor(hex, out r, out g, out b);
                byte id = builder.AddNation(nation.Tag, nation.Name ?? nation.Tag, nation.Arabic ?? nation.Name ?? nation.Tag, r, g, b, -1);
                nationIdByTag[nation.Tag] = id;
            }

            List<int> provinceIds = new List<int>();
            List<string> provinceTags = new List<string>();
            int skipped = 0, simplifiedPointsIn = 0, simplifiedPointsOut = 0;

            using (JsonDocument doc = JsonDocument.Parse(File.ReadAllBytes(admin1Path)))
            {
                foreach (JsonElement feature in doc.RootElement.GetProperty("features").EnumerateArray())
                {
                    JsonElement props = feature.GetProperty("properties");
                    string adm0 = GetString(props, "adm0_a3");
                    if (string.IsNullOrEmpty(adm0)) { skipped++; continue; }
                    if (mapping.Exclude.Contains(adm0)) { skipped++; continue; }
                    string tag;
                    if (!mapping.ModernTo1936.TryGetValue(adm0, out tag) || tag == null) { skipped++; continue; }
                    if (!nationIdByTag.ContainsKey(tag)) { skipped++; continue; }
                    if (!feature.TryGetProperty("geometry", out JsonElement geometry) || geometry.ValueKind == JsonValueKind.Null) { skipped++; continue; }

                    List<double[]> rings = ReadRings(geometry);
                    if (rings.Count == 0) { skipped++; continue; }

                    List<double[]> kept = new List<double[]>();
                    for (int i = 0; i < rings.Count; i++)
                    {
                        simplifiedPointsIn += rings[i].Length / 2;
                        if (Geometry.RingArea(rings[i]) < MinRingArea && kept.Count > 0) continue;
                        double[] simplified = Geometry.Simplify(rings[i], tolerance);
                        simplifiedPointsOut += simplified.Length / 2;
                        if (simplified.Length / 2 < 4) continue;
                        kept.Add(simplified);
                    }
                    if (kept.Count == 0) { skipped++; continue; }
                    if (kept.Count > MaxRingsPerProvince)
                    {
                        kept.Sort((a, b) => Geometry.RingArea(b).CompareTo(Geometry.RingArea(a)));
                        kept = kept.GetRange(0, MaxRingsPerProvince);
                    }

                    double centreLon = GetDouble(props, "longitude", double.NaN);
                    double centreLat = GetDouble(props, "latitude", double.NaN);
                    if (double.IsNaN(centreLon) || double.IsNaN(centreLat))
                    {
                        double[] largest = kept[0];
                        double sx = 0, sy = 0;
                        for (int i = 0; i < largest.Length; i += 2) { sx += largest[i]; sy += largest[i + 1]; }
                        centreLon = sx / (largest.Length / 2);
                        centreLat = sy / (largest.Length / 2);
                    }

                    string name = GetString(props, "name_en");
                    if (string.IsNullOrEmpty(name)) name = GetString(props, "name");
                    string adm1 = GetString(props, "adm1_code");
                    string nameArabic = GetString(props, "name_ar");
                    if (string.IsNullOrEmpty(nameArabic)) nameArabic = name;
                    if (string.IsNullOrEmpty(nameArabic)) nameArabic = adm1;
                    if (string.IsNullOrEmpty(nameArabic)) nameArabic = "إقليم";
                    int provinceId = builder.AddProvince(nationIdByTag[tag], adm1, name, nameArabic, centreLon, centreLat, kept);
                    provinceIds.Add(provinceId);
                    provinceTags.Add(tag);
                }
            }

            Console.WriteLine("provinces: " + builder.Provinces.Count + " kept, " + skipped + " skipped; points " + simplifiedPointsIn + " -> " + simplifiedPointsOut);
            DisambiguateProvinceNames(builder);

            int removedNations = builder.RemoveEmptyNations();
            Console.WriteLine("nations: " + (builder.Nations.Count - 1) + " with territory, " + removedNations + " dropped (no province)");

            // real people, split from each country's published total across its own provinces
            string demographyDir = options.ContainsKey("demography") ? options["demography"] : "data/demography";
            Dictionary<string, Demography.Country> countries = Demography.LoadCountries(Path.Combine(demographyDir, "country-population.csv"));
            Dictionary<string, byte[]> religion = Demography.LoadReligion(Path.Combine(demographyDir, "country-religion.csv"), countries);
            List<Demography.City> cities = Demography.LoadCities(placesPath);
            double ruralWeight = options.ContainsKey("rural-weight")
                ? double.Parse(options["rural-weight"], CultureInfo.InvariantCulture)
                : 50.0;
            Console.WriteLine("demography: " + countries.Count + " countries, " + religion.Count + " with religion, " + cities.Count + " cities");
            double cityExponent = options.ContainsKey("city-exponent")
                ? double.Parse(options["city-exponent"], CultureInfo.InvariantCulture)
                : 1.0;
            Dictionary<string, int> admin1 = Demography.LoadAdmin1(Path.Combine(demographyDir, "admin1-population.csv"));
            Console.WriteLine("demography: " + admin1.Count + " published admin-1 divisions");
            Demography.Apply(builder, countries, religion, cities, ruralWeight, cityExponent, admin1);

            AssignCapitals(builder, mapping, capitals, provinceIds, provinceTags);
            BuildAdjacency(builder);

            byte[] bytes = builder.Serialize();
            Directory.CreateDirectory(Path.GetDirectoryName(Path.GetFullPath(outPath)));
            File.WriteAllBytes(outPath, bytes);
            string sha = Convert.ToHexString(SHA256.HashData(bytes)).ToLowerInvariant();

            ProvinceMap check = MapFormat.Read(bytes);
            List<string> problems = check.Validate();
            int noNeighbours = 0;
            for (int i = 0; i < check.ProvinceCount; i++) if (check.NeighborCount(i) == 0) noNeighbours++;
            int noCapital = 0;
            for (int i = 0; i < check.NationCount; i++) if (check.Nations[i].CapitalProvince < 0) noCapital++;

            Dictionary<string, int> perNation = new Dictionary<string, int>(StringComparer.Ordinal);
            for (int i = 0; i < check.ProvinceCount; i++)
            {
                string t = check.Nations[check.Provinces[i].NationId].Tag;
                perNation.TryGetValue(t, out int count);
                perNation[t] = count + 1;
            }

            using (FileStream stream = File.Create(manifestPath))
            using (Utf8JsonWriter json = new Utf8JsonWriter(stream, new JsonWriterOptions { Indented = true }))
            {
                json.WriteStartObject();
                json.WriteString("era", check.Era);
                json.WriteNumber("formatVersion", ProvinceMap.FormatVersion);
                json.WriteNumber("provinceCount", check.ProvinceCount);
                json.WriteNumber("nationCount", check.NationCount - 1);
                json.WriteNumber("pointCount", check.ApproximatePointCount());
                json.WriteNumber("byteSize", bytes.Length);
                json.WriteString("sha256", sha);
                json.WriteNumber("simplifyToleranceDegrees", tolerance);
                json.WriteNumber("minRingAreaDeg2", MinRingArea);
                json.WriteNumber("provincesWithNoNeighbour", noNeighbours);
                int coastal = 0;
                for (int i = 0; i < check.ProvinceCount; i++) if (check.Provinces[i].IsCoastal) coastal++;
                json.WriteNumber("coastalProvinces", coastal);
                json.WriteNumber("nationsWithoutCapital", noCapital);
                json.WriteNumber("validationProblems", problems.Count);
                json.WriteStartArray("validationDetails");
                foreach (string problem in problems) json.WriteStringValue(problem);
                json.WriteEndArray();
                json.WriteStartObject("source");
                json.WriteString("admin1", Path.GetFileName(admin1Path));
                json.WriteString("admin1Url", "https://github.com/nvkelso/natural-earth-vector/blob/master/geojson/ne_10m_admin_1_states_provinces.geojson");
                json.WriteString("places", Path.GetFileName(placesPath));
                json.WriteString("placesUrl", "https://github.com/nvkelso/natural-earth-vector/blob/master/geojson/ne_10m_populated_places.geojson");
                json.WriteString("mapping", "data/mappings/nations-1936.json");
                json.WriteString("licence", "Natural Earth is public domain");
                json.WriteString("generatedUtc", DateTime.UtcNow.ToString("yyyy-MM-ddTHH:mm:ssZ", CultureInfo.InvariantCulture));
                json.WriteEndObject();
                json.WriteStartObject("provincesPerNation");
                foreach (KeyValuePair<string, int> pair in new SortedDictionary<string, int>(perNation, StringComparer.Ordinal))
                    json.WriteNumber(pair.Key, pair.Value);
                json.WriteEndObject();
                json.WriteEndObject();
            }

            Console.WriteLine("wrote " + outPath + " (" + (bytes.Length / 1024.0 / 1024.0).ToString("F2", CultureInfo.InvariantCulture) + " MB), sha256 " + sha);
            Console.WriteLine("validation problems: " + problems.Count + ", provinces with no neighbour: " + noNeighbours + ", nations without capital: " + noCapital);
            Console.WriteLine("elapsed " + watch.Elapsed.TotalSeconds.ToString("F1", CultureInfo.InvariantCulture) + "s");
            return problems.Count == 0 ? 0 : 2;
        }

        /// <summary>
        /// Natural Earth sometimes gives a province a name that is also a country's name (Soria in Spain comes out
        /// as "سوريا", Georgia in the United States as "جورجيا"). A panel that names a province Syria while it sits
        /// in Spain reads as a data bug, so those names carry their own country after a comma.
        /// </summary>
        private static void DisambiguateProvinceNames(MapBuilder builder)
        {
            Dictionary<string, string> tagByArabicName = new Dictionary<string, string>(StringComparer.Ordinal);
            for (int i = 1; i < builder.Nations.Count; i++)
            {
                NationDefinition nation = builder.Nations[i];
                if (!string.IsNullOrEmpty(nation.NameArabic) && !tagByArabicName.ContainsKey(nation.NameArabic))
                    tagByArabicName[nation.NameArabic] = nation.Tag;
            }

            int renamed = 0;
            for (int i = 0; i < builder.Provinces.Count; i++)
            {
                ProvinceDraft province = builder.Provinces[i];
                if (string.IsNullOrEmpty(province.NameArabic)) continue;
                string tagOfName;
                if (!tagByArabicName.TryGetValue(province.NameArabic, out tagOfName)) continue;
                NationDefinition owner = builder.Nations[province.NationId];
                if (string.Equals(owner.Tag, tagOfName, StringComparison.OrdinalIgnoreCase)) continue;
                province.NameArabic = province.NameArabic + "، " + owner.NameArabic;
                renamed++;
            }
            if (renamed > 0) Console.WriteLine("province names disambiguated: " + renamed);
        }

        private static void AssignCapitals(MapBuilder builder, MappingFile mapping, Dictionary<string, CapitalPoint> capitals,
            List<int> provinceIds, List<string> provinceTags)
        {
            Dictionary<string, NationMapping> byTag = new Dictionary<string, NationMapping>(StringComparer.Ordinal);
            foreach (NationMapping nation in mapping.Nations) byTag[nation.Tag] = nation;

            Dictionary<string, int> chosen = new Dictionary<string, int>(StringComparer.Ordinal);
            for (int i = 0; i < provinceIds.Count; i++)
            {
                string tag = provinceTags[i];
                if (chosen.ContainsKey(tag)) continue;
                NationMapping nation = byTag[tag];
                CapitalPoint point;
                int province = -1;
                if (capitals.TryGetValue(CapitalKey(nation.CapitalFrom, nation.CapitalCity), out point) ||
                    capitals.TryGetValue(CapitalKey(nation.CapitalFrom, null), out point))
                {
                    // the province of this nation whose real polygon contains the real capital
                    for (int k = 0; k < provinceIds.Count; k++)
                    {
                        if (provinceTags[k] != tag) continue;
                        if (Geometry.ContainsPoint(builder.Provinces[provinceIds[k]].Rings, point.Lon, point.Lat))
                        {
                            province = provinceIds[k];
                            break;
                        }
                    }
                    if (province < 0)
                    {
                        double best = double.MaxValue;
                        for (int k = 0; k < provinceIds.Count; k++)
                        {
                            if (provinceTags[k] != tag) continue;
                            ProvinceDraft draft = builder.Provinces[provinceIds[k]];
                            double dx = draft.CenterLon - point.Lon, dy = draft.CenterLat - point.Lat;
                            double d = dx * dx + dy * dy;
                            if (d < best) { best = d; province = provinceIds[k]; }
                        }
                    }
                }
                if (province < 0)
                {
                    double bestArea = -1;
                    for (int k = 0; k < provinceIds.Count; k++)
                    {
                        if (provinceTags[k] != tag) continue;
                        double area = 0;
                        foreach (double[] ring in builder.Provinces[provinceIds[k]].Rings) area += Geometry.RingArea(ring);
                        if (area > bestArea) { bestArea = area; province = provinceIds[k]; }
                    }
                }
                if (province < 0) continue;
                chosen[tag] = province;
            }

            foreach (KeyValuePair<string, int> pair in chosen)
            {
                byte nationId = builder.Nations.Find(n => n.Tag == pair.Key).Id;
                builder.SetCapital(nationId, pair.Value);
            }
        }

        private static string CapitalKey(string country, string city)
        {
            return (country ?? "").ToUpperInvariant() + "|" + (city ?? "").ToLowerInvariant();
        }

        private static Dictionary<string, CapitalPoint> LoadCapitals(string path)
        {
            Dictionary<string, CapitalPoint> capitals = new Dictionary<string, CapitalPoint>(StringComparer.Ordinal);
            using (JsonDocument doc = JsonDocument.Parse(File.ReadAllBytes(path)))
            {
                foreach (JsonElement feature in doc.RootElement.GetProperty("features").EnumerateArray())
                {
                    JsonElement props = feature.GetProperty("properties");
                    string featureClass = GetString(props, "FEATURECLA");
                    if (featureClass == null || featureClass.IndexOf("Admin-0 capital", StringComparison.OrdinalIgnoreCase) < 0) continue;
                    string adm0 = GetString(props, "ADM0_A3") ?? GetString(props, "adm0_a3");
                    if (string.IsNullOrEmpty(adm0)) continue;
                    string name = GetString(props, "NAME") ?? GetString(props, "name");
                    double lon = GetDouble(props, "LONGITUDE", GetDouble(props, "longitude", double.NaN));
                    double lat = GetDouble(props, "LATITUDE", GetDouble(props, "latitude", double.NaN));
                    if (double.IsNaN(lon) || double.IsNaN(lat)) continue;
                    bool isAlt = featureClass.IndexOf("alt", StringComparison.OrdinalIgnoreCase) >= 0;
                    string key = CapitalKey(adm0, name);
                    if (!capitals.ContainsKey(key) || !isAlt) capitals[key] = new CapitalPoint(lon, lat, isAlt);
                    string generic = CapitalKey(adm0, null);
                    if (!isAlt && !capitals.ContainsKey(generic)) capitals[generic] = new CapitalPoint(lon, lat, false);
                }
            }
            return capitals;
        }

        private static void BuildAdjacency(MapBuilder builder)
        {
            int count = builder.Provinces.Count;
            ushort[] grid = new ushort[GridWidth * GridHeight];
            for (int id = 0; id < count; id++)
            {
                ProvinceDraft p = builder.Provinces[id];
                double minLon = double.MaxValue, maxLon = double.MinValue, minLat = double.MaxValue, maxLat = double.MinValue;
                foreach (double[] ring in p.Rings)
                    for (int i = 0; i < ring.Length; i += 2)
                    {
                        if (ring[i] < minLon) minLon = ring[i];
                        if (ring[i] > maxLon) maxLon = ring[i];
                        if (ring[i + 1] < minLat) minLat = ring[i + 1];
                        if (ring[i + 1] > maxLat) maxLat = ring[i + 1];
                    }
                if (maxLon - minLon > 60) continue; // a feature that wraps the antimeridian: its label cell is enough
                Rasterize(grid, p, (ushort)(id + 1), minLon, maxLon, minLat, maxLat);
                MarkCentre(grid, p, (ushort)(id + 1));
            }

            for (int y = 0; y < GridHeight; y++)
            {
                int row = y * GridWidth;
                for (int x = 0; x < GridWidth; x++)
                {
                    int cell = row + x;
                    ushort here = grid[cell];
                    if (here == 0) continue;
                    if (x + 1 < GridWidth)
                    {
                        ushort right = grid[cell + 1];
                        if (right != 0 && right != here) builder.AddAdjacency(here - 1, right - 1);
                    }
                    if (y + 1 < GridHeight)
                    {
                        ushort down = grid[cell + GridWidth];
                        if (down != 0 && down != here) builder.AddAdjacency(here - 1, down - 1);
                    }
                }
            }

            // A province that touches an empty cell touches the sea. Supply, naval movement and coastal defence read this.
            for (int y = 0; y < GridHeight; y++)
            {
                int row = y * GridWidth;
                for (int x = 0; x < GridWidth; x++)
                {
                    ushort here = grid[row + x];
                    if (here == 0) continue;
                    bool coastal = x == 0 || x == GridWidth - 1 || y == 0 || y == GridHeight - 1;
                    if (!coastal) coastal = grid[row + x - 1] == 0 || grid[row + x + 1] == 0 || grid[row - GridWidth + x] == 0 || grid[row + GridWidth + x] == 0;
                    if (coastal) builder.Provinces[here - 1].Flags |= ProvinceDefinition.FlagCoastal;
                }
            }

            ConnectTouchingProvinces(builder);
        }

        /// <summary>
        /// Small provinces can be thinner than one raster cell, and simplification can leave a shared border a
        /// few metres apart, so the raster misses them. This pass adds an edge where two provinces' real outlines
        /// come within ContactTolerance of each other, which is the same rule a player sees as "these share a border".
        /// </summary>
        private static void ConnectTouchingProvinces(MapBuilder builder)
        {
            const double ContactTolerance = 0.03;
            int count = builder.Provinces.Count;
            int[] degree = new int[count];
            for (int i = 0; i < count; i++) degree[i] = builder.GetNeighbors(i).Length;

            double[] minLon = new double[count], maxLon = new double[count], minLat = new double[count], maxLat = new double[count];
            for (int i = 0; i < count; i++)
            {
                minLon[i] = double.MaxValue; maxLon[i] = double.MinValue; minLat[i] = double.MaxValue; maxLat[i] = double.MinValue;
                foreach (double[] ring in builder.Provinces[i].Rings)
                    for (int k = 0; k < ring.Length; k += 2)
                    {
                        if (ring[k] < minLon[i]) minLon[i] = ring[k];
                        if (ring[k] > maxLon[i]) maxLon[i] = ring[k];
                        if (ring[k + 1] < minLat[i]) minLat[i] = ring[k + 1];
                        if (ring[k + 1] > maxLat[i]) maxLat[i] = ring[k + 1];
                    }
            }

            int fixedUp = 0;
            for (int a = 0; a < count; a++)
            {
                if (degree[a] > 0) continue;
                bool linked = false;
                for (int b = 0; b < count && !linked; b++)
                {
                    if (a == b) continue;
                    if (minLon[b] > maxLon[a] + ContactTolerance || maxLon[b] < minLon[a] - ContactTolerance) continue;
                    if (minLat[b] > maxLat[a] + ContactTolerance || maxLat[b] < minLat[a] - ContactTolerance) continue;
                    if (MinimumDistance(builder.Provinces[a].Rings, builder.Provinces[b].Rings) <= ContactTolerance)
                    {
                        builder.AddAdjacency(a, b);
                        linked = true;
                    }
                }
                if (linked) fixedUp++;
            }
            Console.WriteLine("adjacency: " + fixedUp + " provinces that the raster missed were connected by real outline contact");
        }

        private static double MinimumDistance(List<double[]> left, List<double[]> right)
        {
            double best = double.MaxValue;
            foreach (double[] a in left)
                foreach (double[] b in right)
                    for (int i = 0; i < a.Length; i += 2)
                        for (int j = 0; j < b.Length; j += 2)
                        {
                            double dx = a[i] - b[j], dy = a[i + 1] - b[j + 1];
                            double d = dx * dx + dy * dy;
                            if (d < best) best = d;
                        }
            return Math.Sqrt(best);
        }

        private static void Rasterize(ushort[] grid, ProvinceDraft province, ushort value, double minLon, double maxLon, double minLat, double maxLat)
        {
            int yStart = Math.Max(0, (int)Math.Floor((minLat + 90.0) / GridCell));
            int yEnd = Math.Min(GridHeight - 1, (int)Math.Ceiling((maxLat + 90.0) / GridCell));
            List<double> crossings = new List<double>(64);
            for (int y = yStart; y <= yEnd; y++)
            {
                double lat = -90.0 + (y + 0.5) * GridCell;
                crossings.Clear();
                foreach (double[] ring in province.Rings)
                {
                    int n = ring.Length / 2;
                    for (int i = 0, j = n - 1; i < n; j = i++)
                    {
                        double yi = ring[i * 2 + 1], yj = ring[j * 2 + 1];
                        if ((yi > lat) == (yj > lat)) continue;
                        double xi = ring[i * 2], xj = ring[j * 2];
                        double t = (lat - yi) / (yj - yi);
                        crossings.Add(xi + t * (xj - xi));
                    }
                }
                if (crossings.Count < 2) continue;
                crossings.Sort();
                for (int i = 0; i + 1 < crossings.Count; i += 2)
                {
                    int x0 = Math.Max(0, (int)Math.Ceiling((crossings[i] + 180.0) / GridCell - 0.5));
                    int x1 = Math.Min(GridWidth - 1, (int)Math.Floor((crossings[i + 1] + 180.0) / GridCell - 0.5));
                    int row = y * GridWidth;
                    for (int x = x0; x <= x1; x++) if (grid[row + x] == 0) grid[row + x] = value;
                }
            }
        }

        private static void MarkCentre(ushort[] grid, ProvinceDraft province, ushort value)
        {
            int x = (int)Math.Floor((province.CenterLon + 180.0) / GridCell);
            int y = (int)Math.Floor((province.CenterLat + 90.0) / GridCell);
            if (x < 0 || y < 0 || x >= GridWidth || y >= GridHeight) return;
            int cell = y * GridWidth + x;
            if (grid[cell] == 0) grid[cell] = value;
        }

        private static List<double[]> ReadRings(JsonElement geometry)
        {
            List<double[]> rings = new List<double[]>();
            string type = geometry.GetProperty("type").GetString();
            JsonElement coordinates = geometry.GetProperty("coordinates");
            if (type == "Polygon")
            {
                AddPolygon(coordinates, rings);
            }
            else if (type == "MultiPolygon")
            {
                foreach (JsonElement polygon in coordinates.EnumerateArray()) AddPolygon(polygon, rings);
            }
            return rings;
        }

        private static void AddPolygon(JsonElement polygon, List<double[]> rings)
        {
            foreach (JsonElement ringElement in polygon.EnumerateArray())
            {
                int count = ringElement.GetArrayLength();
                double[] ring = new double[count * 2];
                int i = 0;
                foreach (JsonElement point in ringElement.EnumerateArray())
                {
                    ring[i * 2] = point[0].GetDouble();
                    ring[i * 2 + 1] = point[1].GetDouble();
                    i++;
                }
                if (ring.Length >= 8) rings.Add(ring);
            }
        }

        private static void ParseColor(string hex, out byte r, out byte g, out byte b)
        {
            string value = hex.TrimStart('#');
            r = byte.Parse(value.Substring(0, 2), NumberStyles.HexNumber, CultureInfo.InvariantCulture);
            g = byte.Parse(value.Substring(2, 2), NumberStyles.HexNumber, CultureInfo.InvariantCulture);
            b = byte.Parse(value.Substring(4, 2), NumberStyles.HexNumber, CultureInfo.InvariantCulture);
        }

        private static string GetString(JsonElement element, string name)
        {
            if (!element.TryGetProperty(name, out JsonElement value)) return null;
            return value.ValueKind == JsonValueKind.String ? value.GetString() : null;
        }

        private static double GetDouble(JsonElement element, string name, double fallback)
        {
            if (!element.TryGetProperty(name, out JsonElement value)) return fallback;
            if (value.ValueKind == JsonValueKind.Number) return value.GetDouble();
            if (value.ValueKind == JsonValueKind.String && double.TryParse(value.GetString(), NumberStyles.Float, CultureInfo.InvariantCulture, out double parsed))
                return parsed;
            return fallback;
        }

        private static Dictionary<string, string> ParseOptions(string[] args)
        {
            Dictionary<string, string> options = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
            for (int i = 0; i < args.Length; i++)
            {
                if (!args[i].StartsWith("--")) continue;
                string key = args[i].Substring(2);
                if (i + 1 < args.Length && !args[i + 1].StartsWith("--")) { options[key] = args[i + 1]; i++; }
                else options[key] = "true";
            }
            return options;
        }

        private static string Required(Dictionary<string, string> options, string key)
        {
            string value;
            if (!options.TryGetValue(key, out value)) throw new ArgumentException("missing --" + key);
            return value;
        }

        private readonly struct CapitalPoint
        {
            public readonly double Lon;
            public readonly double Lat;
            public readonly bool Alt;
            public CapitalPoint(double lon, double lat, bool alt) { Lon = lon; Lat = lat; Alt = alt; }
        }
    }
}
