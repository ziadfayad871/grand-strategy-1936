// The screens, in the order a player meets them. Content and order follow the
// WebView build; the look is the same parchment-on-dark the map already uses.
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../bridge/game_bridge.dart' show Json;
import '../map/hit_test.dart';
import '../map/map_canvas.dart';
import '../map/map_painter.dart' show MapMode, SeaFleetToken;
import '../map/map_view.dart';
import '../map/palette.dart';
import '../map/sea_zones.dart';
import 'cards.dart';
import 'coach.dart';
import 'diplomacy_screen.dart';
import 'group_screen.dart';
import 'menu.dart';
import 'frame_stats.dart';
import 'game_controller.dart';
import 'strings.dart';

const Color kBg = Color(0xFF0E1A2B);
const Color kPanel = Color(0xFF1A3C6E);
const Color kPanelHigh = Color(0xFF24507F);
const Color kInk = Color(0xFFEAF1FA);
const Color kInkDim = Color(0xFFA8C0DE);
const Color kAccent = Color(0xFFD8B24A);
const Color kDanger = Color(0xFFE0574A);

TextStyle ink(
  double size, {
  FontWeight weight = FontWeight.w500,
  Color color = kInk,
}) => TextStyle(fontSize: size, fontWeight: weight, color: color, height: 1.25);

class ImperiumTheme {
  static ThemeData build() => ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    fontFamily: 'Cairo',
    scaffoldBackgroundColor: kBg,
    colorScheme: const ColorScheme.dark(
      primary: kAccent,
      secondary: kAccent,
      surface: kPanel,
      onSurface: kInk,
    ),
    textTheme: const TextTheme(
      bodyMedium: TextStyle(fontSize: 14, color: kInk),
    ),
    sliderTheme: const SliderThemeData(
      activeTrackColor: kAccent,
      thumbColor: kAccent,
    ),
  );
}

/// The start screen: which world, how hard, and whether the console is open.
class StartScreen extends StatelessWidget {
  const StartScreen({super.key, required this.controller});
  final GameController controller;

