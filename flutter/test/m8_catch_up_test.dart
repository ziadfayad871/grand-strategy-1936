// M8 from the C# suite (M8_CatchUpTests.cs): coming back after days away - the
// world simulates in chunks and reports what was missed. Ported case for case.
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/assets/game_assets.dart';
import 'package:imperium/src/map/province_map.dart';
import 'package:imperium/src/sim/catch_up/catch_up_runner.dart';
import 'package:imperium/src/sim/sim_events.dart';
import 'package:imperium/src/sim/sim_model.dart';
import 'package:imperium/src/sim/simulation.dart';
import 'package:imperium/src/sim/simulation_config.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ProvinceMap map;

  setUpAll(() async {
    map = await GameAssets.loadMap('1936');
  });

  Simulation newSimulation(int seed) => Simulation.createNew(map, seed, SimulationConfig(), 1);

  test('CatchUpRunsTheWholeGapInChunks', () {
    final Simulation simulation = newSimulation(11);
    final CatchUpReport report = CatchUpRunner.run(simulation, 720, 240);

    expect(report.fromTick, 0);
    expect(report.toTick, 720);
    expect(report.chunks, 3);
    expect(report.ticksSimulated, 720);
    expect(report.elapsedMilliseconds, greaterThanOrEqualTo(0));
  });

  test('CatchUpLandsInTheSameStateAsRunningTheClockStraight', () {
    final Simulation chunked = newSimulation(12);
    final Simulation straight = newSimulation(12);

    final CatchUpReport report = CatchUpRunner.run(chunked, 480, 120);
    straight.advanceTo(480, false);
    expect(report.toTick, 480);

    // catch-up leaves a chunk marker in the event log on purpose, so the event
    // logs differ; everything that decides the future must not
    expect(chunked.world.events.ofType(EventType.catchUpChunk).length, 4);
    expect(chunked.world.tick, straight.world.tick);
    expect(chunked.world.rngState, straight.world.rngState);
    for (int i = 0; i < straight.world.provinces.length; i++) {
      expect(chunked.world.provinces[i].owner, straight.world.provinces[i].owner);
      expect(chunked.world.provinces[i].controller, straight.world.provinces[i].controller);
      expect(chunked.world.provinces[i].unrest, straight.world.provinces[i].unrest);
    }
    for (int i = 1; i < straight.world.nations.length; i++) {
      expect(chunked.world.nations[i].treasury, straight.world.nations[i].treasury);
      expect(chunked.world.nations[i].manpower, straight.world.nations[i].manpower);
      expect(chunked.world.nations[i].stability, straight.world.nations[i].stability);
    }
  });

  test('AnEmptyGapDoesNothing', () {
    final Simulation simulation = newSimulation(13);
    final CatchUpReport report = CatchUpRunner.run(simulation, 0, 240);
    expect(report.chunks, 0);
    expect(report.toTick, 0);
  });
}
