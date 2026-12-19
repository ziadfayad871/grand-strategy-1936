// The one place the screens talk to the simulation. Every number a screen shows
// comes back from the bridge; nothing here computes a game value of its own.
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show ByteData, rootBundle;

import '../bridge/game_bridge.dart';
import 'save_store.dart';
import '../map/province_map.dart';
import '../map/sea_zones.dart';
import '../map/map_painter.dart' show MapMode;
import '../sim/economy/buildings.dart';
import 'coach.dart';

enum Phase { loading, start, pick, playing, failed }

class GameController extends ChangeNotifier {
  GameController(this.bridge);

  final GameBridge bridge;

  /// Set by the app so the save button also writes the device slot.
  SaveStore? saves;
  Phase phase = Phase.loading;
  String? failure;

  String era = '2026';
  bool arabic = true;
  bool cheats = false;

  /// Two looks for the same map: every province its own shade, the way Age of
  /// Civilizations paints it, or one flat colour per country, the way Age of
  /// History does. Shaded is the default: flat countries read as blocks.
  bool provinceShading = true;

  /// What the map's colours mean right now.
  MapMode mapMode = MapMode.political;
  int difficulty = 1;

  Json? boot;
  Json? state;
  Json? provinceCard;

  /// The province tap flow from the reference: a foreign province puts the
  /// action bar at the bottom, MORE opens the orders panel, RECRUIT opens the
  /// training panel, MOVE TO waits for a destination tap.
  bool actionBarOpen = false;
  bool ordersOpen = false;
  bool recruitOpen = false;
  bool pickMoveTarget = false;
  int moveToTarget = -1;
  String moveToLine = '';
  Json? armyCard;
  Json? countryCard;
  Json? warScreen;
  Json? recruitQuote;

  /// The water the player last tapped, and the fleet he is moving with.
  Json? seaCard;
  int selectedFleet = -1;

  /// What the last manual turn did to the player, newest last.
  List<Json> monthReport = <Json>[];
  String message = '';

  Json? panel;
  String panelTitle = '';
  String panelKind = '';

  /// A group of panels fetched together for one screen, keyed by verb.
  final Map<String, Json> group = <String, Json>{};
  String groupName = '';

  /// Loads one screen's worth of panels in one go, so the screen renders a single
  /// consistent snapshot of the world rather than a mix of moments.
  void openGroup(String name, List<String> verbs) {
    groupName = name;
    group.clear();
    for (final String verb in verbs) {
      group[verb] = _call(verb, <String, dynamic>{});
    }
    panel = null;
    menuOpen = false;
    provinceCard = null;
    countryCard = null;
    armyCard = null;
    warScreen = null;
    notifyListeners();
  }

  void closeGroup() {
    group.clear();
    groupName = '';
    notifyListeners();
  }

  /// True while a panel the player opened to browse is over the map. The coach
  /// stays off those screens; it only shares the map with the province, army and
  /// country cards it is pointing at.
  bool get browsingSheetOpen =>
      menuOpen || groupName.isNotEmpty || panel != null || warScreen != null;
  bool menuOpen = false;

  /// The five-step coach. It advances when the player actually does the thing,
  /// which is why the steps are hooked into the actions below rather than driven
  /// by a Next button.
  final CoachState coach = CoachState();

  int selectedProvince = -1;

  /// The sea province under the last water tap, for the highlight.
  int selectedSea = -1;
  int selectedArmy = -1;
  bool running = false;
  int speed = 2;

  ProvinceMap get map => bridge.map;

  /// Loads a scenario map and its nation list: the start screen needs the nations
  /// before any campaign exists.
  Future<void> loadEra(String eraName) async {
    era = eraName;
    final ByteData data = await rootBundle.load(
      'assets/maps/world-$eraName.gsmap',
    );
    bridge.useMap(data.buffer.asUint8List());
    boot = _call('boot', <String, dynamic>{});
    state = null;
    phase = Phase.start;
    notifyListeners();
  }

  Json _call(String verb, Json args) {
    final String raw = bridge.call(verb, jsonEncode(args));
    final Object? decoded = jsonDecode(raw);
    return decoded is Json ? decoded : <String, dynamic>{'ok': false};
  }

  /// Moves between the pre-game screens; the root rebuilds on the change.
  void goTo(Phase next) {
    phase = next;
    notifyListeners();
  }