  @override
  Widget build(BuildContext context) {
    final L t = L(controller.arabic);
    return Directionality(
      textDirection: t.direction,
      child: Scaffold(
        backgroundColor: kBg,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Text(
                      'IMPERIUM',
                      style: ink(30, weight: FontWeight.w700, color: kAccent),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      t.pick('لعبة استراتيجية كبرى', 'a grand strategy game'),
                      style: ink(14, color: kInkDim),
                    ),
                    const Spacer(),
                    GestureDetector(
                      onTap: FrameStats.instance.toggle,
                      child: Padding(
                        padding: const EdgeInsetsDirectional.only(end: 12),
                        child: Text('v1.0.0', style: ink(11, color: kInkDim)),
                      ),
                    ),
                    TextButton(
                      onPressed: () =>
                          controller.setLanguage(!controller.arabic),
                      child: Text(t.language, style: ink(14, color: kAccent)),
                    ),
                  ],
                ),
                const SizedBox(height: 28),
                Text(
                  t.pick('العالم', 'The world'),
                  style: ink(12, color: kInkDim),
                ),
                const SizedBox(height: 8),
                Row(
                  children: <Widget>[
                    _EraChip(
                      label: t.era2026,
                      selected: controller.era == '2026',
                      onTap: () => controller.loadEra('2026'),
                    ),
                    const SizedBox(width: 10),
                    _EraChip(
                      label: t.era1936,
                      selected: controller.era == '1936',
                      onTap: () => controller.loadEra('1936'),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                Text(t.difficulty, style: ink(12, color: kInkDim)),
                const SizedBox(height: 8),
                Row(
                  children: <Widget>[
                    _EraChip(
                      label: t.easy,
                      selected: controller.difficulty == 0,
                      onTap: () => controller.setDifficulty(0),
                    ),
                    const SizedBox(width: 10),
                    _EraChip(
                      label: t.normal,
                      selected: controller.difficulty == 1,
                      onTap: () => controller.setDifficulty(1),
                    ),
                    const SizedBox(width: 10),
                    _EraChip(
                      label: t.hard,
                      selected: controller.difficulty == 2,
                      onTap: () => controller.setDifficulty(2),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                Row(
                  children: <Widget>[
                    Text(t.cheats, style: ink(14)),
                    const SizedBox(width: 10),
                    Switch(
                      value: controller.cheats,
                      onChanged: controller.setCheats,
                      activeThumbColor: kAccent,
                    ),
                  ],
                ),
                const Spacer(),
                SizedBox(
                  width: 260,
                  height: 52,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: kAccent,
                      foregroundColor: kBg,
                    ),
                    onPressed: () => controller.goTo(Phase.pick),
                    child: Text(
                      t.chooseCountry,
                      style: ink(16, weight: FontWeight.w700, color: kBg),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _EraChip extends StatelessWidget {
  const _EraChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        decoration: BoxDecoration(
          color: selected ? kAccent : kPanelHigh,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: selected ? kAccent : const Color(0xFFB08A3E),
          ),
        ),
        child: Text(
          label,
          style: ink(14, weight: FontWeight.w600, color: selected ? kBg : kInk),
        ),
      ),
    );
  }
}

/// The country picker: every nation that holds ground, heaviest first.
class CountryPickScreen extends StatefulWidget {
  const CountryPickScreen({super.key, required this.controller});
  final GameController controller;

  @override
  State<CountryPickScreen> createState() => _CountryPickScreenState();
}

class _CountryPickScreenState extends State<CountryPickScreen> {
  String query = '';

  @override
  Widget build(BuildContext context) {
    final L t = L(widget.controller.arabic);
    final List<Json> nations =
        ((widget.controller.boot?['nations'] as List<dynamic>?) ?? <dynamic>[])
            .cast<Json>()
            .where((Json n) {
              if (query.isEmpty) return true;
              final String q = query.toLowerCase();
              return '${n['name']}'.toLowerCase().contains(q) ||
                  '${n['nameArabic']}'.contains(query) ||
                  '${n['tag']}'.toLowerCase().contains(q);
            })
            .toList();
    return Directionality(
      textDirection: t.direction,
      child: Scaffold(
        backgroundColor: kBg,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Text(
                      t.chooseCountry,
                      style: ink(20, weight: FontWeight.w700),
                    ),
                    const SizedBox(width: 16),
                    SizedBox(
                      width: 260,
                      height: 40,
                      child: TextField(
                        style: ink(14),
                        decoration: InputDecoration(
                          hintText: t.search,
                          hintStyle: ink(13, color: kInkDim),
                          filled: true,
                          fillColor: kPanel,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        onChanged: (String value) =>
                            setState(() => query = value),
                      ),
                    ),
                    const Spacer(),
                    TextButton(
                      onPressed: () => widget.controller.goTo(Phase.start),
                      child: Text(t.cancel, style: ink(14, color: kInkDim)),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: GridView.builder(
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 3,
                          mainAxisExtent: 64,
                          crossAxisSpacing: 10,
                          mainAxisSpacing: 10,
                        ),
                    itemCount: nations.length,
                    itemBuilder: (BuildContext context, int index) {
                      final Json nation = nations[index];
                      final Color colour = _parseColor('${nation['color']}');
                      return InkWell(
                        onTap: () =>
                            widget.controller.startCampaign('${nation['tag']}'),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          decoration: BoxDecoration(
                            color: kPanel,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: const Color(0xFF332C22)),
                          ),
                          child: Row(
                            children: <Widget>[
                              Container(
                                width: 18,
                                height: 18,
                                decoration: BoxDecoration(
                                  color: colour,
                                  borderRadius: BorderRadius.circular(3),
                                  border: Border.all(
                                    color: const Color(0x55FFFFFF),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  widget.controller.arabic
                                      ? '${nation['nameArabic']}'
                                      : '${nation['name']}',
                                  overflow: TextOverflow.ellipsis,
                                  style: ink(14, weight: FontWeight.w600),
                                ),
                              ),
                              Text(
                                '${nation['provinces']}',
                                style: ink(12, color: kInkDim),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

Color _parseColor(String hex) {
  final String clean = hex.replaceAll('#', '');
  final int value = int.tryParse(clean, radix: 16) ?? 0x888888;
  return Color(0xFF000000 | value);
}

/// The map screen: the clock and the numbers on top, the map in the middle, the
/// orders under it, and one card at a time over the map.
class MapScreen extends StatefulWidget {
  const MapScreen({super.key, required this.controller});
  final GameController controller;

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  /// The canvas, so the zoom buttons on the map can act on it.
  final GlobalKey<MapCanvasState> _mapKey = GlobalKey<MapCanvasState>();
  MapPalette? palette;
  Uint8List? owners;
  Uint8List? controllers;

  GameController get c => widget.controller;

  @override
  void initState() {
    super.initState();
    _syncFromState();
  }

  void _syncFromState() {
    palette ??= MapPalette(c.map);
    final Json? state = c.state;
    if (state == null) return;
    owners = base64Decode('${state['owners']}');
    controllers = base64Decode('${state['controllers']}');
  }

  Uint8List? _tiers(String key) {
    final Object? encoded = c.state?[key];
    if (encoded is! String || encoded.isEmpty) return null;
    return base64Decode(encoded);
  }

  List<SeaFleetToken> _seaTokens() {
    final List<SeaFleetToken> tokens = <SeaFleetToken>[];
    for (final Json fleet
        in ((c.state?['seaFleets'] as List<dynamic>?) ?? <dynamic>[]).cast<Json>()) {
      tokens.add(SeaFleetToken(
        (fleet['id'] as num).toInt(),
        (fleet['zone'] as num).toInt(),
        (fleet['nation'] as num?)?.toInt() ?? 0,
        ships: (fleet['ships'] as num?)?.toInt() ?? 0,
      ));
    }
    return tokens;
  }

  List<ArmyToken> _tokens() {
    final List<ArmyToken> tokens = <ArmyToken>[];
    for (final Json army in c.armies) {
      final double lon = (army['lon'] as num?)?.toDouble() ?? 0;
      final double lat = (army['lat'] as num?)?.toDouble() ?? 0;
      if (lon == 0 && lat == 0) continue;
      tokens.add(
        ArmyToken(
          (army['id'] as num).toInt(),
          (army['province'] as num).toInt(),
          worldPoint(c.map, lon, lat),
          nation: (army['nation'] as num?)?.toInt() ?? 0,
        ),
      );
    }
    return tokens;
  }

  @override
  Widget build(BuildContext context) {
    _syncFromState();
    final L t = L(c.arabic);
    final Json? player = c.player;
    return Directionality(
      textDirection: t.direction,
      child: Scaffold(
        backgroundColor: kBg,
        body: _blockDuringTurn(
          SafeArea(
            child: Column(
              children: <Widget>[
                _TopBar(controller: c, text: t),
                Expanded(
                  child: Stack(
                    children: <Widget>[
                      Positioned.fill(
                        child: MapCanvas(
                          key: _mapKey,
                          map: c.map,
                          palette: palette ?? MapPalette(c.map),
                          provinceShading: c.provinceShading,
                          mapMode: c.mapMode,
                          supplyTiers: _tiers('supply'),
                          populationTiers: _tiers('populationTier'),
                          playerNation: (player?['tag'] != null)
                              ? c.bridge.simulation?.world.playerNation
                              : null,
                          owners: owners,
                          controllers: controllers,
                          armyTokens: _tokens(),
                        seaFleets: _seaTokens(),
                        highlightedFleet: c.selectedFleet,
                        selectedSea: c.selectedSea,
                        onSeaTap: c.tapSea,
                          highlightedArmy:
                              c.selectedOwnArmy?['id'] as int? ?? -1,
                          marchTarget:
                              c.selectedOwnArmy?['moveTarget'] as int? ?? -1,
                          constructionProvince:
                              c.provinceCard?['underConstruction'] == true
                              ? c.selectedProvince
                              : -1,
                          onProvinceTap: c.tapProvince,
                          onCountryTap: c.openCountryById,
                        ),
                      ),
                      if (c.provinceCard != null && c.countryCard == null && !c.ordersOpen && !c.recruitOpen)
                        PositionedDirectional(
                          start: 12,
                          top: 12,
                          bottom: 12,
                          child: Align(
                            alignment: AlignmentDirectional.topStart,
                            child: SizedBox(
                              width: 258,
                              child: ProvinceCard(controller: c, text: t),
                            ),
                          ),
                        ),
                      if (c.ordersOpen && c.provinceCard != null)
                        PositionedDirectional(
                          start: 12,
                          top: 12,
                          bottom: c.actionBarOpen ? 88 : 12,
                          child: Align(
                            alignment: AlignmentDirectional.topStart,
                            child: SizedBox(
                              width: 300,
                              child: ProvinceOrdersSheet(controller: c, text: t),
                            ),
                          ),
                        ),
                      if (c.recruitOpen && c.provinceCard != null)
                        PositionedDirectional(
                          start: 12,
                          top: 12,
                          bottom: c.actionBarOpen ? 88 : 12,
                          child: Align(
                            alignment: AlignmentDirectional.topStart,
                            child: SizedBox(
                              width: 300,
                              child: RecruitSheet(
                                controller: c,
                                text: t,
                                marchOn: c.moveToTarget >= 0,
                                onMarchOn: (bool on) {
                                  if (on) {
                                    c.startMoveTo();
                                  } else {
                                    c.moveToTarget = -1;
                                    c.pickMoveTarget = false;
                                  }
                                  c.notifyListeners();
                                },
                              ),
                            ),
                          ),
                        ),
                      if (c.actionBarOpen && c.provinceCard != null)
                        PositionedDirectional(
                          start: 12,
                          end: 12,
                          bottom: 12,
                          child: ProvinceActionBar(controller: c, text: t),
                        ),
                      if (c.armyCard != null)
                        PositionedDirectional(
                          end: 12,
                          top: 12,
                          bottom: 12,
                          child: Align(
                            alignment: AlignmentDirectional.topEnd,
                            child: SizedBox(
                              width: 258,
                              child: ArmyCard(controller: c, text: t),
                            ),
                          ),
                        ),
                      PositionedDirectional(
                        end: 6,
                        top: 60,
                        child: Column(
                          children: <Widget>[
                            // zoom in and out, a step at a time, for a thumb
                            _MapMiniButton(
                              label: '+',
                              onTap: () => _mapKey.currentState?.zoomBy(MapViewport.step),
                            ),
                            const SizedBox(height: 6),
                            _MapMiniButton(
                              label: '−',
                              onTap: () =>
                                  _mapKey.currentState?.zoomBy(1 / MapViewport.step),
                            ),
                            const SizedBox(height: 6),
                            for (final MapMode mode in MapMode.values)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 6),
                                child: GestureDetector(
                                  onTap: () => c.setMapMode(mode),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
                                    decoration: BoxDecoration(
                                      color: c.mapMode == mode ? kAccent : kPanelHigh,
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(color: const Color(0xFF8E7233)),
                                    ),
                                    child: Text(
                                      switch (mode) {
                                        MapMode.political => t.pick('سياسي', 'Political'),
                                        MapMode.supply => t.pick('تموين', 'Supply'),
                                        MapMode.population => t.pick('سكان', 'People'),
                                      },
                                      style: ink(11,
                                          weight: FontWeight.w700,
                                          color: c.mapMode == mode ? kBg : kInk),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      if (c.seaCard != null)
                        PositionedDirectional(
                          start: 12,
                          top: 12,
                          bottom: 12,
                          child: Align(
                            alignment: AlignmentDirectional.topStart,
                            child: SizedBox(
                              width: 258,
                              child: SeaCard(controller: c, text: t),
                            ),
                          ),
                        ),
                      if (c.countryCard != null && !c.ordersOpen && !c.recruitOpen)
                        PositionedDirectional(
                          start: 12,
                          top: 12,
                          bottom: 12,
                          child: Align(
                            alignment: AlignmentDirectional.topStart,
                            child: SizedBox(
                              width: 268,
                              child: CountryCard(controller: c, text: t),
                            ),
                          ),
                        ),
                      if (c.warScreen != null)
                        PositionedDirectional(
                          start: 12,
                          end: 12,
                          top: 12,
                          bottom: 12,
                          child: WarSheet(controller: c, text: t),
                        ),
                      if (c.menuOpen)
                        PositionedDirectional(
                          start: 12,
                          top: 12,
                          bottom: 12,
                          child: Align(
                            alignment: AlignmentDirectional.topStart,
                            child: MenuSheet(
                              controller: c,
                              text: t,
                              onPick: (String verb) {
                                final List<String>? group = kGroups[verb];
                                if (group != null) {
                                  c.openGroup(verb, group);
                                } else {
                                  c.openPanel(verb, _panelTitle(verb, t));
                                }
                              },
                            ),
                          ),
                        ),
                      if (c.groupName.isNotEmpty)
                        PositionedDirectional(
                          start: 12,
                          top: 12,
                          bottom: 12,
                          child: Align(
                            alignment: AlignmentDirectional.topStart,
                            child: GroupScreen(controller: c, text: t),
                          ),
                        ),
                      if (c.panel != null && c.panelKind == 'diplomacy')
                        PositionedDirectional(
                          start: 12,
                          top: 12,
                          bottom: 12,
                          child: Align(
                            alignment: AlignmentDirectional.topStart,
                            child: DiplomacyScreen(controller: c, text: t),
                          ),
                        ),
                      if (c.panel != null && c.panelKind != 'diplomacy')
                        PositionedDirectional(
                          start: 12,
                          top: 12,
                          bottom: 12,
                          child: Align(
                            alignment: AlignmentDirectional.topStart,
                            child: PanelSheet(
                              controller: c,
                              text: t,
                              title: c.panelTitle,
                              payload: c.panel,
                            ),
                          ),
                        ),
                      if (FrameStats.instance.enabled)
                      PositionedDirectional(
                        start: 8,
                        bottom: 8,
                        child: IgnorePointer(
                          child: ListenableBuilder(
                            listenable: FrameStats.instance,
                            builder: (BuildContext context, Widget? child) => Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: const Color(0xCC120F0B),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(FrameStats.instance.line(c.arabic),
                                  style: ink(11, color: kAccent)),
                            ),
                          ),
                        ),
                      ),
                    if (c.monthReport.isNotEmpty && !c.browsingSheetOpen)
                        PositionedDirectional(
                          start: 12,
                          top: 12,
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 300),
                            child: Container(
                              padding: const EdgeInsets.fromLTRB(10, 8, 6, 8),
                              decoration: BoxDecoration(
                                color: kPanel,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: const Color(0xFFB08A3E),
                                ),
                              ),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  for (final Json line in c.monthReport.take(3))
                                    Padding(
                                      padding: const EdgeInsetsDirectional.only(
                                        bottom: 3,
                                      ),
                                      child: Text(
                                        '${line['text']}',
                                        style: ink(12),
                                        maxLines: 2,
                                      ),
                                    ),
                                  GestureDetector(
                                    onTap: c.dismissMonthReport,
                                    child: Padding(
                                      padding: const EdgeInsets.only(top: 2),
                                      child: Text(
                                        t.close,
                                        style: ink(11, color: kInkDim),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      if (c.coach.running && !c.browsingSheetOpen ||
                          c.message.isNotEmpty)
                        PositionedDirectional(
                          end: 12,
                          bottom: 12,
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 360),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: <Widget>[
                                if (c.message.isNotEmpty)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 8,
                                    ),
                                    decoration: BoxDecoration(
                                      color: kPanelHigh,
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(
                                        color: const Color(0xFFB08A3E),
                                      ),
                                    ),
                                    child: Text(
                                      c.message,
                                      style: ink(13, color: kInk),
                                    ),
                                  ),
                                if (c.message.isNotEmpty &&
                                    c.coach.running &&
                                    !c.browsingSheetOpen)
                                  const SizedBox(height: 8),
                                if (c.coach.running && !c.browsingSheetOpen)
                                  CoachCard(
                                    controller: c,
                                    text: t,
                                    coach: c.coach,
                                  ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                _BottomBar(controller: c, text: t),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _blockDuringTurn(Widget child) =>
      AbsorbPointer(absorbing: c.resolvingTurn, child: child);
}

Offset worldPoint(dynamic map, double lon, double lat) {
  final double spanLon = (map.maxLon - map.minLon) as double;
  final double spanLat = (map.maxLat - map.minLat) as double;
  final double x = (lon - map.minLon) / spanLon * MapViewport.mapWidth;
  final double y = (map.maxLat - lat) / spanLat * MapViewport.mapHeight;
  return Offset(x, y);
}

String _panelTitle(String verb, L text) {
  for (final Section section in kSections) {
    for (final List<String> row in section.verbs) {
      if (row[0] == verb) return text.arabic ? row[1] : row[2];
    }
  }
  return verb;
}

/// A small square button on the map's edge: a zoom step or a map mode.
class _MapMiniButton extends StatelessWidget {
  const _MapMiniButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 30,
        height: 28,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: kPanelHigh,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: const Color(0xFF8E7233)),
        ),
        child: Text(label,
            style: ink(15, weight: FontWeight.w700, color: kInk)),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.controller, required this.text});
  final GameController controller;
  final L text;

  @override
  Widget build(BuildContext context) {
    final Json? player = controller.player;
    final Json? state = controller.state;
    return Container(
      height: 42,
      color: kPanel,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          // A phone in landscape has no room for the whole bar: the figures
          // scroll sideways instead of pushing the controls off the screen.
          final bool narrow = constraints.maxWidth < 900;
          return Row(
            children: <Widget>[
              Text(
                '${state?['date'] ?? ''}',
                style: ink(narrow ? 12 : 14, weight: FontWeight.w700),
              ),
              SizedBox(width: narrow ? 6 : 14),
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: <Widget>[
                      _Num(
                        label: text.treasury,
                        value: '${player?['treasury'] ?? 0}',
                        compact: narrow,
                      ),
                      _Num(
                        label: text.manpower,
                        value: '${player?['manpower'] ?? 0}',
                        compact: narrow,
                      ),
                      _Num(
                        label: text.provinces,
                        value: '${player?['provinces'] ?? 0}',
                        compact: narrow,
                      ),
                      _Num(
                        label: text.stability,
                        value: '${player?['stability'] ?? 0}',
                        compact: narrow,
                      ),
                      _Num(
                        label: text.exhaustion,
                        value: '${player?['exhaustion'] ?? 0}',
                        compact: narrow,
                      ),
                    ],
                  ),
                ),
              ),
              _BarIcon(
                onPressed: controller.togglePause,
                icon: controller.running ? Icons.pause : Icons.play_arrow,
                colour: kAccent,
                tooltip: controller.running ? text.pause : text.resume,
                compact: narrow,
              ),
              for (int speed = 1; speed <= 5; speed++)
                GestureDetector(
                  onTap: () => controller.setSpeed(speed),
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 2),
                    padding: EdgeInsets.symmetric(
                      horizontal: narrow ? 5 : 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: controller.speed == speed ? kAccent : kPanelHigh,
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: Text(
                      '$speed',
                      style: ink(
                        narrow ? 11 : 12,
                        weight: FontWeight.w700,
                        color: controller.speed == speed ? kBg : kInk,
                      ),
                    ),
                  ),
                ),
              const SizedBox(width: 6),
              if (narrow)
                _BarIcon(
                  onPressed: () => controller.tick(24),
                  icon: Icons.skip_next,
                  colour: kAccent,
                  tooltip: text.nextDay,
                  compact: true,
                )
              else
                TextButton(
                  onPressed: () => controller.tick(24),
                  child: Text(text.nextDay, style: ink(12, color: kAccent)),
                ),
              _BarIcon(
                onPressed: controller.toggleMenu,
                icon: Icons.menu,
                colour: kInkDim,
                tooltip: text.menu,
                compact: narrow,
              ),
              if (!narrow)
                _BarIcon(
                  onPressed: controller.openWarScreen,
                  icon: Icons.local_fire_department,
                  colour: kDanger,
                  tooltip: text.war,
                  compact: false,
                ),
              _BarIcon(
                onPressed: controller.save,
                icon: Icons.save_outlined,
                colour: kInkDim,
                tooltip: text.save,
                compact: narrow,
              ),
              _BarIcon(
                onPressed: () => controller.setLanguage(!controller.arabic),
                icon: Icons.translate,
                colour: kInkDim,
                tooltip: text.language,
                compact: narrow,
              ),
            ],
          );
        },
      ),
    );
  }
}

class _BarIcon extends StatelessWidget {
  const _BarIcon({
    required this.onPressed,
    required this.icon,
    required this.colour,
    required this.tooltip,
    required this.compact,
  });
  final VoidCallback onPressed;
  final IconData icon;
  final Color colour;
  final String tooltip;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: onPressed,
      icon: Icon(icon, color: colour, size: 20),
      tooltip: tooltip,
      visualDensity: compact ? VisualDensity.compact : VisualDensity.standard,
      padding: compact ? EdgeInsets.zero : null,
      constraints: compact
          ? const BoxConstraints.tightFor(width: 30, height: 30)
          : null,
    );
  }
}

class _Num extends StatelessWidget {
  const _Num({required this.label, required this.value, this.compact = false});
  final String label;
  final String value;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: compact ? 5 : 8),
      child: Row(
        children: <Widget>[
          Text(label, style: ink(compact ? 10 : 11, color: kInkDim)),
          SizedBox(width: compact ? 3 : 5),
          Text(value, style: ink(compact ? 12 : 13, weight: FontWeight.w700)),
        ],
      ),
    );
  }
}

class _BottomBar extends StatelessWidget {
  const _BottomBar({required this.controller, required this.text});
  final GameController controller;
  final L text;

  @override
  Widget build(BuildContext context) {
    final Json? card = controller.provinceCard;
    final String name = card == null
        ? text.selectProvinceFirst
        : '${card['title'] ?? ''}';
    final String owner = card == null ? '' : '${card['ownerTag'] ?? ''}';
    return Container(
      height: 44,
      color: kPanel,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        children: <Widget>[
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 220),
            child: Text(
              name,
              style: ink(13, weight: FontWeight.w700),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 10),
          if (owner.isNotEmpty) Text(owner, style: ink(12, color: kInkDim)),
          const SizedBox(width: 18),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: <Widget>[
                  _BarButton(
                    label: text.war,
                    enabled: true,
                    onTap: controller.openWarScreen,
                  ),
                  _BarButton(
                    label: controller.resolvingTurn
                        ? text.pick('جاري حساب الشهر…', 'Resolving turn…')
                        : text.nextMonth,
                    enabled: !controller.resolvingTurn,
                    onTap: controller.nextMonth,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BarButton extends StatelessWidget {
  const _BarButton({
    required this.label,
    required this.enabled,
    required this.onTap,
  });
  final String label;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 8),
      child: GestureDetector(
        onTap: enabled ? onTap : null,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
          decoration: BoxDecoration(
            color: enabled ? kPanelHigh : const Color(0xFF132540),
            borderRadius: BorderRadius.circular(7),
            border: Border.all(
              color: enabled
                  ? const Color(0xFF8E7233)
                  : const Color(0xFF1B3350),
            ),
          ),
          child: Text(
            label,
            style: ink(
              13,
              weight: FontWeight.w600,
              color: enabled ? kInk : kInkDim,
            ),
          ),
        ),
      ),
    );
  }
}
