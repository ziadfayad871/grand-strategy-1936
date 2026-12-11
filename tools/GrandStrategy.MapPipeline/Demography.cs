using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Text.Json;
using GrandStrategy.Sim.Map;

namespace GrandStrategy.MapPipeline
{
    /// <summary>
    /// Splits each country's real population across its provinces, and carries the country's religious breakdown
    /// down to them. The country total comes from the World Bank series; the split uses the population of the
    /// cities that fall inside each province (Natural Earth populated places) plus a small area term for the
    /// countryside, so a desert province with no city does not get the same share as a crowded delta province.
    /// Nothing is invented: a country the sources do not cover is left without a figure rather than guessed.
    /// </summary>
    public static class Demography
    {
        public sealed class Country
        {
            public string Iso3;
            public string Iso2;
            public string Name;
            public int Population;
            public int Year;
        }

        public sealed class City
        {
            public double Lon;
            public double Lat;
            public double Population;
        }

        /// <summary>Splits one CSV line, honouring the quotes the writer puts around fields with commas in them
        /// (country names like "Egypt, Arab Rep." are exactly why a plain Split(',') loses Egypt).</summary>
        private static string[] CsvFields(string line)
        {
            List<string> fields = new List<string>(8);
            System.Text.StringBuilder current = new System.Text.StringBuilder();
            bool quoted = false;
            for (int i = 0; i < line.Length; i++)
            {
                char c = line[i];
                if (quoted)
                {
                    if (c == '"')
                    {
                        if (i + 1 < line.Length && line[i + 1] == '"') { current.Append('"'); i++; }
                        else quoted = false;
                    }
                    else current.Append(c);
                    continue;
                }
                if (c == '"') { quoted = true; continue; }
                if (c == ',') { fields.Add(current.ToString()); current.Clear(); continue; }
                current.Append(c);
            }
            fields.Add(current.ToString());
            return fields.ToArray();
        }

        public static Dictionary<string, Country> LoadCountries(string path)
        {
            Dictionary<string, Country> countries = new Dictionary<string, Country>(StringComparer.OrdinalIgnoreCase);
            if (!File.Exists(path)) return countries;
            string[] lines = File.ReadAllLines(path);
            for (int i = 1; i < lines.Length; i++)
            {
                string[] cells = CsvFields(lines[i]);
                if (cells.Length < 5) continue;
                int population;
                if (!int.TryParse(cells[3], NumberStyles.Integer, CultureInfo.InvariantCulture, out population)) continue;
                int year;
                int.TryParse(cells[4], NumberStyles.Integer, CultureInfo.InvariantCulture, out year);
                Country country = new Country
                {
                    Iso3 = cells[0].Trim(),
                    Iso2 = cells[1].Trim(),
                    Name = cells[2].Trim(),
                    Population = population,
                    Year = year
                };
                countries[country.Iso3] = country;
            }
            return countries;
        }

        /// <summary>iso3 -> 8 percentage slots, read from the factbook-derived CSV. Countries the parser could not
        /// read are simply absent, and the pipeline leaves their provinces without a breakdown.</summary>
        public static Dictionary<string, byte[]> LoadReligion(string path, Dictionary<string, Country> countries)
        {
            Dictionary<string, byte[]> byIso2 = new Dictionary<string, byte[]>(StringComparer.OrdinalIgnoreCase);
            if (!File.Exists(path)) return new Dictionary<string, byte[]>();
            string[] lines = File.ReadAllLines(path);
            for (int i = 1; i < lines.Length; i++)
            {
                // the "as_published" column holds commas, so only the first four fields are positional
                string[] cells = CsvFields(lines[i]);
                if (cells.Length < 3) continue;
                string iso2 = cells[0].Trim();
                string bucket = cells[1].Trim();
                double percent;
                if (!double.TryParse(cells[2], NumberStyles.Float, CultureInfo.InvariantCulture, out percent)) continue;
                byte[] shares;
                if (!byIso2.TryGetValue(iso2, out shares))
                {
                    shares = new byte[ReligionSlot.Count];
                    byIso2[iso2] = shares;
                }
                int slot = ReligionSlot.SlotOf(bucket);
                shares[slot] = (byte)Math.Min(100, Math.Round(shares[slot] + percent));
            }

            Dictionary<string, byte[]> byIso3 = new Dictionary<string, byte[]>(StringComparer.OrdinalIgnoreCase);
            foreach (KeyValuePair<string, byte[]> pair in byIso2)
            {
                foreach (KeyValuePair<string, Country> country in countries)
                {
                    if (!string.Equals(country.Value.Iso2, pair.Key, StringComparison.OrdinalIgnoreCase)) continue;
                    byIso3[country.Value.Iso3] = pair.Value;
                    break;
                }
            }
            return byIso3;
        }

