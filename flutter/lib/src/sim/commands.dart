// Port of src/GrandStrategy.Sim/Commands/{CommandType,SimCommand,CommandResult,CommandCodec}.cs.
import 'dart:typed_data';

import '../serialization/byte_io.dart';

/// Every state change is one of these. Numeric values are wire values.
class CommandType {
  static const int none = 0;
  static const int selectProvince = 1;
  static const int toggleSelectProvince = 2;
  static const int clearSelection = 3;
  static const int pauseClock = 10;
  static const int resumeClock = 11;
  static const int setSpeed = 12;
  static const int recruitArmy = 20;
  static const int moveArmy = 21;
  static const int mergeArmies = 22;
  static const int disbandArmy = 23;
  static const int assignGeneral = 24;
  static const int setStance = 25;
  static const int setRoads = 118;
  static const int cyberAttack = 119;
  static const int buyTanks = 26;
  static const int buyPlanes = 27;
  static const int setTaxRate = 30;
  static const int buildFortification = 31;
  static const int buildBuilding = 32;
  static const int toggleAutomation = 33;
  static const int setGovernment = 34;
  static const int appointMinister = 35;
  static const int batchBuild = 36;
  static const int fundNuclearProgramme = 37;
  static const int nuclearStrike = 38;
  static const int acceptSubmission = 39;
  static const int refuseSubmission = 48;
  static const int refusePeace = 49;
  static const int declareWar = 40;
  static const int offerPeace = 41;
  static const int acceptPeace = 42;
  static const int proposeAlliance = 43;
  static const int acceptAlliance = 44;
  static const int breakTreaty = 45;
  static const int offerTribute = 46;
  static const int demandSubmission = 47;
  static const int inviteAlliance = 55;
  static const int aidAlly = 56;
  static const int lendToNation = 57;
  static const int takeImfLoan = 58;
  static const int buildBase = 59;
  static const int buildFleet = 65;
  static const int buildAirWing = 69;
  static const int startResearch = 77;
  static const int setAirMission = 75;
  static const int disbandAirWing = 76;
  static const int moveFleet = 66;
  static const int setFleetMission = 67;
  static const int disbandFleet = 68;
  static const int requestBase = 63;
  static const int closeBase = 64;
  static const int fundRebels = 50;
  static const int runSpyMission = 51;
  static const int setStandingOrders = 60;
  static const int advanceWorld = 61;
  static const int claimNation = 62;
  static const int setScenarioGoal = 70;
  static const int imposeSanctions = 91;
  static const int liftSanctions = 92;
  static const int signTradePact = 93;
  static const int fileCourtCase = 94;
  static const int splitArmy = 95;
  static const int suppressUnrest = 96;
  static const int improveRelations = 97;
  static const int propaganda = 98;
  static const int openEmbassy = 99;
  static const int closeEmbassy = 100;
  static const int mediate = 101;
  static const int callElection = 102;
  static const int addressPress = 103;
  static const int muzzlePress = 104;
  static const int setInterestRate = 105;
  static const int setTariff = 106;
  static const int setProvinceOwner = 107;
  static const int setProvinceStats = 108;
  static const int setSocietySpend = 109;
  static const int giftCharacter = 110;
  static const int convertFactory = 111;
  static const int answerCard = 112;
  static const int claimProvince = 113;
  static const int startFocus = 115;
  static const int buildMissile = 85;
  static const int launchMissile = 86;
  static const int stopArmy = 116;
  static const int setPace = 117;
  static const int addFrontTile = 120;
  static const int activateFront = 121;
  static const int clearFront = 122;
  static const int applyCheat = 80;
  static const int establishTradeRoute = 123;
  static const int dissolveTradeRoute = 124;
  static const int sailFleet = 125;
  static const int unloadFleet = 126;
  static const int festival = 127;
  static const int assimilate = 128;
  static const int investEconomy = 129;
  static const int investInfrastructure = 130;
  static const int plunder = 131;
  static const int genocide = 132;
  static const int abandonProvince = 133;
  static const int recruitQueue = 134;
  static const int cancelRecruit = 135;
}