  void setLanguage(bool toArabic) {
    arabic = toArabic;
    notifyListeners();
  }

  void setDifficulty(int level) {
    difficulty = level;
    notifyListeners();
  }

  void setMapMode(MapMode mode) {
    mapMode = mode;
    notifyListeners();
  }

  void toggleProvinceShading() {
    provinceShading = !provinceShading;
    notifyListeners();
  }

  void setCheats(bool on) {
    cheats = on;
    notifyListeners();
  }

  /// Starts a campaign and moves to the map.
  void startCampaign(String tag) {
    final Json answer = _call('newgame', <String, dynamic>{
      'tag': tag,
      'cheats': cheats,
      'difficulty': difficulty,
    });
    if (answer['ok'] != true) {
      message = '${answer['message'] ?? 'could not start'}';
      notifyListeners();
      return;
    }
    _absorbState(answer);
    phase = Phase.playing;
    if (!coach.finished) coach.start();
    notifyListeners();
  }

  void _absorbState(Json answer) {
    final Object? next = answer['state'];
    if (next is Json) {
      state = next;
      running = next['running'] == true;
      speed = (next['speed'] as int?) ?? speed;
    }
    if (answer['message'] is String) message = answer['message'] as String;
  }

  /// One order: the same verb the WebView bridge takes.
  void order(String verb, [Json args = const <String, dynamic>{}]) {
    _applyOrder(verb, args);
    notifyListeners();
  }

  Json _applyOrder(String verb, Json args) {
    final Json answer = _call(verb, args);
    _absorbState(answer);
    if (answer['accepted'] == false || answer['ok'] == false) {
      final Object? text = answer['message'];
      if (text is String && text.isNotEmpty) message = text;
    }
    _refreshOpenCards();
    return answer;
  }

  bool get canRecruitHere =>
      provinceCard?['controllerTag'] != null &&
      provinceCard?['controllerTag'] == player?['tag'];
  bool get canBuildHere =>
      canRecruitHere && provinceCard?['building'] == 'Nothing';

  Json? get selectedOwnArmy {
    if (selectedArmy < 0) return null;
    for (final Json army in armies) {
      if (army['id'] == selectedArmy && army['mine'] == true) return army;
    }
    return null;
  }

  bool get canMoveHere {
    final Json? army = selectedOwnArmy;
    return provinceCard != null &&
        army != null &&
        selectedProvince >= 0 &&
        selectedProvince != army['province'] &&
        selectedProvince != army['moveTarget'];
  }

  void recruitHere() {
    if (!canRecruitHere || resolvingTurn) return;
    final Json answer = _applyOrder('recruit', {
      'province': selectedProvince,
      'strength': 10,
    });
    if (answer['accepted'] == true) {
      selectedArmy = (answer['affectedArmyId'] as int?) ?? -1;
      armyCard = null;
      message = arabic ? 'اتجنّد الجيش' : 'Army recruited';
    }
    notifyListeners();
  }

  void buildHere() {
    if (!canBuildHere || resolvingTurn) return;
    final Json answer = _applyOrder('build', {
      'province': selectedProvince,
      'kind': BuildingKind.civilianFactory,
    });
    if (answer['accepted'] == true) {
      message = arabic ? 'بدأ بناء المصنع' : 'Factory construction started';
    }
    notifyListeners();
  }

  void moveHere() {
    if (!canMoveHere || resolvingTurn) return;
    final Json answer = _applyOrder('move', {
      'army': selectedArmy,
      'province': selectedProvince,
    });
    if (answer['accepted'] == true) {
      message = arabic ? 'اتحدد مسار الجيش' : 'March ordered';
      coach.advanceTo(3);
    }
    notifyListeners();
  }

  /// A tap on water: the nearest named sea opens, and any province or country
  /// card makes way for it.
  void tapSea(double lon, double lat) {
    // the water polygon answers first; the nearest centre is only the
    // fallback when the asset has not loaded
    final int? shape = SeaZoneShapes.loaded?.zoneAt(lon, lat);
    final int zone = shape == null
        ? SeaZones.nearest(lon, lat)
        : SeaZoneShapes.loaded!.waterOf(shape);
    selectedSea = shape ?? -1;
    seaCard = _call('seazone', <String, dynamic>{'zone': zone});
    provinceCard = null;
    countryCard = null;
    armyCard = null;
    warScreen = null;
    selectedProvince = -1;
    notifyListeners();
  }