        /// <summary>Published first-level (admin-1) populations, keyed by country and a normalised division name.
        /// Where a country publishes these, they beat any estimate: the estimate only fills what the source leaves
        /// out, and the country total is still kept consistent with the World Bank figure.</summary>
        public static Dictionary<string, int> LoadAdmin1(string path)
        {
            Dictionary<string, int> table = new Dictionary<string, int>(StringComparer.OrdinalIgnoreCase);
            if (!File.Exists(path)) return table;
            string[] lines = File.ReadAllLines(path);
            for (int i = 1; i < lines.Length; i++)
            {
                string[] cells = CsvFields(lines[i]);
                if (cells.Length < 3) continue;
                int population;
                if (!int.TryParse(cells[2], NumberStyles.Integer, CultureInfo.InvariantCulture, out population)) continue;
                table[Key(cells[0], cells[1])] = population;
            }
            return table;
        }

        /// <summary>Spellings that differ between Natural Earth and the national statistics source, folded onto one.</summary>
        private static readonly Dictionary<string, string> Aliases = new Dictionary<string, string>(StringComparer.Ordinal)
        {
            { "qalyubia", "qalyubiyya" },
            { "menoufia", "monufia" },
            { "fayoum", "faiyum" },
            { "kena", "qena" },
            { "assiut", "asyut" },
            { "suhag", "sohag" },
            { "dumyat", "damietta" },
            { "alexandria ", "alexandria" },
        };

        private static string Key(string iso3, string name)
        {
            string clean = (name ?? "").ToLowerInvariant();
            clean = clean.Replace("governorate", " ").Replace("province", " ").Replace("'", "").Replace("-", " ").Trim();
            // the same division is spelled several ways between Natural Earth and the national source
            if (clean.StartsWith("al ")) clean = clean.Substring(3);
            if (clean.StartsWith("el ")) clean = clean.Substring(3);
            string alias;
            if (Aliases.TryGetValue(clean, out alias)) clean = alias;
            System.Text.StringBuilder builder = new System.Text.StringBuilder(clean.Length);
            bool space = false;
            for (int i = 0; i < clean.Length; i++)
            {
                char c = clean[i];
                if (char.IsLetterOrDigit(c)) { builder.Append(c); space = false; }
                else if (!space) { builder.Append(' '); space = true; }
            }
            return (iso3 ?? "").Trim().ToUpperInvariant() + "|" + builder.ToString().Trim();
        }

        public static List<City> LoadCities(string placesPath)
        {
            List<City> cities = new List<City>();
            using (JsonDocument doc = JsonDocument.Parse(File.ReadAllBytes(placesPath)))
            {
                foreach (JsonElement feature in doc.RootElement.GetProperty("features").EnumerateArray())
                {
                    JsonElement props = feature.GetProperty("properties");
                    double lon = ReadDouble(props, "LONGITUDE");
                    double lat = ReadDouble(props, "LATITUDE");
                    double population = ReadDouble(props, "POP_MAX");
                    if (double.IsNaN(lon) || double.IsNaN(lat) || population <= 0) continue;
                    cities.Add(new City { Lon = lon, Lat = lat, Population = population });
                }
            }
            return cities;
        }

