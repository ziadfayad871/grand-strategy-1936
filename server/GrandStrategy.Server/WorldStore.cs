using System;
using System.Collections.Concurrent;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using GrandStrategy.Sim.Commands;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.Events;
using GrandStrategy.Sim.Hosting;
using GrandStrategy.Sim.Map;
using GrandStrategy.Sim.World;

namespace GrandStrategy.Server
{
    /// <summary>
    /// One shared world per id, each with the nations friends have claimed and the orders they queued.
    /// The world is a single Simulation - the same class the phone runs offline - so a shared game and a
    /// single-player game cannot drift apart.
    /// </summary>
    public sealed class WorldStore
    {
        private readonly ConcurrentDictionary<string, WorldSession> _worlds = new ConcurrentDictionary<string, WorldSession>();
        private readonly string _mapPath;
        private readonly string _saveDirectory;

        public WorldStore(string mapPath, string saveDirectory)
        {
            _mapPath = mapPath;
            _saveDirectory = saveDirectory;
            Directory.CreateDirectory(_saveDirectory);
        }

        public WorldSession Get(string id, ulong seed)
        {
            return _worlds.GetOrAdd(id, key => new WorldSession(key, ProvinceMap.Load(_mapPath), seed, _saveDirectory));
        }
    }

    public sealed class WorldSession
    {
        private readonly object _gate = new object();
        private readonly string _savePath;
        private readonly Dictionary<string, byte[]> _ownerSnapshots = new Dictionary<string, byte[]>();

        public string Id { get; }
        public ProvinceMap Map { get; }
        public Simulation Simulation { get; }
        public SharedWorldHost Host { get; }

        public WorldSession(string id, ProvinceMap map, ulong seed, string saveDirectory)
        {
            Id = id;
            Map = map;
            Simulation = Simulation.CreateNew(map, seed, new SimulationConfig(), 1);
            Host = new SharedWorldHost(Simulation);
            _savePath = Path.Combine(saveDirectory, id + ".gsav");
        }

        public bool Claim(byte nation, string player, out string reason)
        {
            lock (_gate) return Host.Claim(nation, player, out reason);
        }

        public OrderTicket Submit(byte nation, SimCommand command, string player)
        {
            lock (_gate) return Host.Submit(nation, command, player);
        }

        public int Advance(int ticks)
        {
            lock (_gate)
            {
                int applied = 0;
                for (int i = 0; i < ticks; i++)
                {
                    applied += Host.ResolvePendingOrders();
                    Simulation.AdvanceOneTick();
                }
                File.WriteAllBytes(_savePath, Simulation.Save());
                return applied;
            }
        }

        public StateDto State(string player, long sinceTick)
        {
            lock (_gate)
            {
                WorldState world = Simulation.World;
                StateDto dto = new StateDto
                {
                    Tick = world.Tick,
                    Date = GrandStrategy.Sim.Narrative.ArabicText.DateAt(world.Tick),
                    Paused = world.Paused,
                    Claims = Host.Claims.ToDictionary(pair => pair.Key.ToString(), pair => pair.Value),
                    Nations = world.Nations.Skip(1).Where(n => n != null && !n.IsDefeated).Select(n => new NationDto
                    {
                        Id = n.Id,
                        Name = n.NameArabic,
                        Provinces = world.CountControlledBy(n.Id),
                        Treasury = n.Treasury,
                        Manpower = n.Manpower,
                        AtWar = n.AtWarWith.ToArray()
                    }).ToArray(),
                    Armies = world.Armies.Select(a => new ArmyDto
                    {
                        Id = a.Id,
                        Nation = a.Nation,
                        Province = a.ProvinceId,
                        Strength = a.Strength,
                        Morale = a.Morale,
                        Moving = a.IsMoving
                    }).ToArray()
                };

                byte[] previous;
                byte[] current = Snapshot(world);
                if (sinceTick <= 0 || !_ownerSnapshots.TryGetValue(player, out previous))
                {
                    dto.Provinces = AllProvinces(world);
                }
                else
                {
                    List<ProvinceDto> changed = new List<ProvinceDto>();
                    for (int i = 0; i < current.Length; i += 2)
                    {
                        if (previous[i] != current[i] || previous[i + 1] != current[i + 1])
                        {
                            changed.Add(new ProvinceDto { Id = i / 2, Owner = current[i], Controller = current[i + 1] });
                        }
                    }
                    dto.Provinces = changed.ToArray();
                }
                _ownerSnapshots[player ?? ""] = current;

                List<EventDto> events = new List<EventDto>();
                EventLog log = world.Events;
                for (int i = 0; i < log.Count; i++)
                {
                    SimEvent evt = log[i];
                    if (evt.Tick <= sinceTick) continue;
                    if (!evt.Visibility.IsVisibleTo(world.PlayerNation)) continue;
                    events.Add(new EventDto { Tick = evt.Tick, Type = evt.Type.ToString(), Actor = evt.Actor, Target = evt.Target, Province = evt.ProvinceId });
                    if (events.Count >= 100) break;
                }
                dto.Events = events.ToArray();
                return dto;
            }
        }

        private static byte[] Snapshot(WorldState world)
        {
            byte[] owners = new byte[world.Provinces.Length * 2];
            for (int i = 0; i < world.Provinces.Length; i++)
            {
                owners[i * 2] = world.Provinces[i].Owner;
                owners[i * 2 + 1] = world.Provinces[i].Controller;
            }
            return owners;
        }

        private static ProvinceDto[] AllProvinces(WorldState world)
        {
            ProvinceDto[] all = new ProvinceDto[world.Provinces.Length];
            for (int i = 0; i < world.Provinces.Length; i++)
            {
                all[i] = new ProvinceDto { Id = i, Owner = world.Provinces[i].Owner, Controller = world.Provinces[i].Controller };
            }
            return all;
        }
    }

    public sealed class StateDto
    {
        public long Tick { get; set; }
        public string Date { get; set; }
        public bool Paused { get; set; }
        public Dictionary<string, string> Claims { get; set; }
        public NationDto[] Nations { get; set; }
        public ArmyDto[] Armies { get; set; }
        public ProvinceDto[] Provinces { get; set; }
        public EventDto[] Events { get; set; }
    }

    public sealed class NationDto
    {
        public byte Id { get; set; }
        public string Name { get; set; }
        public int Provinces { get; set; }
        public int Treasury { get; set; }
        public int Manpower { get; set; }
        public byte[] AtWar { get; set; }
    }

    public sealed class ArmyDto
    {
        public int Id { get; set; }
        public byte Nation { get; set; }
        public int Province { get; set; }
        public int Strength { get; set; }
        public byte Morale { get; set; }
        public bool Moving { get; set; }
    }

    public sealed class ProvinceDto
    {
        public int Id { get; set; }
        public byte Owner { get; set; }
        public byte Controller { get; set; }
    }

    public sealed class EventDto
    {
        public long Tick { get; set; }
        public string Type { get; set; }
        public byte Actor { get; set; }
        public byte Target { get; set; }
        public int Province { get; set; }
    }

    public sealed class ClaimRequest
    {
        public byte Nation { get; set; }
        public string Player { get; set; }
    }

    public sealed class OrderRequest
    {
        public string Player { get; set; }
        public byte Nation { get; set; }
        public string Type { get; set; }
        public byte TargetNation { get; set; }
        public int ProvinceId { get; set; } = -1;
        public int ArmyId { get; set; } = -1;
        public int Amount { get; set; }
        public int TextId { get; set; }
    }

    public sealed class AdvanceRequest
    {
        public int Ticks { get; set; } = 1;
    }
}
