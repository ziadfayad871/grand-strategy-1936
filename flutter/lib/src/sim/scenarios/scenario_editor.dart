// Port of src/GrandStrategy.Sim/Scenarios/ScenarioEditor.cs.
//
// A scenario is a starting world described as data: the era, the seed, who the
// player is, and the province ownership changes the author made. It serializes
// to a short code that can be shared as a link, and it is applied by the same
// code that creates a normal world, so a shared scenario is exactly
// reproducible.
import 'dart:convert';
import 'dart:typed_data';

import '../../serialization/byte_io.dart';
import '../sim_model.dart';

class ScenarioProvinceOverride {
  int provinceId = 0;
  int owner = 0;
}

class ScenarioDefinition {
  String name = '';
  String era = '1936';
  int seed = 1936;
  int playerNation = 1;
  List<ScenarioProvinceOverride> overrides = <ScenarioProvinceOverride>[];
  List<int> humanNations = <int>[];
}

class ScenarioCodec {
  static const int version = 1;

  /// Compact binary, then URL-safe base64: short enough to paste into a chat as a link.
  static String encode(ScenarioDefinition scenario) {
    final ByteWriter writer = ByteWriter(256);
    writer.writeByte(version);
    writer.writeString(scenario.name);
    writer.writeString(scenario.era);
    writer.writeUInt64(scenario.seed);
    writer.writeByte(scenario.playerNation);
    writer.writeVarUInt(scenario.overrides.length);
    for (final ScenarioProvinceOverride change in scenario.overrides) {
      writer.writeVarInt(change.provinceId);
      writer.writeByte(change.owner);
    }
    writer.writeVarUInt(scenario.humanNations.length);
    for (final int nation in scenario.humanNations) {
      writer.writeByte(nation);
    }
    return _toBase64Url(writer.toArray());
  }

  static ScenarioDefinition decode(String code) {
    final ByteReader reader = ByteReader(_fromBase64Url(code));
    final int codeVersion = reader.readByte();
    if (codeVersion != version) {
      throw StateError('unsupported scenario code version $codeVersion');
    }
    final ScenarioDefinition scenario = ScenarioDefinition();
    scenario.name = reader.readString() ?? '';
    scenario.era = reader.readString() ?? '';
    scenario.seed = reader.readUInt64();
    scenario.playerNation = reader.readByte();
    final int overrideCount = reader.readVarUInt();
    for (int i = 0; i < overrideCount; i++) {
      scenario.overrides.add(ScenarioProvinceOverride()
        ..provinceId = reader.readVarInt()
        ..owner = reader.readByte());
    }
    final int humans = reader.readVarUInt();
    for (int i = 0; i < humans; i++) {
      scenario.humanNations.add(reader.readByte());
    }
    return scenario;
  }

  /// The share link. The host serves this path; the code is the whole scenario.
  static String shareLink(String baseUrl, ScenarioDefinition scenario) {
    String base = baseUrl;
    while (base.endsWith('/')) {
      base = base.substring(0, base.length - 1);
    }
    return '$base/scenario/${encode(scenario)}';
  }

  static void apply(WorldState world, ScenarioDefinition scenario) {
    for (final ScenarioProvinceOverride change in scenario.overrides) {
      if (change.provinceId < 0 || change.provinceId >= world.provinces.length) continue;
      world.provinces[change.provinceId].owner = change.owner;
      world.provinces[change.provinceId].controller = change.owner;
    }
    world.playerNation = scenario.playerNation;
    for (final int id in scenario.humanNations) {
      final NationState? nation = world.nation(id);
      if (nation != null) nation.isHumanControlled = true;
    }
  }

  static String _toBase64Url(Uint8List bytes) {
    final String text = base64Url.encode(bytes);
    int end = text.length;
    while (end > 0 && text.codeUnitAt(end - 1) == 0x3D) {
      end--;
    }
    return text.substring(0, end);
  }

  static Uint8List _fromBase64Url(String code) {
    String padded = code.replaceAll('-', '+').replaceAll('_', '/');
    final int remainder = padded.length % 4;
    if (remainder == 2) {
      padded += '==';
    } else if (remainder == 3) {
      padded += '=';
    }
    return Uint8List.fromList(base64.decode(padded));
  }
}
