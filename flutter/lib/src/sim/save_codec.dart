// Port of src/GrandStrategy.Sim/Persistence/SaveCodec.cs (version 39).
import 'dart:typed_data';

import '../core/hashing.dart';
import '../map/province_map.dart';
import '../serialization/byte_io.dart';
import 'sim_events.dart';
import 'sim_model.dart';
import 'world_tables.dart';
import 'economy/central_bank.dart';
import 'economy/customs.dart';
import 'world/society.dart';
import 'world/ministry.dart';
import 'world/government.dart';
import 'world/subject.dart';
import 'politics/faction_system.dart';

class SaveCodec {
  static const int version = 41;
  static const List<int> _magic = [0x47, 0x53, 0x53, 0x56]; // GSSV

  static Uint8List write(WorldState world) {
    final ByteWriter writer = ByteWriter(1024 * 1024);
    writer.writeRaw(_magic);
    writer.writeUInt16(version);
    writer.writeUInt16(0);
    writer.writeUInt64(world.seed);
    writer.writeUInt64(world.rngState);
    writer.writeInt64(world.tick);
    writer.writeInt64(world.lastCheckpointTick);
    writer.writeBool(world.paused);
    writer.writeBool(world.cheatsEnabled);
    writer.writeByte(world.difficultyLevel);
    writer.writeByte(world.speed);
    writer.writeByte(world.playerNation);
    writer.writeVarInt(world.selectedProvince);
    writer.writeVarUInt(world.selectedProvinces.length);
    for (final int p in world.selectedProvinces) {
      writer.writeVarInt(p);
    }
    writer.writeVarInt(world.nextArmyId);
    writer.writeVarInt(world.nextTreatyId);
    writer.writeVarInt(world.nextGeneralId);
    writer.writeVarInt(world.nextLoanId);
    writer.writeVarUInt(world.sanctions.length);
    for (final Sanction s in world.sanctions) {
      writer.writeByte(s.imposer);
      writer.writeByte(s.target);
      writer.writeInt64(s.sinceTick);
    }
    writer.writeVarUInt(world.tradePacts.length);
    for (final TradePact p in world.tradePacts) {
      writer.writeByte(p.first);
      writer.writeByte(p.second);
      writer.writeInt64(p.sinceTick);
    }
    writer.writeVarUInt(world.loans.length);
    for (final Loan loan in world.loans) {
      writer.writeVarInt(loan.id);
      writer.writeByte(loan.lender);
      writer.writeByte(loan.borrower);
      writer.writeVarInt(loan.principal);
      writer.writeVarInt(loan.outstanding);
      writer.writeVarInt(loan.ratePermille);
      writer.writeVarInt(loan.termMonths);
      writer.writeVarInt(loan.monthlyPayment);
      writer.writeVarInt(loan.originatedTick);
      writer.writeByte(loan.kind);
      writer.writeVarInt(loan.missedPayments);
      writer.writeVarInt(loan.conditionBreaches);
      writer.writeBool(loan.defaulted);
    }
    writer.writeVarInt(world.nextBaseId);
    writer.writeVarUInt(world.bases.length);
    for (final MilitaryBase b in world.bases) {
      writer.writeVarInt(b.id);
      writer.writeVarInt(b.provinceId);
      writer.writeByte(b.owner);
      writer.writeByte(b.host);
      writer.writeByte(b.kind);
      writer.writeString(b.name);
      writer.writeVarInt(b.builtTick);
      writer.writeBool(b.granted);
    }
    writer.writeVarInt(world.nextFleetId);
    writer.writeVarUInt(world.fleets.length);
    for (final Fleet fleet in world.fleets) {
      writer.writeVarInt(fleet.id);
      writer.writeByte(fleet.nation);
      writer.writeVarInt(fleet.provinceId);
      writer.writeVarInt(fleet.ships);
      writer.writeVarInt(fleet.strength);
      writer.writeByte(fleet.mission);
      writer.writeVarInt(fleet.moveTarget);
      writer.writeByte(fleet.moveProgress);
      writer.writeVarInt(fleet.seaZone);
    }
    writer.writeVarInt(world.nextWingId);
    writer.writeVarUInt(world.airWings.length);
    for (final AirWing wing in world.airWings) {
      writer.writeVarInt(wing.id);
      writer.writeByte(wing.nation);
      writer.writeVarInt(wing.provinceId);
      writer.writeVarInt(wing.planes);
      writer.writeByte(wing.mission);
    }
    writer.writeVarUInt(world.nations.length);
    for (final NationState nation in world.nations) {
      writer.writeByte(nation.id);
      writer.writeString(nation.tag);
      writer.writeString(nation.name);
      writer.writeString(nation.nameArabic);
      writer.writeVarInt(nation.capitalProvince);
      writer.writeVarInt(nation.treasury);
      writer.writeVarInt(nation.manpower);
      writer.writeByte(nation.stability);
      for (int f = 0; f < FactionSystem.count; f++) {
        writer.writeByte(nation.factionMood[f]);
      }
      for (int f = 0; f < FactionSystem.count; f++) {
        writer.writeByte(nation.factionInfluence[f]);
      }
      writer.writeByte(nation.warExhaustion);
      writer.writeByte(nation.taxRate);
      writer.writeByte(nation.government);
      writer.writeByte(nation.subject);
      writer.writeByte(nation.overlord);
      writer.writeByte(nation.pendingDemandFrom);
      writer.writeInt64(nation.demandExpiresTick);
      writer.writeByte(nation.pendingPeaceFrom);
      writer.writeInt64(nation.peaceExpiresTick);
      writer.writeByte(nation.rulingParty);
      for (int party = 0; party < 4; party++) {
        writer.writeByte(nation.partyShare[party]);
      }
      writer.writeInt64(nation.nextElectionTick);
      writer.writeVarInt(nation.missilesShort);
      writer.writeVarInt(nation.missilesLong);
      writer.writeByte(nation.nuclearProgress);
      writer.writeBool(nation.hasWarhead);
      for (int m = 0; m < Ministries.count; m++) {
        final Minister minister = nation.ministers[m];
        writer.writeByte(minister.competence);
        writer.writeByte(minister.loyalty);
      }
      writer.writeDouble(nation.weights.aggression);
      writer.writeDouble(nation.weights.caution);
      writer.writeDouble(nation.weights.trade);
      writer.writeDouble(nation.weights.revenge);
      writer.writeBool(nation.isPlayer);
      writer.writeBool(nation.isHumanControlled);
      writer.writeBool(nation.isAway);
      writer.writeBool(nation.isDefeated);
      writer.writeInt64(nation.defeatedTick);
      writer.writeVarInt(nation.treatyBreaks);
      writer.writeVarInt(nation.allyBetrayals);
      writer.writeVarInt(nation.provincesTaken);
      writer.writeVarInt(nation.warsDeclared);
      writer.writeByte(nation.goal.kind);
      writer.writeVarInt(nation.goal.target);
      writer.writeInt64(nation.goal.deadlineTick);
      writer.writeBool(nation.goalAchieved);
      writer.writeVarInt(nation.tradeIncome);
      writer.writeRaw(nation.grievances);
      writer.writeVarUInt(nation.allies.length);
      for (final int a in nation.allies) {
        writer.writeByte(a);
      }
      writer.writeVarUInt(nation.atWarWith.length);
      for (final int e in nation.atWarWith) {
        writer.writeByte(e);
      }
      writer.writeBool(nation.standing.defend);
      writer.writeBool(nation.standing.attackWhenStronger);
      writer.writeBool(nation.standing.recruitWhenRich);
      writer.writeByte(nation.standing.aggressionOverride);
      writer.writeVarInt(nation.standing.minimumGarrison);
      writer.writeVarInt(nation.food);
      writer.writeVarInt(nation.water);
      writer.writeVarInt(nation.goods);
      writer.writeVarInt(nation.weapons);
      writer.writeBool(nation.autoBuild);
      writer.writeBool(nation.autoArmy);
      writer.writeVarInt(nation.autoBuildReserve);
      writer.writeByte(nation.researchTech);
      writer.writeVarInt(nation.researchProgress);
      writer.writeVarUInt(nation.techs.length);
      for (final int t in nation.techs) {
        writer.writeByte(t);
      }
    }
    writer.writeVarUInt(world.provinces.length);
    for (final ProvinceState province in world.provinces) {
      writer.writeVarInt(province.id);
      writer.writeByte(province.owner);
      writer.writeByte(province.controller);
      writer.writeByte(province.fortification);
      writer.writeByte(province.unrest);
      writer.writeByte(province.supplyLevel);
      writer.writeVarInt(province.population);
      writer.writeVarInt(province.wealth);
      writer.writeInt64(province.occupiedSince);
      writer.writeByte(province.occupiedFrom);
      writer.writeBool(province.isCapital);
      writer.writeString(province.nameArabic);
      writer.writeString(province.name);
      writer.writeByte(province.building);
      writer.writeByte(province.buildProgress);
      writer.writeVarInt(province.food);
      writer.writeVarInt(province.water);
      writer.writeVarInt(province.goods);
      writer.writeVarInt(province.weapons);
      writer.writeByte(province.literacy);
      writer.writeByte(province.health);
      writer.writeVarUInt(province.memory.length);
      for (final ProvinceMemoryEntry entry in province.memory) {
        writer.writeInt64(entry.tick);
        writer.writeByte(entry.kind);
        writer.writeByte(entry.actor);
        writer.writeByte(entry.victim);
        writer.writeVarInt(entry.value);
      }
      writer.writeByte(province.claimedBy);
      writer.writeInt64(province.claimedSince);
      writer.writeByte(province.resistance);
    }
    writer.writeVarUInt(world.armies.length);
    for (final Army army in world.armies) {
      writer.writeVarInt(army.id);
      writer.writeByte(army.nation);
      writer.writeVarInt(army.provinceId);
      writer.writeVarInt(army.strength);
      writer.writeByte(army.morale);
      writer.writeByte(army.supply);
      writer.writeByte(army.stance);
      writer.writeByte(army.useRoads ? 1 : 0);
      writer.writeVarInt(army.moveTarget);
      writer.writeByte(army.moveProgress);
      writer.writeVarInt(army.generalId);
      writer.writeVarInt(army.experience);
      writer.writeInt64(army.createdTick);
      writer.writeVarInt(army.tanks);
      writer.writeVarInt(army.planes);
      writer.writeVarInt(army.fuel);
      writer.writeByte(army.fastPace ? 1 : 0);
      writer.writeVarInt(army.frontTile);
    }
    writer.writeVarUInt(world.treaties.length);
    for (final Treaty treaty in world.treaties) {
      writer.writeVarInt(treaty.id);
      writer.writeByte(treaty.kind);
      writer.writeByte(treaty.a);
      writer.writeByte(treaty.b);
      writer.writeInt64(treaty.sinceTick);
      writer.writeInt64(treaty.expiryTick);
      writer.writeByte(treaty.brokenBy);
      writer.writeInt64(treaty.brokenTick);
    }
    writer.writeVarUInt(world.generals.length);
    for (final General general in world.generals) {
      writer.writeVarInt(general.id);
      writer.writeByte(general.nation);
      writer.writeString(general.nameKey);
      writer.writeByte(general.skill);
      writer.writeByte(general.loyalty);
      writer.writeVarInt(general.battles);
      writer.writeBool(general.refused);
    }
    writer.writeVarUInt(world.supplyDistance.length);
    for (final int d in world.supplyDistance) {
      writer.writeVarInt(d);
    }
    int relationPairs = 0;
    for (int a = 0; a < world.nations.length; a++) {
      for (int b = a + 1; b < world.nations.length; b++) {
        if (world.relations[a * world.nations.length + b] != 0) relationPairs++;
      }
    }
    writer.writeVarUInt(relationPairs);
    for (int a = 0; a < world.nations.length; a++) {
      for (int b = a + 1; b < world.nations.length; b++) {
        final int value = world.relations[a * world.nations.length + b];
        if (value == 0) continue;
        writer.writeByte(a);
        writer.writeByte(b);
        writer.writeByte(value < 0 ? value + 256 : value);
      }
    }
    writer.writeVarUInt(world.embassies.length);
    for (final Embassy e in world.embassies) {
      writer.writeByte(e.owner);
      writer.writeByte(e.host);
      writer.writeVarInt(e.sinceTick);
    }
    writer.writeVarUInt(world.press.length);
    for (final PressItem p in world.press) {
      writer.writeByte(p.nation);
      writer.writeByte(p.kind);
      writer.writeVarInt(p.heat);
      writer.writeVarInt(p.sinceTick);
    }
    int muzzled = 0;
    for (int n = 1; n < world.nations.length; n++) {
      if (world.nations[n].pressMuzzles > 0) muzzled++;
    }
    writer.writeVarUInt(muzzled);
    for (int n = 1; n < world.nations.length; n++) {
      if (world.nations[n].pressMuzzles <= 0) continue;
      writer.writeByte(n);
      writer.writeVarInt(world.nations[n].pressMuzzles);
    }
    int moneyRows = 0;
    for (int n = 1; n < world.nations.length; n++) {
      final NationState row = world.nations[n];
      final bool moved = row.interestRate != CentralBank.neutralRate ||
          row.inflation != 0 ||
          row.tariffRate != Customs.defaultTariff ||
          row.educationSpend != Society.defaultSpend ||
          row.healthSpend != Society.defaultSpend;
      if (moved) moneyRows++;
    }
    writer.writeVarUInt(moneyRows);
    for (int n = 1; n < world.nations.length; n++) {
      final NationState state = world.nations[n];
      if (state.interestRate == CentralBank.neutralRate &&
          state.inflation == 0 &&
          state.tariffRate == Customs.defaultTariff &&
          state.educationSpend == Society.defaultSpend &&
          state.healthSpend == Society.defaultSpend) {
        continue;
      }
      writer.writeByte(n);
      writer.writeByte(state.interestRate);
      writer.writeVarInt(state.inflation);
      writer.writeVarUInt(state.inflationHistory.length);
      for (final int h in state.inflationHistory) {
        writer.writeVarInt(h);
      }
      writer.writeByte(state.tariffRate);
      writer.writeByte(state.educationSpend);
      writer.writeByte(state.healthSpend);
    }
    writer.writeVarUInt(world.nations.length);
    for (final NationState focused in world.nations) {
      writer.writeVarInt(focused.focusId);
      writer.writeByte(focused.focusProgress);
      writer.writeVarInt(focused.focusesDone);
    }
    writer.writeVarUInt(world.wars.length);
    for (final War war in world.wars) {
      writer.writeVarInt(war.id);
      writer.writeByte(war.attacker);
      writer.writeByte(war.defender);
      writer.writeInt64(war.startTick);
      writer.writeByte(war.goal);
      writer.writeVarInt(war.goalProvince);
      writer.writeInt64(war.endTick);
    }
    for (final NationState nation in world.nations) {
      writer.writeBool(nation.frontActive);
      writer.writeVarUInt(nation.frontTiles.length);
      for (final int tile in nation.frontTiles) {
        writer.writeVarInt(tile);
      }
    }
    writer.writeVarUInt(world.recruitOrders.length);
    for (final RecruitOrder order in world.recruitOrders) {
      writer.writeVarInt(order.provinceId);
      writer.writeByte(order.nation);
      writer.writeVarInt(order.target);
      writer.writeVarInt(order.ready);
      writer.writeVarInt(order.perTurn);
      writer.writeVarInt(order.moveTo);
      writer.writeVarInt(order.startedTick);
    }
    world.events.write(writer);
    world.decisions.write(writer);

    final Uint8List body = writer.toArray();
    final int checksum = Hashing.fnv1a64(body);
    final ByteWriter finalWriter = ByteWriter(body.length + 8);
    finalWriter.writeRaw(body);
    finalWriter.writeUInt64(checksum);
    return finalWriter.toArray();
  }

