import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'hit_test.dart';
import 'map_painter.dart';
import 'map_view.dart';
import 'palette.dart';
import 'province_map.dart';

/// Interactive map: pinch to zoom (up to 120x), pan, tap to select a
/// province. The selection highlight is drawn before the card callback runs,
/// and the callback receives the same province id that was highlighted.
class MapCanvas extends StatefulWidget {
  final ProvinceMap map;
  final MapPalette palette;
  final int? playerNation;
  final ValueChanged<int>? onProvinceTap;
  final List<int>? owners;
  final List<int>? controllers;
  final List<ArmyToken> armyTokens;

  const MapCanvas({
    super.key,
    required this.map,
    required this.palette,
    this.playerNation,
    this.onProvinceTap,
    this.owners,
    this.controllers,
    this.armyTokens = const [],
  });

  @override
  State<MapCanvas> createState() => MapCanvasState();
}

class MapCanvasState extends State<MapCanvas> {
  final MapViewport view = MapViewport();
  late MapHitTester _hitter;
  late ProvincePathCache _paths;
  ui.Image? _rasterBase;
  int _selected = -1;
  bool _viewInitialised = false;

  @override
  void initState() {
    super.initState();
    _initMap();
  }

  @override
  void didUpdateWidget(covariant MapCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.map != widget.map) {
      _initMap();
    }
  }

  void _initMap() {
    _hitter = MapHitTester(widget.map);
    _paths = ProvincePathCache(widget.map);
    _rasterBase = null;
    buildRasterBase(widget.map, widget.palette).then((ui.Image image) {
      if (!mounted) return;
      setState(() => _rasterBase = image);
    });
  }

  int get selectedProvince => _selected;

  void selectProvince(int id) {
    _selected = id;
    if (widget.onProvinceTap != null && id >= 0) widget.onProvinceTap!(id);
  }

  void _handleTapUp(TapUpDetails details) {
    final TapResult result = resolveTap(
      _hitter,
      view,
      details.localPosition.dx,
      details.localPosition.dy,
      widget.armyTokens,
    );
    if (result.province >= 0) {
      setState(() => _selected = result.province);
      widget.onProvinceTap?.call(result.province);
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (BuildContext context, BoxConstraints constraints) {
      final Size size = Size(constraints.maxWidth, constraints.maxHeight);
      if (size != view.viewport) {
        view.viewport = size;
        if (!_viewInitialised && size.width > 0 && size.height > 0) {
          _viewInitialised = true;
          view.scale = view.openingScale;
          view.centreOn(view.project(31.235, 30.045, widget.map));
        }
        view.clampToViewport();
      }
      return GestureDetector(
        onTapUp: _handleTapUp,
        onScaleStart: (ScaleStartDetails details) {},
        onScaleUpdate: (ScaleUpdateDetails details) {
          setState(() {
            final double newScale = (view.scale * details.scale).clamp(view.minScale, MapViewport.maxScale);
            final Offset focal = details.localFocalPoint;
            final Offset world = Offset(
              (focal.dx - view.x) / view.scale,
              (focal.dy - view.y) / view.scale,
            );
            view.scale = newScale;
            view.x = focal.dx - world.dx * newScale;
            view.y = focal.dy - world.dy * newScale;
            view.clampToViewport();
          });
        },
        child: ClipRect(
          child: CustomPaint(
            size: size,
            painter: MapPainter(
              map: widget.map,
              palette: widget.palette,
              view: view,
              rasterBase: _rasterBase,
              selectedProvince: _selected,
              owners: widget.owners,
              controllers: widget.controllers,
              armyTokens: widget.armyTokens,
              pathOf: _paths.pathOf,
            ),
          ),
        ),
      );
    });
  }
}