        private static double ReadDouble(JsonElement props, string name)
        {
            JsonElement value;
            if (!props.TryGetProperty(name, out value)) return double.NaN;
            if (value.ValueKind == JsonValueKind.Number) return value.GetDouble();
            if (value.ValueKind == JsonValueKind.String)
            {
                double parsed;
                if (double.TryParse(value.GetString(), NumberStyles.Float, CultureInfo.InvariantCulture, out parsed)) return parsed;
            }
            return double.NaN;
        }

        /// <summary>Fills Population and Religion on every province of the builder. Nations whose country the
        /// sources do not cover keep a zero population, which the simulation turns into its own fallback rather
        /// than a made-up figure.</summary>
        public static void Apply(MapBuilder builder, Dictionary<string, Country> countries,
            Dictionary<string, byte[]> religion, List<City> cities, double ruralWeightPerSquareDegree, double cityExponent,
            Dictionary<string, int> admin1)
        {
            // which cities sit in which province, by point-in-bbox first and polygon only when needed
            double[] cityWeight = new double[builder.Provinces.Count];
            for (int c = 0; c < cities.Count; c++)
            {
                City city = cities[c];
                int best = -1;
                for (int p = 0; p < builder.Provinces.Count; p++)
                {
                    ProvinceDraft province = builder.Provinces[p];
                    if (!WithinBox(province, city.Lon, city.Lat)) continue;
                    if (!Inside(province, city.Lon, city.Lat)) continue;
                    best = p;
                    break;
                }
                if (best >= 0) cityWeight[best] += city.Population;
            }

            double[] area = new double[builder.Provinces.Count];
            for (int p = 0; p < builder.Provinces.Count; p++) area[p] = Math.Max(0.01, Area(builder.Provinces[p]));

            // The weight of a province: its cities, dampened so one metro cannot swallow the country (a capital's
            // POP_MAX already includes the suburbs that belong to neighbouring provinces), plus countryside scaled
            // by area. The exponent is the calibration knob: 1.0 trusts the city numbers absolutely, and with the
            // metro double-counting that put Cairo at 42% of Egypt; 0.7 puts it near its real share.
            double[] weight = new double[builder.Provinces.Count];
            for (int p = 0; p < builder.Provinces.Count; p++)
                weight[p] = (cityWeight[p] > 0 ? Math.Pow(cityWeight[p], cityExponent) : 0) + area[p] * ruralWeightPerSquareDegree;

            // scale each nation's provinces so they add up to that nation's real population
            Dictionary<byte, double> totalWeight = new Dictionary<byte, double>();
            for (int p = 0; p < builder.Provinces.Count; p++)
            {
                byte nation = builder.Provinces[p].NationId;
                double current;
                totalWeight.TryGetValue(nation, out current);
                totalWeight[nation] = current + weight[p];
            }

            // published admin-1 figures, where they exist, win over the estimate; what is left of the country total
            // is then split across the provinces the source did not cover
            Dictionary<byte, double> publishedWeight = new Dictionary<byte, double>();
            Dictionary<byte, int> publishedPeople = new Dictionary<byte, int>();
            int[] published = new int[builder.Provinces.Count];
            for (int p = 0; p < builder.Provinces.Count; p++)
            {
                ProvinceDraft province = builder.Provinces[p];
                NationDefinition nation = builder.Nations[province.NationId];
                if (nation == null) continue;
                int people;
                if (!admin1.TryGetValue(Key(nation.Tag, province.Name), out people)) continue;
                published[p] = people;
                int current;
                publishedPeople.TryGetValue(province.NationId, out current);
                publishedPeople[province.NationId] = current + people;
                double remaining;
                publishedWeight.TryGetValue(province.NationId, out remaining);
                publishedWeight[province.NationId] = remaining + weight[p];
            }

            int filled = 0, unknown = 0;
            for (int p = 0; p < builder.Provinces.Count; p++)
            {
                ProvinceDraft province = builder.Provinces[p];
                NationDefinition nation = builder.Nations[province.NationId];
                Country country;
                if (nation == null || !countries.TryGetValue(nation.Tag ?? "", out country) || country.Population <= 0)
                {
                    unknown++;
                    continue;
                }
                double nationWeight;
                totalWeight.TryGetValue(province.NationId, out nationWeight);
                if (nationWeight <= 0) { unknown++; continue; }
                int publishedTotal;
                publishedPeople.TryGetValue(province.NationId, out publishedTotal);
                double people;
                if (published[p] > 0)
                {
                    double publishedOnlyWeight;
                    publishedWeight.TryGetValue(province.NationId, out publishedOnlyWeight);
                    bool wholeCountry = nationWeight - publishedOnlyWeight <= nationWeight * 0.001;
                    people = wholeCountry && publishedTotal > 0
                        ? published[p] * (country.Population / (double)publishedTotal)
                        : published[p];
                }
                else
                {
                    double remainder = Math.Max(0, country.Population - publishedTotal);
                    double publishedOnly;
                    publishedWeight.TryGetValue(province.NationId, out publishedOnly);
                    double remainingWeight = Math.Max(0, nationWeight - publishedOnly);
                    people = remainingWeight > 0 ? remainder * weight[p] / remainingWeight : 0;
                }
                // people in thousands, which is the unit the simulation uses everywhere
                int thousands = (int)Math.Round(people / 1000.0);
                province.Population = Math.Max(1, thousands);
                filled++;

                byte[] shares;
                if (religion.TryGetValue(nation.Tag ?? "", out shares))
                    Array.Copy(shares, province.Religion, Math.Min(shares.Length, province.Religion.Length));
            }
            Console.WriteLine("demography: " + filled + " provinces filled, " + unknown + " without a source figure");
            if (Environment.GetEnvironmentVariable("GS_DEMOGRAPHY_DEBUG") == "1")
            {
                for (int p = 0; p < builder.Provinces.Count; p++)
                {
                    ProvinceDraft province = builder.Provinces[p];
                    NationDefinition nation = builder.Nations[province.NationId];
                    if (nation == null || nation.Tag != "EGY") continue;
                    Console.WriteLine("  EGY " + province.Name + " pop=" + province.Population + " weight=" +
                        Math.Round(weight[p], 1) + " cities=" + Math.Round(cityWeight[p], 1) + " area=" + Math.Round(area[p], 2));
                }
            }
        }

