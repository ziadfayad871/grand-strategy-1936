import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'src/assets/game_assets.dart';
import 'src/map/map_canvas.dart';
import 'src/map/palette.dart';
import 'src/map/province_map.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations(<DeviceOrientation>[
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);
  runApp(const ImperiumApp());
}

class ImperiumApp extends StatelessWidget {
  const ImperiumApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'IMPÉRIUM',
      theme: ThemeData(fontFamily: 'Cairo'),
      home: const MapHomeScreen(era: '2026'),
    );
  }
}

/// Portrait of the map screen so far: loads the committed map from the single
/// asset root, paints it with the CustomPainter and selects provinces by tap.
/// The full screens, engine bridge and coach are ported in later milestones.
class MapHomeScreen extends StatefulWidget {
  final String era;
  const MapHomeScreen({super.key, required this.era});

  @override
  State<MapHomeScreen> createState() => _MapHomeScreenState();
}

class _MapHomeScreenState extends State<MapHomeScreen> {
  ProvinceMap? _map;
  MapPalette? _palette;
  String? _error;
  int _selected = -1;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final ProvinceMap map = await GameAssets.loadMap(widget.era);
      if (!mounted) return;
      setState(() {
        _map = map;
        _palette = MapPalette(map);
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final ProvinceMap? map = _map;
    if (_error != null) {
      return Scaffold(body: Center(child: Text(_error!)));
    }
    if (map == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final String label = _selected >= 0 ? map.provinces[_selected].nameArabic : '';
    return Scaffold(
      body: Stack(
        children: <Widget>[
          Positioned.fill(
            child: MapCanvas(
              map: map,
              palette: _palette!,
              onProvinceTap: (int id) => setState(() => _selected = id),
            ),
          ),
          if (_selected >= 0)
            Positioned(
              left: 16,
              bottom: 16,
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  child: Text(
                    label,
                    style: const TextStyle(fontSize: 16, color: Color(0xFF2A241C)),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
