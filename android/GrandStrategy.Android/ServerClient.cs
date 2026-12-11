using System;
using System.Collections.Generic;
using System.Net.Http;
using System.Text;
using System.Text.Json;
using System.Threading.Tasks;
using GrandStrategy.Sim.Commands;

namespace GrandStrategy.Android
{
    /// <summary>Talks to the shared-world server. Every call is the same command the offline game uses.</summary>
    public class ServerClient
    {
        private readonly HttpClient _http = new HttpClient();
        private readonly string _baseUrl;

        public string WorldId = "friends";
        public string Player = "player";

        public ServerClient(string baseUrl)
        {
            _baseUrl = baseUrl.TrimEnd('/');
        }

        public async Task<bool> Health()
        {
            try
            {
                HttpResponseMessage response = await _http.GetAsync(_baseUrl + "/health");
                return response.IsSuccessStatusCode;
            }
            catch
            {
                return false;
            }
        }

        public async Task<string> Claim(byte nation)
        {
            string body = "{\"nation\":" + nation + ",\"player\":" + JsonSerializer.Serialize(Player) + "}";
            HttpResponseMessage response = await _http.PostAsync(_baseUrl + "/worlds/" + WorldId + "/claim", Json(body));
            string text = await response.Content.ReadAsStringAsync();
            return response.IsSuccessStatusCode ? null : text;
        }

        public async Task<string> Order(SimCommand command)
        {
            string body = "{\"player\":" + JsonSerializer.Serialize(Player) +
                          ",\"nation\":" + command.Actor +
                          ",\"type\":\"" + command.Type + "\"" +
                          ",\"targetNation\":" + command.TargetNation +
                          ",\"provinceId\":" + command.ProvinceId +
                          ",\"armyId\":" + command.ArmyId +
                          ",\"amount\":" + command.Amount +
                          ",\"textId\":" + command.TextId + "}";
            HttpResponseMessage response = await _http.PostAsync(_baseUrl + "/worlds/" + WorldId + "/orders", Json(body));
            return response.IsSuccessStatusCode ? null : await response.Content.ReadAsStringAsync();
        }

        public async Task Advance(int ticks)
        {
            string body = "{\"ticks\":" + ticks + "}";
            await _http.PostAsync(_baseUrl + "/worlds/" + WorldId + "/advance", Json(body));
        }

        public async Task<SharedState> State(long sinceTick)
        {
            string url = _baseUrl + "/worlds/" + WorldId + "/state?player=" + Uri.EscapeDataString(Player) + "&sinceTick=" + sinceTick;
            string text = await _http.GetStringAsync(url);
            return JsonSerializer.Deserialize<SharedState>(text, new JsonSerializerOptions { PropertyNameCaseInsensitive = true });
        }

        private static StringContent Json(string body)
        {
            return new StringContent(body, Encoding.UTF8, "application/json");
        }
    }

    public class SharedState
    {
        public long Tick { get; set; }
        public string Date { get; set; }
        public bool Paused { get; set; }
        public Dictionary<string, string> Claims { get; set; }
        public List<SharedNation> Nations { get; set; }
        public List<SharedArmy> Armies { get; set; }
        public List<SharedProvince> Provinces { get; set; }
        public List<SharedEvent> Events { get; set; }
    }

    public class SharedNation
    {
        public byte Id { get; set; }
        public string Name { get; set; }
        public int Provinces { get; set; }
        public int Treasury { get; set; }
        public int Manpower { get; set; }
    }

    public class SharedArmy
    {
        public int Id { get; set; }
        public byte Nation { get; set; }
        public int Province { get; set; }
        public int Strength { get; set; }
        public byte Morale { get; set; }
        public bool Moving { get; set; }
    }

    public class SharedProvince
    {
        public int Id { get; set; }
        public byte Owner { get; set; }
        public byte Controller { get; set; }
    }

    public class SharedEvent
    {
        public long Tick { get; set; }
        public string Type { get; set; }
        public byte Actor { get; set; }
        public byte Target { get; set; }
        public int Province { get; set; }
    }
}