        private static bool WithinBox(ProvinceDraft province, double lon, double lat)
        {
            double minLon = double.MaxValue, maxLon = double.MinValue, minLat = double.MaxValue, maxLat = double.MinValue;
            for (int r = 0; r < province.Rings.Count; r++)
            {
                double[] ring = province.Rings[r];
                for (int k = 0; k < ring.Length; k += 2)
                {
                    if (ring[k] < minLon) minLon = ring[k];
                    if (ring[k] > maxLon) maxLon = ring[k];
                    if (ring[k + 1] < minLat) minLat = ring[k + 1];
                    if (ring[k + 1] > maxLat) maxLat = ring[k + 1];
                }
            }
            return lon >= minLon && lon <= maxLon && lat >= minLat && lat <= maxLat;
        }

        private static bool Inside(ProvinceDraft province, double lon, double lat)
        {
            for (int r = 0; r < province.Rings.Count; r++)
            {
                double[] ring = province.Rings[r];
                bool inside = false;
                for (int i = 0, j = ring.Length - 2; i < ring.Length; j = i, i += 2)
                {
                    double xi = ring[i], yi = ring[i + 1], xj = ring[j], yj = ring[j + 1];
                    if (((yi > lat) != (yj > lat)) && (lon < (xj - xi) * (lat - yi) / (yj - yi) + xi)) inside = !inside;
                }
                if (inside) return true;
            }
            return false;
        }

        private static double Area(ProvinceDraft province)
        {
            double total = 0;
            for (int r = 0; r < province.Rings.Count; r++)
            {
                double[] ring = province.Rings[r];
                double sum = 0;
                for (int i = 0, j = ring.Length - 2; i < ring.Length; j = i, i += 2)
                    sum += ring[j] * ring[i + 1] - ring[i] * ring[j + 1];
                total += Math.Abs(sum) / 2.0;
            }
            return total;
        }
    }
}
