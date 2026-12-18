// The campaign has to survive the app being closed: the engine hands over a save
// payload, SaveStore writes it to the device, and the next launch restores it.
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart' show ByteData, rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/bridge/game_bridge.dart';
import 'package:imperium/src/ui/game_controller.dart';
import 'package:imperium/src/ui/save_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('imperium-save-test');
  });

  tearDown(() async {
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  SaveStore store() => SaveStore(directory: () async => dir);

  Future<GameController> controller() async {
    final ByteData mapBytes = await rootBundle.load('assets/maps/world-2026.gsmap');
    final GameController c = GameController(GameBridge(mapBytes.buffer.asUint8List()));
    await c.loadEra('2026');
    return c;
  }

  test('AnEmptySlotReadsAsNothing', () async {
    expect(await store().read(), isNull);
  });

  test('ASaveWrittenToTheDeviceComesBackByteForByte', () async {
    final SaveStore saves = store();
    final Uint8List bytes = Uint8List.fromList(<int>[1, 2, 3, 4, 250]);
    await saves.write(bytes);
    final Uint8List? back = await saves.read();
    expect(back, isNotNull);
    expect(back, equals(bytes));
    // the temp file is gone, the slot is the only thing left
    expect(File('${dir.path}/${SaveStore.fileName}.tmp').existsSync(), isFalse);
    await saves.clear();
    expect(await saves.read(), isNull);
  });

  test('ACampaignSurvivesTheAppBeingClosed', () async {
    final SaveStore saves = store();
    final GameController first = await controller();
    first.startCampaign('EGY');
    expect(first.phase, Phase.playing);
    final int tick = first.state!['tick'] as int;

    expect(await first.saveToDevice(saves), isTrue);
    expect(await saves.read(), isNotNull);

    // a fresh launch: new bridge, new controller, same device slot
    final GameController second = await controller();
    expect(second.phase, isNot(Phase.playing));
    expect(await second.restoreFromDevice(saves), isTrue);
    expect(second.phase, Phase.playing);
    expect(second.state!['tick'], tick);
    expect(second.state!['player'], isNotNull);
    expect((second.state!['player'] as Map<String, dynamic>)['tag'], 'EGY');
  });

  test('AnUnreadableSlotFallsBackToAFreshStart', () async {
    final SaveStore saves = store();
    await saves.write(Uint8List.fromList(<int>[9, 9, 9, 9]));
    final GameController c = await controller();
    expect(await c.restoreFromDevice(saves), isFalse);
    expect(c.phase, isNot(Phase.playing));
  });

  test('SavingWithNoWorldRunningIsRefusedRatherThanWritingRubbish', () async {
    final SaveStore saves = store();
    final GameController c = await controller();
    expect(await c.saveToDevice(saves), isFalse);
    expect(await saves.read(), isNull);
  });
}
