// The app root: loads the map once, then hands the screens a controller.
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;

import '../bridge/game_bridge.dart';
import '../map/satellite_terrain.dart';
import '../map/sea_zones.dart';
import 'cards.dart';
import 'frame_stats.dart';
import 'save_store.dart';
import 'game_controller.dart';
import 'screens.dart';
import 'strings.dart';

class ImperiumApp extends StatefulWidget {
  const ImperiumApp({super.key});

  @override
  State<ImperiumApp> createState() => _ImperiumAppState();
}

class _ImperiumAppState extends State<ImperiumApp> with WidgetsBindingObserver {
  GameController? controller;
  String? failure;
  final SaveStore _saves = SaveStore();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    watchFrameStats();
    _boot();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Leaving the app writes the campaign down. Coming back does not reload it:
  /// the world is already in memory and reloading would drop a running clock.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused || state == AppLifecycleState.detached) {
      final GameController? c = controller;
      if (c != null && c.phase == Phase.playing) {
        c.saveToDevice(_saves);
      }
    }
  }

  Future<void> _boot() async {
    try {
      // The satellite ground decodes while the map and the sea zones load,
      // and is ready before the first screen can open a map.
      final Future<void> terrain = SatelliteTerrain.ensureLoaded().then((_) {});
      // The full modern world: every governorate and province (4,558 on the
      // 2026 map, all 27 Egyptian governorates), not the coarse 1,364-province
      // showcase map the port started with.
      final ByteData bytes = await rootBundle.load('assets/maps/world-2026.gsmap');
      try {
        final String shapes =
            await rootBundle.loadString('assets/maps/sea-zones.json');
        SeaZoneShapes.loadFromJson(shapes);
      } catch (_) {
        // the water falls back to nearest-centre if the asset is missing
      }
      final GameBridge bridge = GameBridge(bytes.buffer.asUint8List());
      final GameController next = GameController(bridge)..saves = _saves;
      await next.loadEra('2026');
      // a campaign already on the device comes back instead of a fresh menu
      final bool restored = await next.restoreFromDevice(_saves);
      await terrain;
      if (!mounted) return;
      setState(() => controller = next);
      if (!restored) return;
    } catch (error) {
      if (!mounted) return;
      setState(() => failure = '$error');
    }
  }

  @override
  Widget build(BuildContext context) {
    final GameController? c = controller;
    return MaterialApp(
      title: 'IMPERIUM',
      debugShowCheckedModeBanner: false,
      theme: ImperiumTheme.build(),
      home: c == null
          ? Scaffold(
              backgroundColor: kBg,
              body: Center(
                child: Text(failure ?? 'Loading…',
                    style: ink(14, color: failure == null ? kInkDim : kDanger)),
              ),
            )
          : ListenableBuilder(
              listenable: c,
              builder: (BuildContext context, Widget? _) {
                switch (c.phase) {
                  case Phase.loading:
                    return Scaffold(
                      backgroundColor: kBg,
                      body: Center(
                        child: Text(L(c.arabic).loading, style: ink(14, color: kInkDim)),
                      ),
                    );
                  case Phase.start:
                    return StartScreen(controller: c);
                  case Phase.pick:
                    return CountryPickScreen(controller: c);
                  case Phase.playing:
                    return MapScreen(controller: c);
                  case Phase.failed:
                    return Scaffold(
                      backgroundColor: kBg,
                      body: Center(child: Text(c.failure ?? '', style: ink(14, color: kDanger))),
                    );
                }
              },
            ),
    );
  }
}