  void selectFleet(int id) {
    selectedFleet = id;
    notifyListeners();
  }

  /// Sail the chosen fleet into the water on screen.
  void sailHere() {
    final Json? card = seaCard;
    if (card == null || selectedFleet < 0 || resolvingTurn) return;
    final Json answer = _applyOrder('sail', <String, dynamic>{
      'fleet': selectedFleet,
      'zone': card['zone'],
    });
    if (answer['accepted'] == true) {
      message = arabic ? 'السفن أبحرت' : 'Fleet sailed';
    }
    notifyListeners();
  }

  /// Put the chosen fleet in at a port on this water.
  void unloadHere(int province) {
    if (selectedFleet < 0 || resolvingTurn) return;
    final Json answer =
        _applyOrder('unload', <String, dynamic>{'fleet': selectedFleet, 'province': province});
    if (answer['accepted'] == true) {
      message = arabic ? 'السفن دخلت الميناء' : 'Fleet in port';
    }
    notifyListeners();
  }

  void tapProvince(int id) {
    if (pickMoveTarget) {
      _confirmMoveTo(id);
      return;
    }
    _openProvince(id, advanceCoach: true);
  }

  /// Opens one province: its card, the army here, and for the player's own
  /// ground the country card around it (the province quick actions live there).
  void _openProvince(int id, {required bool advanceCoach}) {
    if (advanceCoach) {
      // One tap advances one step: first tap = pick/see your country, second
      // tap = open a province, then recruiting and marching, war, save.
      coach.advanceTo(coach.step <= 0 ? 1 : 2);
    }
    selectedProvince = id;
    if (selectedOwnArmy == null) selectedArmy = -1;
    armyCard = null;
    final Json card = _call('selectprovince', <String, dynamic>{'id': id});
    provinceCard = card;
    ordersOpen = false;
    recruitOpen = false;
    moveToTarget = -1;
    moveToLine = '';
    final String tag = player?['tag'] as String? ?? '';
    final bool mine = tag.isNotEmpty && card['controllerTag'] == tag;
    // His reference: your own province opens your country on the left, someone
    // else's puts the action bar along the bottom.
    countryTag = mine ? tag : '';
    countryCard = mine ? _call('countrypanel', <String, dynamic>{'tag': tag}) : null;
    actionBarOpen = !mine;
    notifyListeners();
  }

  bool get provinceIsMine =>
      provinceCard != null &&
      player?['tag'] != null &&
      provinceCard!['controllerTag'] == player!['tag'];

  void openOrders() {
    if (provinceCard == null) return;
    ordersOpen = true;
    recruitOpen = false;
    notifyListeners();
  }

  void openRecruit() {
    if (provinceCard == null) return;
    recruitOpen = true;
    ordersOpen = false;
    notifyListeners();
  }

  void closeOrders() {
    ordersOpen = false;
    recruitOpen = false;
    notifyListeners();
  }

  /// MOVE TO: the next tap on the map is the destination.
  void startMoveTo() {
    pickMoveTarget = true;
    moveToTarget = -1;
    moveToLine = '';
    notifyListeners();
  }

  void _confirmMoveTo(int id) {
    pickMoveTarget = false;
    final Json? army = selectedOwnArmy;
    if (army == null) {
      moveToLine = arabic ? 'اختار جيش الأول' : 'Pick an army first';
      notifyListeners();
      return;
    }
    final Json preview = _call('movepreview', <String, dynamic>{
      'army': army['id'],
      'province': id,
    });
    final Json answer = _applyOrder('move', <String, dynamic>{
      'army': army['id'],
      'province': id,
    });
    moveToTarget = id;
    final int strength = (army['strength'] as num?)?.toInt() ?? 0;
    final Object? turns = preview['turns'] ?? preview['months'];
    moveToLine = arabic
        ? 'نقل $strength وحدة ($strength)'
        : 'Move $strength units ($strength)';
    if (turns is num) {
      moveToLine = arabic
          ? '$moveToLine · $turns تيرن'
          : '$moveToLine · $turns turns';
    }
    if (answer['accepted'] == false) {
      moveToLine = arabic ? 'مش قادر يوصل' : 'Cannot reach it';
    } else {
      // the army is marching: the recruit-and-march step is done
      coach.advanceTo(3);
    }
    notifyListeners();
  }