  static WorldState readWorld(Uint8List bytes, ProvinceMap? map) {
    if (bytes.length < 24) throw StateError('save file is too small');
    if (bytes[0] != _magic[0] || bytes[1] != _magic[1] || bytes[2] != _magic[2] || bytes[3] != _magic[3]) {
      throw StateError('not a GSSV save file');
    }
    final int bodyLength = bytes.length - 8;
    final Uint8List body = Uint8List.sublistView(bytes, 0, bodyLength);
    int expected = 0;
    for (int i = 0; i < 8; i++) {
      expected |= bytes[bodyLength + i] << (8 * i);
    }
    if (Hashing.fnv1a64(body) != expected) throw StateError('save file checksum mismatch');

    final ByteReader reader = ByteReader(bytes);
    reader.readRaw(4);
    final int version = reader.readUInt16();
    if (version < 1 || version > SaveCodec.version) {
      throw StateError('unsupported save version $version');
    }
    reader.readUInt16();

    final WorldState world = WorldState();
    world.seed = reader.readUInt64();
    world.rngState = reader.readUInt64();
    world.tick = reader.readInt64();
    world.lastCheckpointTick = reader.readInt64();
    world.paused = reader.readBool();
    if (version >= 14) world.cheatsEnabled = reader.readBool();
    if (version >= 24) world.difficultyLevel = reader.readByte();
    world.speed = reader.readByte();
    world.playerNation = reader.readByte();
    world.selectedProvince = reader.readVarInt();
    if (version >= 8) {
      final int selectionCount = reader.readVarUInt();
      for (int i = 0; i < selectionCount; i++) {
        world.selectedProvinces.add(reader.readVarInt());
      }
    }
    world.nextArmyId = reader.readVarInt();
    world.nextTreatyId = reader.readVarInt();
    world.nextGeneralId = reader.readVarInt();
    if (version >= 15) {
      world.nextLoanId = reader.readVarInt();
      if (version >= 23) {
        final int sanctionCount = reader.readVarUInt();
        for (int i = 0; i < sanctionCount; i++) {
          world.sanctions.add(Sanction()
            ..imposer = reader.readByte()
            ..target = reader.readByte()
            ..sinceTick = reader.readInt64());
        }
        final int pactCount = reader.readVarUInt();
        for (int i = 0; i < pactCount; i++) {
          world.tradePacts.add(TradePact()
            ..first = reader.readByte()
            ..second = reader.readByte()
            ..sinceTick = reader.readInt64());
        }
      }
      final int loanCount = reader.readVarUInt();
      for (int i = 0; i < loanCount; i++) {
        world.loans.add(Loan()
          ..id = reader.readVarInt()
          ..lender = reader.readByte()
          ..borrower = reader.readByte()
          ..principal = reader.readVarInt()
          ..outstanding = reader.readVarInt()
          ..ratePermille = reader.readVarInt()
          ..termMonths = reader.readVarInt()
          ..monthlyPayment = reader.readVarInt()
          ..originatedTick = reader.readVarInt()
          ..kind = reader.readByte()
          ..missedPayments = reader.readVarInt()
          ..conditionBreaches = reader.readVarInt()
          ..defaulted = reader.readBool());
      }
    }
    if (version >= 16) {
      world.nextBaseId = reader.readVarInt();
      final int baseCount = reader.readVarUInt();
      for (int i = 0; i < baseCount; i++) {
        world.bases.add(MilitaryBase()
          ..id = reader.readVarInt()
          ..provinceId = reader.readVarInt()
          ..owner = reader.readByte()
          ..host = reader.readByte()
          ..kind = reader.readByte()
          ..name = reader.readString() ?? ''
          ..builtTick = reader.readVarInt()
          ..granted = reader.readBool());
      }
    }
    if (version >= 17) {
      world.nextFleetId = reader.readVarInt();
      final int fleetCount = reader.readVarUInt();
      for (int i = 0; i < fleetCount; i++) {
        world.fleets.add(Fleet()
          ..id = reader.readVarInt()
          ..nation = reader.readByte()
          ..provinceId = reader.readVarInt()
          ..ships = reader.readVarInt()
          ..strength = reader.readVarInt()
          ..mission = reader.readByte()
          ..moveTarget = reader.readVarInt()
          ..moveProgress = reader.readByte()
          ..seaZone = version >= 40 ? reader.readVarInt() : -1);
      }
    }
    if (version >= 18) {
      world.nextWingId = reader.readVarInt();
      final int wingCount = reader.readVarUInt();
      for (int i = 0; i < wingCount; i++) {
        world.airWings.add(AirWing()
          ..id = reader.readVarInt()
          ..nation = reader.readByte()
          ..provinceId = reader.readVarInt()
          ..planes = reader.readVarInt()
          ..mission = reader.readByte());
      }
    }

    final int nationCount = reader.readVarUInt();
    world.nations = List<NationState>.generate(nationCount, (_) => NationState());
    for (int i = 0; i < nationCount; i++) {
      final NationState nation = NationState();
      nation.id = reader.readByte();
      nation.tag = reader.readString() ?? '';
      nation.name = reader.readString() ?? '';
      nation.nameArabic = reader.readString() ?? '';
      nation.capitalProvince = reader.readVarInt();
      nation.treasury = reader.readVarInt();
      nation.manpower = reader.readVarInt();
      nation.stability = reader.readByte();
      if (version >= 38) {
        for (int f = 0; f < FactionSystem.count; f++) {
          nation.factionMood[f] = reader.readByte();
        }
        for (int f = 0; f < FactionSystem.count; f++) {
          nation.factionInfluence[f] = reader.readByte();
        }
      }
      nation.warExhaustion = reader.readByte();
      nation.taxRate = reader.readByte();
      nation.government = version >= 5 ? reader.readByte() : Government.monarchy;
      if (version >= 7) {
        nation.subject = reader.readByte();
        nation.overlord = reader.readByte();
      }
      if (version >= 11) nation.pendingDemandFrom = reader.readByte();
      if (version >= 12) nation.demandExpiresTick = reader.readInt64();
      if (version >= 13) {
        nation.pendingPeaceFrom = reader.readByte();
        nation.peaceExpiresTick = reader.readInt64();
      }
      if (version >= 21) {
        nation.rulingParty = reader.readByte();
        for (int party = 0; party < 4; party++) {
          nation.partyShare[party] = reader.readByte();
        }
        nation.nextElectionTick = reader.readInt64();
      }
      if (version >= 22) {
        nation.missilesShort = reader.readVarInt();
        nation.missilesLong = reader.readVarInt();
      }
      if (version >= 9) {
        nation.nuclearProgress = reader.readByte();
        nation.hasWarhead = reader.readBool();
      }
      for (int m = 0; m < Ministries.count; m++) {
        final int competence = version >= 6 ? reader.readByte() : 50;
        final int loyalty = version >= 6 ? reader.readByte() : 50;
        nation.ministers[m] = Minister(competence, loyalty);
      }
      nation.weights = NationWeights(
          reader.readDouble(), reader.readDouble(), reader.readDouble(), reader.readDouble());
      nation.isPlayer = reader.readBool();
      nation.isHumanControlled = reader.readBool();
      nation.isAway = reader.readBool();
      nation.isDefeated = reader.readBool();
      nation.defeatedTick = reader.readInt64();
      nation.treatyBreaks = reader.readVarInt();
      nation.allyBetrayals = reader.readVarInt();
      nation.provincesTaken = reader.readVarInt();
      nation.warsDeclared = reader.readVarInt();
      nation.goal = ScenarioGoal(reader.readByte(), reader.readVarInt(), reader.readInt64());
      nation.goalAchieved = reader.readBool();
      nation.tradeIncome = version >= 4 ? reader.readVarInt() : 0;
      nation.grievances = Uint8List.fromList(reader.readRaw(256));
      final int allies = reader.readVarUInt();
      for (int k = 0; k < allies; k++) {
        nation.allies.add(reader.readByte());
      }
      final int enemies = reader.readVarUInt();
      for (int k = 0; k < enemies; k++) {
        nation.atWarWith.add(reader.readByte());
      }
      nation.standing = StandingOrders()
        ..defend = reader.readBool()
        ..attackWhenStronger = reader.readBool()
        ..recruitWhenRich = reader.readBool()
        ..aggressionOverride = reader.readByte()
        ..minimumGarrison = reader.readVarInt();
      if (version >= 3) {
        nation.food = reader.readVarInt();
        nation.water = reader.readVarInt();
        nation.goods = reader.readVarInt();
        nation.weapons = reader.readVarInt();
        nation.autoBuild = reader.readBool();
        nation.autoArmy = reader.readBool();
        nation.autoBuildReserve = reader.readVarInt();
      }
      if (version >= 19) {
        nation.researchTech = reader.readByte();
        nation.researchProgress = reader.readVarInt();
        final int techCount = reader.readVarUInt();
        for (int k = 0; k < techCount; k++) {
          nation.techs.add(reader.readByte());
        }
      }
      world.nations[i] = nation;
    }

    final int provinceCount = reader.readVarUInt();
    world.provinces = List<ProvinceState>.generate(provinceCount, (_) => ProvinceState());
    for (int i = 0; i < provinceCount; i++) {
      final ProvinceState province = ProvinceState();
      province.id = reader.readVarInt();
      province.owner = reader.readByte();
      province.controller = reader.readByte();
      province.fortification = reader.readByte();
      province.unrest = reader.readByte();
      province.supplyLevel = reader.readByte();
      province.population = reader.readVarInt();
      province.wealth = reader.readVarInt();
      province.occupiedSince = reader.readInt64();
      province.occupiedFrom = reader.readByte();
      province.isCapital = reader.readBool();
      if (version >= 2) province.nameArabic = reader.readString() ?? '';
      if (version >= 20) province.name = reader.readString() ?? '';
      if (province.name.isEmpty && map != null && province.id >= 0 && province.id < map.provinceCount) {
        province.name = map.provinces[province.id].name;
      }
      if (map != null && province.id >= 0 && province.id < map.provinceCount) {
        province.religion = Uint8List.fromList(map.provinces[province.id].religion);
      }
      if (version >= 3) {
        province.building = reader.readByte();
        province.buildProgress = reader.readByte();
        province.food = reader.readVarInt();
        province.water = reader.readVarInt();
        province.goods = reader.readVarInt();
        province.weapons = reader.readVarInt();
      }
      if (version >= 31) {
        province.literacy = reader.readByte();
        province.health = reader.readByte();
      }
      final int memory = reader.readVarUInt();
      for (int k = 0; k < memory; k++) {
        final int tick = reader.readInt64();
        final int kind = reader.readByte();
        final int actor = reader.readByte();
        final int victim = reader.readByte();
        final int value = reader.readVarInt();
        province.memory.add(ProvinceMemoryEntry(tick, kind, actor, victim, value));
      }
      if (version >= 32) {
        province.claimedBy = reader.readByte();
        province.claimedSince = reader.readInt64();
      }
      if (version >= 34) province.resistance = reader.readByte();
      world.provinces[i] = province;
    }

    final int armyCount = reader.readVarUInt();
    for (int i = 0; i < armyCount; i++) {
      final Army army = Army();
      army.id = reader.readVarInt();
      army.nation = reader.readByte();
      army.provinceId = reader.readVarInt();
      army.strength = reader.readVarInt();
      army.morale = reader.readByte();
      army.supply = reader.readByte();
      army.stance = reader.readByte();
      army.useRoads = version < 37 || reader.readByte() != 0;
      army.moveTarget = reader.readVarInt();
      army.moveProgress = reader.readByte();
      army.generalId = reader.readVarInt();
      army.experience = reader.readVarInt();
      army.createdTick = reader.readInt64();
      if (version >= 10) {
        army.tanks = reader.readVarInt();
        army.planes = reader.readVarInt();
      }
      army.fuel = version >= 36 ? reader.readVarInt() : Army.fuelCapacity;
      army.fastPace = version >= 36 && reader.readByte() != 0;
      if (version >= 39) army.frontTile = reader.readVarInt();
      world.armies.add(army);
    }

    final int treatyCount = reader.readVarUInt();
    for (int i = 0; i < treatyCount; i++) {
      world.treaties.add(Treaty()
        ..id = reader.readVarInt()
        ..kind = reader.readByte()
        ..a = reader.readByte()
        ..b = reader.readByte()
        ..sinceTick = reader.readInt64()
        ..expiryTick = reader.readInt64()
        ..brokenBy = reader.readByte()
        ..brokenTick = reader.readInt64());
    }

    final int generalCount = reader.readVarUInt();
    for (int i = 0; i < generalCount; i++) {
      world.generals.add(General()
        ..id = reader.readVarInt()
        ..nation = reader.readByte()
        ..nameKey = reader.readString() ?? ''
        ..skill = reader.readByte()
        ..loyalty = reader.readByte()
        ..battles = reader.readVarInt()
        ..refused = reader.readBool());
    }

    final int supplyCount = reader.readVarUInt();
    world.supplyDistance = List<int>.filled(supplyCount, 0);
    for (int i = 0; i < supplyCount; i++) {
      world.supplyDistance[i] = reader.readVarInt();
    }

    if (version >= 25) {
      world.resizeRelations();
      final int relationPairs = reader.readVarUInt();
      for (int i = 0; i < relationPairs; i++) {
        final int a = reader.readByte();
        final int b = reader.readByte();
        final int raw = reader.readByte();
        world.setRelation(a, b, raw > 127 ? raw - 256 : raw);
      }
    }

    if (version >= 26) {
      final int embassyCount = reader.readVarUInt();
      for (int i = 0; i < embassyCount; i++) {
        world.embassies.add(Embassy()
          ..owner = reader.readByte()
          ..host = reader.readByte()
          ..sinceTick = reader.readVarInt());
      }
    }

    if (version >= 27) {
      final int storyCount = reader.readVarUInt();
      for (int i = 0; i < storyCount; i++) {
        world.press.add(PressItem()
          ..nation = reader.readByte()
          ..kind = reader.readByte()
          ..heat = reader.readVarInt()
          ..sinceTick = reader.readVarInt());
      }
      final int muzzledCount = reader.readVarUInt();
      for (int i = 0; i < muzzledCount; i++) {
        final int nation = reader.readByte();
        final int muzzles = reader.readVarInt();
        final NationState? state = world.nation(nation);
        if (state != null) state.pressMuzzles = muzzles;
      }
    }

    if (version >= 28) {
      final int moneyCount = reader.readVarUInt();
      for (int i = 0; i < moneyCount; i++) {
        final int nation = reader.readByte();
        final int rate = reader.readByte();
        final int inflation = reader.readVarInt();
        int tariff = Customs.defaultTariff;
        int education = Society.defaultSpend;
        int health = Society.defaultSpend;
        final NationState? state = world.nation(nation);
        if (version >= 29) {
          final int historyCount = reader.readVarUInt();
          final List<int> history = [];
          for (int h = 0; h < historyCount; h++) {
            history.add(reader.readVarInt());
          }
          if (state != null) {
            state.inflationHistory
              ..clear()
              ..addAll(history);
          }
        }
        if (version >= 30) tariff = reader.readByte();
        if (version >= 31) {
          education = reader.readByte();
          health = reader.readByte();
        }
        if (state == null) continue;
        state.interestRate = rate;
        state.inflation = inflation;
        if (version >= 30) state.tariffRate = tariff;
        if (version >= 31) {
          state.educationSpend = education;
          state.healthSpend = health;
        }
      }
    }

    if (version >= 35) {
      final int focusCount = reader.readVarUInt();
      for (int i = 0; i < focusCount; i++) {
        final int focusId = reader.readVarInt();
        final int focusProgress = reader.readByte();
        final int focusesDone = reader.readVarInt();
        final NationState? focused = i < world.nations.length ? world.nations[i] : null;
        if (focused == null) continue;
        focused.focusId = focusId;
        focused.focusProgress = focusProgress;
        focused.focusesDone = focusesDone;
      }
    }

    if (version >= 33) {
      final int warCount = reader.readVarUInt();
      for (int i = 0; i < warCount; i++) {
        world.wars.add(War()
          ..id = reader.readVarInt()
          ..attacker = reader.readByte()
          ..defender = reader.readByte()
          ..startTick = reader.readInt64()
          ..goal = reader.readByte()
          ..goalProvince = reader.readVarInt()
          ..endTick = reader.readInt64());
      }
    }

    if (version >= 39) {
      for (final NationState nation in world.nations) {
        nation.frontActive = reader.readBool();
        final int tiles = reader.readVarUInt();
        if (tiles < 0 || tiles > 8) throw StateError('invalid front size');
        for (int j = 0; j < tiles; j++) {
          nation.frontTiles.add(reader.readVarInt());
        }
      }
    }
    if (version >= 41) {
      final int orderCount = reader.readVarUInt();
      for (int i = 0; i < orderCount; i++) {
        world.recruitOrders.add(RecruitOrder()
          ..provinceId = reader.readVarInt()
          ..nation = reader.readByte()
          ..target = reader.readVarInt()
          ..ready = reader.readVarInt()
          ..perTurn = reader.readVarInt()
          ..moveTo = reader.readVarInt()
          ..startedTick = reader.readVarInt());
      }
    }
    final EventLog events = EventLog.read(reader);
    for (final SimEvent e in events.all) {
      world.events.append(e);
    }
    final DecisionLog decisions = DecisionLog.read(reader);
    for (final DecisionRecord d in decisions.all) {
      world.decisions.add(d);
    }
    if (map != null) {
      world.alliances = Alliances.build(map);
      world.organizations = Organizations.build(map);
    }
    world.recalculateStateReligions();
    return world;
  }
}