class CommandOutcome {
  static const int accepted = 0;
  static const int rejectedUnknownType = 1;
  static const int rejectedInvalidActor = 2;
  static const int rejectedInvalidTarget = 3;
  static const int rejectedNotAllowed = 4;
  static const int rejectedNoSuchArmy = 5;
  static const int rejectedNoSupply = 6;
  static const int rejectedInsufficientFunds = 7;
  static const int rejectedAtWar = 8;
  static const int rejectedNotAtWar = 9;
}

class SimCommand {
  final int type;
  final int actor;
  final int targetNation;
  final int provinceId;
  final int armyId;
  final int amount;
  final int issuedTick;
  final int textId;

  const SimCommand(
    this.type,
    this.actor,
    this.issuedTick, {
    this.targetNation = 0,
    this.provinceId = -1,
    this.armyId = -1,
    this.amount = 0,
    this.textId = 0,
  });

  factory SimCommand.select(int actor, int provinceId, int tick) =>
      SimCommand(CommandType.selectProvince, actor, tick, provinceId: provinceId);

  @override
  bool operator ==(Object other) {
    return other is SimCommand &&
        type == other.type &&
        actor == other.actor &&
        targetNation == other.targetNation &&
        provinceId == other.provinceId &&
        armyId == other.armyId &&
        amount == other.amount &&
        issuedTick == other.issuedTick &&
        textId == other.textId;
  }

  @override
  int get hashCode {
    int hash = type;
    hash = (hash * 397) ^ actor;
    hash = (hash * 397) ^ targetNation;
    hash = (hash * 397) ^ provinceId;
    hash = (hash * 397) ^ armyId;
    hash = (hash * 397) ^ amount;
    hash = (hash * 397) ^ issuedTick.hashCode;
    hash = (hash * 397) ^ textId;
    return hash;
  }

  @override
  String toString() => 'type=$type(actor=$actor, target=$targetNation, prov=$provinceId, army=$armyId, '
      'amount=$amount, tick=$issuedTick, text=$textId)';
}

class CommandResult {
  final int outcome;
  final SimCommand command;
  final int affectedArmyId;

  const CommandResult(this.outcome, this.command, [this.affectedArmyId = -1]);

  bool get accepted => outcome == CommandOutcome.accepted;
}

class CommandCodec {
  static const int version = 1;

  static List<int> encode(SimCommand command) {
    final ByteWriter writer = ByteWriter(32);
    _write(writer, command);
    return writer.toArray();
  }

  static List<int> encodeBatch(List<SimCommand> commands) {
    final ByteWriter writer = ByteWriter(32 * (commands.length + 1));
    writer.writeByte(version);
    writer.writeVarUInt(commands.length);
    for (final SimCommand command in commands) {
      _write(writer, command);
    }
    return writer.toArray();
  }

  static SimCommand decode(List<int> bytes) {
    final ByteReader reader = ByteReader(bytes is Uint8List ? bytes : Uint8List.fromList(bytes));
    return _read(reader);
  }

  static List<SimCommand> decodeBatch(List<int> bytes) {
    final ByteReader reader = ByteReader(bytes is Uint8List ? bytes : Uint8List.fromList(bytes));
    final int v = reader.readByte();
    if (v != version) throw StateError('unknown command batch version $v');
    final int count = reader.readVarUInt();
    final List<SimCommand> commands = [];
    for (int i = 0; i < count; i++) {
      commands.add(_read(reader));
    }
    return commands;
  }

  static void _write(ByteWriter writer, SimCommand command) {
    writer.writeUInt16(command.type);
    writer.writeByte(command.actor);
    writer.writeByte(command.targetNation);
    writer.writeVarInt(command.provinceId);
    writer.writeVarInt(command.armyId);
    writer.writeVarInt(command.amount);
    writer.writeInt64(command.issuedTick);
    writer.writeVarInt(command.textId);
  }

  static SimCommand _read(ByteReader reader) {
    final int type = reader.readUInt16();
    final int actor = reader.readByte();
    final int target = reader.readByte();
    final int province = reader.readVarInt();
    final int army = reader.readVarInt();
    final int amount = reader.readVarInt();
    final int tick = reader.readInt64();
    final int text = reader.readVarInt();
    return SimCommand(type, actor, tick,
        targetNation: target, provinceId: province, armyId: army, amount: amount, textId: text);
  }
}
