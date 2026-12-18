// The app root: loads the map once, then hands the screens a controller.
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;

import '../bridge/game_bridge.dart';
import 'cards.dart';
import 'game_controller.dart';
import 'screens.dart';
import 'strings.dart';

class ImperiumApp extends StatefulWidget {
  const ImperiumApp({super.key});

  @override
  State<ImperiumApp> createState() => _ImperiumAppState();
}

class _ImperiumAppState extends State<ImperiumApp> {
  GameController? controller;
  String? failure;

  @override
  void initState() {
    super.initState();
    _boot();
  }

  Future<void> _boot() async {
    try {
      final ByteData bytes = await rootBundle.load('assets/maps/world-2026.gsmap');
      final GameBridge bridge = GameBridge(bytes.buffer.asUint8List());
      final GameController next = GameController(bridge);
      await next.loadEra('2026');
      if (!mounted) return;
      setState(() => controller = next);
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