  /// A decree from the MORE panel: festival, assimilate, the two investments,
  /// plunder, genocide or abandoning the province.
  void decree(String verb) {
    if (provinceCard == null || resolvingTurn) return;
    final Json answer = _applyOrder(verb, <String, dynamic>{'province': selectedProvince});
    if (answer['accepted'] == true) {
      message = arabic ? 'اتنفذ الأمر' : 'Order given';
    }
    notifyListeners();
  }

  /// Recruit: pay now, train over the next months, optionally march on when ready.
  void orderRecruit(int strength, {bool marchOn = false}) {
    if (provinceCard == null || resolvingTurn) return;
    final Json answer = _applyOrder('recruitq', <String, dynamic>{
      'province': selectedProvince,
      'strength': strength,
      'moveTo': marchOn && moveToTarget >= 0 ? moveToTarget : -1,
    });
    if (answer['accepted'] == true) {
      message = arabic ? 'بدأ التجنيد' : 'Recruitment started';
    }
    notifyListeners();
  }

  void cancelRecruitHere() {
    if (provinceCard == null || resolvingTurn) return;
    final Json answer =
        _applyOrder('cancelrecruit', <String, dynamic>{'province': selectedProvince});
    if (answer['accepted'] == true) {
      message = arabic ? 'اتلغى التجنيد' : 'Recruitment cancelled';
    }
    notifyListeners();
  }

  void genocideHere() => decree('genocide');

  /// A tap on the map at world zoom names a nation, not a province. Your own
  /// ground also selects the province under the finger, so the country card
  /// opens with the province's orders, recruit and build one tap away.
  void openCountryById(int nationId, [int province = -1]) {
    if (nationId <= 0 || nationId >= map.nations.length) return;
    final String tag = map.nations[nationId].tag;
    final String mine = player?['tag'] as String? ?? '';
    if (tag.isNotEmpty && tag == mine && province >= 0 && province < map.provinces.length) {
      coach.advanceTo(coach.step <= 0 ? 1 : 2);
      _openProvince(province, advanceCoach: false);
      return;
    }
    openCountry(tag);
  }

  void openCountry(String tag) {
    countryTag = tag;
    countryCard = _call('countrypanel', <String, dynamic>{'tag': tag});
    provinceCard = null;
    actionBarOpen = false;
    ordersOpen = false;
    recruitOpen = false;
    final String mine = player?['tag'] as String? ?? '';
    if (mine.isNotEmpty && tag == mine) coach.advanceTo(1);
    notifyListeners();
  }

  void selectArmy(int id) {
    coach.advanceTo(2);
    selectedArmy = id;
    armyCard = _call('selectarmy', <String, dynamic>{'id': id});
    notifyListeners();
  }

  void openWarScreen() {
    coach.advanceTo(4);
    warScreen = _call('warscreen', <String, dynamic>{});
    provinceCard = null;
    countryCard = null;
    notifyListeners();
  }

  void quoteRecruit(int strength) {
    recruitQuote = _call('recruitquote', <String, dynamic>{
      'strength': strength,
    });
    notifyListeners();
  }

  /// Opens one panel from the menu: the same verb the WebView menu calls.
  void openPanel(String verb, String title) {
    panel = _call(verb, <String, dynamic>{});
    panelTitle = title;
    panelKind = verb;
    menuOpen = false;
    provinceCard = null;
    countryCard = null;
    armyCard = null;
    warScreen = null;
    notifyListeners();
  }

  void toggleMenu() {
    menuOpen = !menuOpen;
    if (menuOpen) {
      provinceCard = null;
      countryCard = null;
      armyCard = null;
      warScreen = null;
      panel = null;
    }
    notifyListeners();
  }

  void dismissMonthReport() {
    monthReport = <Json>[];
    notifyListeners();
  }

  void closeCards() {
    panel = null;
    menuOpen = false;
    actionBarOpen = false;
    ordersOpen = false;
    recruitOpen = false;
    pickMoveTarget = false;
    provinceCard = null;
    countryCard = null;
    armyCard = null;
    warScreen = null;
    selectedProvince = -1;
    selectedArmy = -1;
    notifyListeners();
  }

  /// The tag of the country card on screen, so an order taken from it refreshes
  /// the same country instead of leaving stale costs and reasons on screen.
  String countryTag = '';

