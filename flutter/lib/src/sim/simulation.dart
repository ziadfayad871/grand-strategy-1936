// Port of src/GrandStrategy.Sim/Simulation/Simulation.cs (core shell; tick logic added with the systems).
import '../core/deterministic_random.dart';
import '../map/province_map.dart';
import 'military/sea_routes.dart';
import 'sim_model.dart';
import 'simulation_config.dart';

class Simulation {
  ProvinceMap map;
  WorldState world;
  SimulationConfig config;
  SeaRoutes sea;
  DeterministicRandom rng;

  Simulation(this.map, this.world, this.config)
      : sea = SeaRoutes(map, config.seaLinkDegrees, config.maxSeaLinks),
        rng = DeterministicRandom(world.rngState);
}