  void _refreshOpenCards() {
    if (seaCard != null) {
      seaCard = _call('seazone', <String, dynamic>{'zone': seaCard!['zone']});
    }
    if (countryCard != null && countryTag.isNotEmpty) {
      countryCard = _call('countrypanel', <String, dynamic>{'tag': countryTag});
    }
    if (provinceCard != null && selectedProvince >= 0) {
      provinceCard = _call('selectprovince', <String, dynamic>{
        'id': selectedProvince,
      });
    }
    if (armyCard != null && selectedArmy >= 0) {
      armyCard = _call('selectarmy', <String, dynamic>{'id': selectedArmy});
    }
  }

  Future<void>? _monthInProgress;
  bool get resolvingTurn => _monthInProgress != null;

  Future<void> nextMonth() async {
    if (resolvingTurn || phase != Phase.playing) return;
    Future<void> resolve() async {
      final Json answer = await bridge.advanceMonth();
      if (answer['ok'] != true) throw StateError('month could not advance');
      _absorbState(answer);
      monthReport = ((state?['monthReport'] as List<dynamic>?) ?? <dynamic>[])
          .cast<Json>();
      _refreshOpenCards();
    }

    final Future<void> turn = Future<void>.microtask(resolve);
    _monthInProgress = turn;
    notifyListeners();
    try {
      await turn;
    } catch (_) {
      message = arabic
          ? 'الشهر ما اتقدّمش. جرّب تاني.'
          : 'Could not advance the month. Try again.';
    } finally {
      _monthInProgress = null;
      notifyListeners();
    }
  }

  void tick(int ticks) {
    final Json answer = _call('tick', <String, dynamic>{'ticks': ticks});
    _absorbState(answer);
    _refreshOpenCards();
    notifyListeners();
  }

  void togglePause() {
    final Json answer = _call(
      running ? 'pause' : 'resume',
      <String, dynamic>{},
    );
    _absorbState(answer);
    notifyListeners();
  }

  void setSpeed(int value) {
    final Json answer = _call('speed', <String, dynamic>{'speed': value});
    _absorbState(answer);
    notifyListeners();
  }

  void save() {
    coach.advanceTo(5);
    final Json answer = _call('save', <String, dynamic>{});
    if (answer['ok'] == true) {
      message = arabic ? 'اتحفظت اللعبة' : 'Game saved';
      final SaveStore? store = saves;
      if (store != null) saveToDevice(store);
    }
    notifyListeners();
  }

  /// The same save, written to the device so closing the app does not lose the
  /// campaign. Returns false when the engine had no world to hand over.
  Future<bool> saveToDevice(SaveStore store) async {
    try {
      await _monthInProgress;
    } catch (_) {
      // Keep the last completed world if the turn could not finish.
    }
    final Json answer = _call('save', <String, dynamic>{});
    final Object? encoded = answer['base64'];
    if (answer['ok'] != true || encoded is! String) return false;
    try {
      await store.write(base64Decode(encoded));
      return true;
    } catch (error) {
      message = 'تعذر الحفظ: $error';
      notifyListeners();
      return false;
    }
  }

  /// Restores the campaign on launch. Returns false when there is no readable
  /// slot, or when the payload will not load, and the caller starts fresh.
  Future<bool> restoreFromDevice(SaveStore store) async {
    // a device that cannot answer (or a host with no files directory) must not
    // hold the app on the loading screen
    final Uint8List? bytes = await store.read().timeout(
      const Duration(milliseconds: 800),
      onTimeout: () => null,
    );
    if (bytes == null || bytes.isEmpty) return false;
    // A save written on an older, smaller map must not break the boot: a failed
    // or mismatched load is treated as "no saved campaign".
    Json answer;
    try {
      answer = _call('load', <String, dynamic>{
        'data': base64Encode(bytes),
      });
    } catch (_) {
      return false;
    }
    if (answer['ok'] != true) return false;
    _absorbState(answer);
    phase = Phase.playing;
    _refreshOpenCards();
    notifyListeners();
    return true;
  }

  void load(String base64Save) {
    final Json answer = _call('load', <String, dynamic>{'data': base64Save});
    _absorbState(answer);
    _refreshOpenCards();
    notifyListeners();
  }

  Json? get player => state?['player'] as Json?;
  List<Json> get armies =>
      ((state?['armies'] as List<dynamic>?) ?? <dynamic>[]).cast<Json>();
}
